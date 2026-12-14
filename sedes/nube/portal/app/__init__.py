"""Portal de trazabilidad de lotes — Grupo Sierra Verde Agroindustrial.

Toda la configuración llega por VARIABLES DE ENTORNO (nunca escrita en el
código), así ninguna contraseña termina en el repositorio.
"""
import os

from flask import Flask
from werkzeug.middleware.proxy_fix import ProxyFix

from .db import RepositorioPostgres
from .oidc import ClienteOIDC
from .rutas import rutas

OBLIGATORIAS = [
    "PORTAL_SECRET_KEY",
    "DATABASE_URL",
    "OIDC_ISSUER",
    "OIDC_CLIENT_SECRET",
    "OIDC_REDIRECT_URI",
]


def create_app(entorno=None, repositorio=None, cliente_oidc=None):
    entorno = dict(os.environ if entorno is None else entorno)
    faltan = [v for v in OBLIGATORIAS if not entorno.get(v)]
    if faltan:
        raise RuntimeError(f"Faltan variables de entorno: {', '.join(faltan)}")

    app = Flask(__name__)
    # Detrás de Caddy (HTTPS en la nube) el portal recibe la petición ya descifrada.
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)
    app.config.update(
        SECRET_KEY=entorno["PORTAL_SECRET_KEY"],
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=entorno.get("PORTAL_COOKIE_SEGURA", "0") == "1",
        GRUPO_REQUERIDO=entorno.get("PORTAL_GRUPO_REQUERIDO", "grp-trazabilidad"),
        SEDE=entorno.get("PORTAL_SEDE", "laboratorio"),
    )

    if repositorio is None:
        repositorio = RepositorioPostgres(entorno["DATABASE_URL"])
        repositorio.inicializar()
    if cliente_oidc is None:
        cliente_oidc = ClienteOIDC(
            issuer=entorno["OIDC_ISSUER"],
            client_id=entorno.get("OIDC_CLIENT_ID", "portal-trazabilidad"),
            client_secret=entorno["OIDC_CLIENT_SECRET"],
            redirect_uri=entorno["OIDC_REDIRECT_URI"],
            scopes=entorno.get("OIDC_SCOPES", "openid profile email groups"),
            url_navegador=entorno.get("OIDC_URL_NAVEGADOR", ""),
        )
    app.extensions["repositorio"] = repositorio
    app.extensions["oidc"] = cliente_oidc

    app.register_blueprint(rutas)
    return app
