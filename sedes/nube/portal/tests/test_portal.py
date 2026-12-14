"""Pruebas automáticas del portal.

Usan una base de datos "de mentira" (en memoria) y un Keycloak "de mentira"
que firma tokens con una llave generada al momento. Así se prueba todo el
flujo de inicio de sesión sin necesitar las VM encendidas.
Ejecutar con:  python -m pytest -q
"""
import copy
import time
from datetime import date, datetime, timezone
from decimal import Decimal
from urllib.parse import parse_qs, urlparse

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from app import create_app
from app.db import LoteDuplicado
from app.oidc import ClienteOIDC

ISSUER = "http://keycloak.prueba/realms/sierraverde"
CLIENTE = "portal-trazabilidad"


class RepoFalso:
    def __init__(self):
        ahora = datetime(2026, 11, 18, 8, 0, tzinfo=timezone.utc)
        self.lotes = {
            "CAF-2026-001": {"id": 1, "codigo": "CAF-2026-001", "producto": "Café pergamino lavado",
                             "sede_origen": "Coatepec", "fecha_cosecha": date(2026, 11, 18),
                             "cantidad_kg": Decimal("1250.00"), "creado_por": "sistema",
                             "creado_en": ahora,
                             "eventos": [{"etapa": "Cosecha", "sede": "Coatepec", "descripcion": "x",
                                          "usuario": "sistema", "registrado_en": ahora}]}}
        self.falla_salud = False

    def salud(self):
        if self.falla_salud:
            raise RuntimeError("bd caída")
        return True

    def listar_lotes(self, texto=None, limite=100):
        filas = []
        for l in self.lotes.values():
            if texto and texto.lower() not in (l["codigo"] + l["producto"]).lower():
                continue
            fila = {k: l[k] for k in ("codigo", "producto", "sede_origen", "fecha_cosecha", "cantidad_kg")}
            fila["ultima_etapa"] = l["eventos"][-1]["etapa"] if l["eventos"] else None
            filas.append(fila)
        return filas[:limite]

    def obtener_lote(self, codigo):
        return copy.deepcopy(self.lotes.get(codigo))

    def crear_lote(self, datos, usuario):
        if datos["codigo"] in self.lotes:
            raise LoteDuplicado(datos["codigo"])
        ahora = datetime.now(timezone.utc)
        self.lotes[datos["codigo"]] = dict(datos, id=len(self.lotes) + 1, creado_por=usuario,
                                           creado_en=ahora,
                                           eventos=[{"etapa": "Registro", "sede": datos["sede_origen"],
                                                     "descripcion": "Alta", "usuario": usuario,
                                                     "registrado_en": ahora}])

    def agregar_evento(self, codigo, etapa, sede, descripcion, usuario):
        if codigo not in self.lotes:
            return False
        self.lotes[codigo]["eventos"].append({"etapa": etapa, "sede": sede, "descripcion": descripcion,
                                              "usuario": usuario, "registrado_en": datetime.now(timezone.utc)})
        return True

    def consulta_publica(self, codigo):
        l = self.lotes.get(codigo)
        if not l:
            return None
        return {"codigo": l["codigo"], "producto": l["producto"], "sede_origen": l["sede_origen"],
                "fecha_cosecha": l["fecha_cosecha"],
                "etapas": [{"etapa": e["etapa"], "sede": e["sede"], "registrado_en": e["registrado_en"]}
                           for e in l["eventos"]]}


class RespuestaFalsa:
    def __init__(self, datos, estado=200):
        self._datos, self.status_code = datos, estado

    def json(self):
        return self._datos

    def raise_for_status(self):
        if self.status_code >= 400:
            import requests
            raise requests.HTTPError(f"HTTP {self.status_code}")


