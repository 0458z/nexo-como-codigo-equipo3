"""Inicio de sesión con Keycloak (protocolo OpenID Connect, "OIDC").

Cómo funciona, en palabras simples:
1. El portal manda al navegador a la página de inicio de sesión de Keycloak.
2. La persona escribe su usuario y contraseña EN KEYCLOAK (el portal nunca las ve).
3. Keycloak regresa al navegador al portal con un "código" de un solo uso.
4. El portal cambia ese código por un "token": un documento firmado
   digitalmente que dice quién es la persona y a qué grupos pertenece.
5. El portal revisa la firma del token con la llave pública de Keycloak.

PKCE: un candado extra. El portal inventa un secreto al azar (verificador),
manda solo su huella (reto) al inicio y el secreto completo al final.
Si alguien roba el código en el camino, no le sirve sin el secreto.
"""
import base64
import hashlib
import secrets
import time
from urllib.parse import urlencode, urlsplit, urlunsplit

import jwt
import requests


class ErrorOIDC(Exception):
    """Algo falló al hablar con Keycloak o al validar el token."""


class ClienteOIDC:
    def __init__(self, issuer, client_id, client_secret, redirect_uri, scopes, timeout=5,
                 url_navegador=""):
        self.issuer = issuer.rstrip("/")
        # Si el navegador llega a Keycloak por otra dirección que el portal
        # (p. ej. el portal usa 10.10.10.10:8080 y el navegador localhost:8080),
        # aquí va la dirección que usa el navegador.
        self.url_navegador = url_navegador.rstrip("/")
        self.client_id = client_id
        self.client_secret = client_secret
        self.redirect_uri = redirect_uri
        self.scopes = scopes
        self.timeout = timeout
        self._descubrimiento = None
        self._jwks = None
        self._jwks_hora = 0.0

    def descubrimiento(self):
        """Pide a Keycloak su "tarjeta de presentación" con todas sus direcciones."""
        if self._descubrimiento is None:
            try:
                respuesta = requests.get(
                    f"{self.issuer}/.well-known/openid-configuration", timeout=self.timeout
                )
                respuesta.raise_for_status()
            except requests.RequestException as error:
                raise ErrorOIDC(f"No se pudo contactar a Keycloak: {error}") from error
            self._descubrimiento = respuesta.json()
        return self._descubrimiento

    def _para_navegador(self, url):
        if not self.url_navegador:
            return url
        destino, original = urlsplit(self.url_navegador), urlsplit(url)
        return urlunsplit((destino.scheme, destino.netloc, original.path, original.query, ""))

    @staticmethod
    def nuevo_pkce():
        verificador = secrets.token_urlsafe(64)
        huella = hashlib.sha256(verificador.encode("ascii")).digest()
        reto = base64.urlsafe_b64encode(huella).rstrip(b"=").decode("ascii")
        return verificador, reto

    def url_autorizacion(self, state, nonce, reto):
        parametros = {
            "response_type": "code",
            "client_id": self.client_id,
            "redirect_uri": self.redirect_uri,
            "scope": self.scopes,
            "state": state,
            "nonce": nonce,
            "code_challenge": reto,
            "code_challenge_method": "S256",
        }
        destino = self._para_navegador(self.descubrimiento()["authorization_endpoint"])
        return f"{destino}?{urlencode(parametros)}"

    def canjear_codigo(self, codigo, verificador):
        try:
            respuesta = requests.post(
                self.descubrimiento()["token_endpoint"],
                data={
                    "grant_type": "authorization_code",
                    "code": codigo,
                    "redirect_uri": self.redirect_uri,
                    "code_verifier": verificador,
                },
                auth=(self.client_id, self.client_secret),
                timeout=self.timeout,
            )
            respuesta.raise_for_status()
        except requests.RequestException as error:
            raise ErrorOIDC(f"Keycloak rechazó el código: {error}") from error
        return respuesta.json()

    def _llave_publica(self, kid):
        vencido = time.time() - self._jwks_hora > 300
        conocidas = {k.get("kid") for k in (self._jwks or {}).get("keys", [])}
        if self._jwks is None or vencido or kid not in conocidas:
            try:
                respuesta = requests.get(self.descubrimiento()["jwks_uri"], timeout=self.timeout)
                respuesta.raise_for_status()
            except requests.RequestException as error:
                raise ErrorOIDC(f"No se pudieron leer las llaves de Keycloak: {error}") from error
            self._jwks = respuesta.json()
            self._jwks_hora = time.time()
        for llave in self._jwks.get("keys", []):
            if llave.get("kid") == kid:
                return jwt.PyJWK(llave).key
        raise ErrorOIDC("El token viene firmado con una llave desconocida")

    def emisores_validos(self):
        """Nombres con los que ESTE Keycloak firma los tokens.

        Sin un nombre fijo, Keycloak usa como emisor la dirección por la que se le habló: el
        portal lo consulta por la red interna (http://10.10.10.10:8080) pero el inicio de sesión
        ocurre en el navegador (http://localhost:8080), y el id_token del flujo con código trae
        ese segundo emisor. Se aceptan ambos; cualquier otro emisor se rechaza. La firma se
        sigue verificando con las llaves obtenidas por la red interna.
        """
        emisor = self.descubrimiento()["issuer"].rstrip("/")
        return {emisor, self._para_navegador(emisor).rstrip("/")}

    def validar_id_token(self, id_token, nonce):
        try:
            cabecera = jwt.get_unverified_header(id_token)
            datos = jwt.decode(
                id_token,
                self._llave_publica(cabecera.get("kid")),
                algorithms=["RS256"],
                audience=self.client_id,
                leeway=30,
                options={"require": ["exp", "iat", "iss", "aud"]},
            )
        except jwt.PyJWTError as error:
            raise ErrorOIDC(f"Token inválido: {error}") from error
        if str(datos.get("iss", "")).rstrip("/") not in self.emisores_validos():
            raise ErrorOIDC(f"Token inválido: emisor no reconocido ({datos.get('iss')})")
        if datos.get("nonce") != nonce:
            raise ErrorOIDC("Token inválido: el nonce no coincide")
        return datos

    def url_cierre(self, id_token, regreso):
        destino = self.descubrimiento().get("end_session_endpoint")
        if not destino:
            return regreso
        parametros = {"client_id": self.client_id, "post_logout_redirect_uri": regreso}
        if id_token:
            parametros["id_token_hint"] = id_token
        return f"{self._para_navegador(destino)}?{urlencode(parametros)}"


def grupos_normalizados(datos_token):
    """Keycloak puede mandar '/grp-trazabilidad' o 'grp-trazabilidad'; se usa el nombre corto."""
    return {str(g).strip("/").split("/")[-1] for g in datos_token.get("groups", []) or []}