class KeycloakFalso:
    """Imita lo que responde Keycloak: descubrimiento, llaves y tokens."""

    def __init__(self):
        self.llave = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        jwk = jwt.algorithms.RSAAlgorithm.to_jwk(self.llave.public_key(), as_dict=True)
        jwk.update(kid="llave-1", use="sig", alg="RS256")
        self.jwks = {"keys": [jwk]}
        self.siguiente_token = None
        self.ultimo_post = None

    def firmar(self, **datos):
        base = {"iss": ISSUER, "aud": CLIENTE, "sub": "123", "exp": int(time.time()) + 300,
                "iat": int(time.time())}
        base.update(datos)
        return jwt.encode(base, self.llave, algorithm="RS256", headers={"kid": "llave-1"})

    def get(self, url, timeout=None):
        if url.endswith("/.well-known/openid-configuration"):
            return RespuestaFalsa({"issuer": ISSUER,
                                   "authorization_endpoint": ISSUER + "/protocol/openid-connect/auth",
                                   "token_endpoint": ISSUER + "/protocol/openid-connect/token",
                                   "jwks_uri": ISSUER + "/protocol/openid-connect/certs",
                                   "end_session_endpoint": ISSUER + "/protocol/openid-connect/logout"})
        if url.endswith("/certs"):
            return RespuestaFalsa(self.jwks)
        return RespuestaFalsa({}, 404)

    def post(self, url, data=None, auth=None, timeout=None):
        self.ultimo_post = {"url": url, "data": data, "auth": auth}
        return RespuestaFalsa({"id_token": self.siguiente_token, "access_token": "x"})


@pytest.fixture
def entorno(monkeypatch):
    kc = KeycloakFalso()
    monkeypatch.setattr("app.oidc.requests.get", kc.get)
    monkeypatch.setattr("app.oidc.requests.post", kc.post)
    repo = RepoFalso()
    variables = {"PORTAL_SECRET_KEY": "prueba", "DATABASE_URL": "postgresql://no-se-usa",
                 "OIDC_ISSUER": ISSUER, "OIDC_CLIENT_SECRET": "secreto",
                 "OIDC_REDIRECT_URI": "http://localhost:8090/callback", "PORTAL_SEDE": "Pruebas"}
    oidc = ClienteOIDC(ISSUER, CLIENTE, "secreto", variables["OIDC_REDIRECT_URI"],
                       "openid profile email groups")
    app = create_app(variables, repositorio=repo, cliente_oidc=oidc)
    app.config["TESTING"] = True
    return app.test_client(), kc, repo


def iniciar_sesion(cliente, kc, grupos=("/grp-trazabilidad",), nonce_correcto=True):
    respuesta = cliente.get("/login")
    destino = urlparse(respuesta.headers["Location"])
    parametros = parse_qs(destino.query)
    with cliente.session_transaction() as sesion:
        pendiente = sesion["oidc"]
    nonce = pendiente["nonce"] if nonce_correcto else "otro"
    kc.siguiente_token = kc.firmar(nonce=nonce, preferred_username="zeta", email="zeta@sierraverde.test",
                                   groups=list(grupos), sede="Xalapa")
    return cliente.get(f"/callback?code=abc&state={parametros['state'][0]}"), parametros, pendiente


def test_salud_ok_y_falla(entorno):
    cliente, _, repo = entorno
    r = cliente.get("/salud")
    assert r.status_code == 200 and r.get_json()["bd"] == "ok"
    repo.falla_salud = True
    assert cliente.get("/salud").status_code == 503


def test_portada_publica_y_proteccion(entorno):
    cliente, _, _ = entorno
    assert "Iniciar sesión" in cliente.get("/").get_data(as_text=True)
    r = cliente.get("/lotes")
    assert r.status_code == 302 and "/login" in r.headers["Location"]


def test_login_usa_pkce_s256(entorno):
    cliente, kc, _ = entorno
    _, parametros, pendiente = iniciar_sesion(cliente, kc)
    assert parametros["code_challenge_method"] == ["S256"]
    assert parametros["client_id"] == [CLIENTE]
    assert "groups" in parametros["scope"][0]
    assert kc.ultimo_post["data"]["code_verifier"] == pendiente["verificador"]
    assert kc.ultimo_post["auth"] == (CLIENTE, "secreto")


def test_flujo_completo_y_registro_de_lote(entorno):
    cliente, kc, repo = entorno
    r, _, _ = iniciar_sesion(cliente, kc)
    assert r.status_code == 302
    pagina = cliente.get("/lotes").get_data(as_text=True)
    assert "CAF-2026-001" in pagina and "zeta" in pagina and "Pruebas" in pagina
    with cliente.session_transaction() as sesion:
        csrf = sesion.get("csrf") or "x"
    cliente.get("/lotes/nuevo")
    with cliente.session_transaction() as sesion:
        csrf = sesion["csrf"]
    datos = {"csrf": csrf, "codigo": "naR-2026-020", "producto": "Naranja valencia",
             "sede_origen": "Córdoba", "fecha_cosecha": "2026-12-10", "cantidad_kg": "300.5"}
    r = cliente.post("/lotes/nuevo", data=datos)
    assert r.status_code == 302 and "NAR-2026-020" in repo.lotes
    assert repo.lotes["NAR-2026-020"]["creado_por"] == "zeta"
    r = cliente.post("/lotes/nuevo", data=datos)  # mismo código otra vez
    assert r.status_code == 400 and "Ya existe" in r.get_data(as_text=True)
    r = cliente.post("/lotes/NAR-2026-020/eventos",
                     data={"csrf": csrf, "etapa": "Envío", "sede": "Córdoba", "descripcion": "Camión 7"})
    assert r.status_code == 302 and repo.lotes["NAR-2026-020"]["eventos"][-1]["etapa"] == "Envío"


def test_formulario_sin_csrf_se_rechaza(entorno):
    cliente, kc, repo = entorno
    iniciar_sesion(cliente, kc)
    r = cliente.post("/lotes/nuevo", data={"codigo": "XXX-1", "producto": "P", "sede_origen": "Xalapa",
                                           "fecha_cosecha": "2026-12-01", "cantidad_kg": "1"})
    assert r.status_code == 400 and "XXX-1" not in repo.lotes


def test_validacion_del_formulario(entorno):
    cliente, kc, _ = entorno
    iniciar_sesion(cliente, kc)
    cliente.get("/lotes/nuevo")
    with cliente.session_transaction() as sesion:
        csrf = sesion["csrf"]
    r = cliente.post("/lotes/nuevo", data={"csrf": csrf, "codigo": "a", "producto": "",
                                           "sede_origen": "Marte", "fecha_cosecha": "ayer",
                                           "cantidad_kg": "-3"})
    texto = r.get_data(as_text=True)
    assert r.status_code == 400
    for fragmento in ("código", "producto", "sede", "fecha", "cantidad"):
        assert fragmento in texto


def test_usuario_sin_grupo_recibe_403(entorno):
    cliente, kc, _ = entorno
    iniciar_sesion(cliente, kc, grupos=("/otro-grupo",))
    assert cliente.get("/lotes").status_code == 403


def test_state_o_nonce_incorrectos(entorno):
    cliente, kc, _ = entorno
    cliente.get("/login")
    assert cliente.get("/callback?code=abc&state=falso").status_code == 400
    r, _, _ = iniciar_sesion(cliente, kc, nonce_correcto=False)
    assert r.status_code == 502


def test_token_con_firma_ajena_se_rechaza(entorno):
    cliente, kc, _ = entorno
    cliente.get("/login")
    with cliente.session_transaction() as sesion:
        pendiente = sesion["oidc"]
    otra_llave = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    kc.siguiente_token = jwt.encode({"iss": ISSUER, "aud": CLIENTE, "sub": "1", "nonce": pendiente["nonce"],
                                     "exp": int(time.time()) + 300, "groups": ["grp-trazabilidad"]},
                                    otra_llave, algorithm="RS256", headers={"kid": "llave-1"})
    assert cliente.get(f"/callback?code=abc&state={pendiente['state']}").status_code == 502


def test_consulta_publica_sin_login(entorno):
    cliente, _, _ = entorno
    assert "Café pergamino" in cliente.get("/consulta/CAF-2026-001").get_data(as_text=True)
    datos = cliente.get("/api/consulta/CAF-2026-001").get_json()
    assert datos["sede_origen"] == "Coatepec" and datos["etapas"][0]["etapa"] == "Cosecha"
    assert "usuario" not in datos["etapas"][0]
    assert cliente.get("/api/consulta/NO-EXISTE").status_code == 404


def test_logout_manda_a_keycloak(entorno):
    cliente, kc, _ = entorno
    iniciar_sesion(cliente, kc)
    r = cliente.get("/logout")
    assert r.status_code == 302 and "/logout" in r.headers["Location"]
    assert cliente.get("/lotes").status_code == 302  # ya no hay sesión


def test_faltan_variables():
    with pytest.raises(RuntimeError, match="OIDC_CLIENT_SECRET"):
        create_app({"PORTAL_SECRET_KEY": "x", "DATABASE_URL": "y", "OIDC_ISSUER": "z",
                    "OIDC_REDIRECT_URI": "w"}, repositorio=RepoFalso())


def test_detalle_del_lote(entorno):
    cliente, kc, _ = entorno
    iniciar_sesion(cliente, kc)
    pagina = cliente.get("/lotes/CAF-2026-001").get_data(as_text=True)
    assert "Recorrido del lote" in pagina and "Agregar etapa" in pagina
    assert cliente.get("/lotes/NO-EXISTE").status_code == 404


def test_direccion_de_keycloak_para_el_navegador(monkeypatch):
    kc = KeycloakFalso()
    monkeypatch.setattr("app.oidc.requests.get", kc.get)
    cliente = ClienteOIDC(ISSUER, CLIENTE, "s", "http://localhost:8090/callback", "openid",
                          url_navegador="http://localhost:8080")
    url = cliente.url_autorizacion("st", "no", "reto")
    assert url.startswith("http://localhost:8080/realms/sierraverde/protocol/openid-connect/auth?")
    assert cliente.url_cierre("tok", "http://localhost:8090/").startswith("http://localhost:8080/realms/")


@pytest.fixture
def entorno_navegador(monkeypatch):
    """Como en la laptop: el navegador ve a Keycloak en localhost:8080 y el portal en ISSUER."""
    kc = KeycloakFalso()
    monkeypatch.setattr("app.oidc.requests.get", kc.get)
    monkeypatch.setattr("app.oidc.requests.post", kc.post)
    variables = {"PORTAL_SECRET_KEY": "prueba", "DATABASE_URL": "postgresql://no-se-usa",
                 "OIDC_ISSUER": ISSUER, "OIDC_CLIENT_SECRET": "secreto",
                 "OIDC_REDIRECT_URI": "https://portal.prueba/callback", "PORTAL_SEDE": "Pruebas"}
    oidc = ClienteOIDC(ISSUER, CLIENTE, "secreto", variables["OIDC_REDIRECT_URI"],
                       "openid profile email groups", url_navegador="http://localhost:8080")
    app = create_app(variables, repositorio=RepoFalso(), cliente_oidc=oidc)
    app.config["TESTING"] = True
    return app.test_client(), kc


def _callback_con_emisor(cliente, kc, emisor_token, emisor_param):
    cliente.get("/login")
    with cliente.session_transaction() as sesion:
        pendiente = sesion["oidc"]
    kc.siguiente_token = kc.firmar(iss=emisor_token, nonce=pendiente["nonce"], preferred_username="zeta",
                                   groups=["/grp-trazabilidad"])
    return cliente.get(f"/callback?code=abc&state={pendiente['state']}&iss={emisor_param}")


def test_token_con_el_emisor_que_ve_el_navegador_se_acepta(entorno_navegador):
    cliente, kc = entorno_navegador
    navegador = "http://localhost:8080/realms/sierraverde"
    r = _callback_con_emisor(cliente, kc, navegador, navegador)
    assert r.status_code == 302
    assert "zeta" in cliente.get("/lotes").get_data(as_text=True)


def test_emisor_ajeno_se_rechaza(entorno_navegador):
    cliente, kc = entorno_navegador
    ajeno = "http://malicioso.example/realms/sierraverde"
    assert _callback_con_emisor(cliente, kc, ajeno, "http://localhost:8080/realms/sierraverde").status_code == 502
    assert _callback_con_emisor(cliente, kc, "http://localhost:8080/realms/sierraverde", ajeno).status_code == 400
