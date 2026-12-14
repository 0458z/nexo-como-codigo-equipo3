"""Páginas del portal (cada función = una dirección web)."""
import re
import secrets
from datetime import date
from decimal import Decimal, InvalidOperation
from functools import wraps

from flask import (Blueprint, abort, current_app, flash, jsonify, redirect,
                   render_template, request, session, url_for)

from .db import LoteDuplicado
from .oidc import ErrorOIDC, grupos_normalizados

rutas = Blueprint("rutas", __name__)

SEDES = ["Xalapa", "Coatepec", "Huatusco", "Córdoba"]
ETAPAS = ["Cosecha", "Recepción en planta", "Procesamiento", "Control de calidad",
          "Empaque", "Envío", "Entrega"]
PATRON_CODIGO = re.compile(r"^[A-Z0-9-]{3,40}$")


def repo():
    return current_app.extensions["repositorio"]


def oidc():
    return current_app.extensions["oidc"]


# --- Protección contra formularios falsos (CSRF) ---------------------------
def token_csrf():
    if "csrf" not in session:
        session["csrf"] = secrets.token_urlsafe(32)
    return session["csrf"]


def revisar_csrf():
    enviado = request.form.get("csrf", "")
    if not enviado or not secrets.compare_digest(enviado, session.get("csrf", "")):
        abort(400, "El formulario expiró. Recarga la página e inténtalo de nuevo.")


@rutas.app_context_processor
def variables_comunes():
    return {"usuario": session.get("usuario"), "sede_servidor": current_app.config["SEDE"],
            "csrf": token_csrf}


# --- Acceso -----------------------------------------------------------------
def requiere_login(funcion):
    @wraps(funcion)
    def envoltura(*args, **kwargs):
        usuario = session.get("usuario")
        if not usuario:
            return redirect(url_for("rutas.iniciar_sesion", siguiente=request.path))
        if current_app.config["GRUPO_REQUERIDO"] not in usuario["grupos"]:
            abort(403)
        return funcion(*args, **kwargs)
    return envoltura


@rutas.get("/login")
def iniciar_sesion():
    verificador, reto = oidc().nuevo_pkce()
    state, nonce = secrets.token_urlsafe(24), secrets.token_urlsafe(24)
    siguiente = request.args.get("siguiente", "/")
    session["oidc"] = {"state": state, "nonce": nonce, "verificador": verificador,
                       "siguiente": siguiente if siguiente.startswith("/") else "/"}
    try:
        return redirect(oidc().url_autorizacion(state, nonce, reto))
    except ErrorOIDC as error:
        current_app.logger.error("Login: %s", error)
        abort(502)


@rutas.get("/callback")
def regreso_de_keycloak():
    pendiente = session.pop("oidc", None)
    if not pendiente or request.args.get("state") != pendiente["state"]:
        abort(400, "La sesión de inicio no coincide. Vuelve a intentarlo.")
    if "error" in request.args or "code" not in request.args:
        abort(400, "Keycloak no autorizó el inicio de sesión.")
    try:
        # RFC 9207: si Keycloak indica quién emitió la respuesta, debe ser nuestro Keycloak
        emisor = request.args.get("iss")
        if emisor and emisor.rstrip("/") not in oidc().emisores_validos():
            current_app.logger.error("Callback: emisor desconocido %s", emisor)
            abort(400, "La respuesta no viene de nuestro Keycloak.")
        tokens = oidc().canjear_codigo(request.args["code"], pendiente["verificador"])
        datos = oidc().validar_id_token(tokens.get("id_token", ""), pendiente["nonce"])
    except ErrorOIDC as error:
        current_app.logger.error("Callback: %s", error)
        abort(502)
    session["usuario"] = {
        "nombre": datos.get("preferred_username", datos.get("sub")),
        "correo": datos.get("email", ""),
        "sede": datos.get("sede", ""),
        "grupos": sorted(grupos_normalizados(datos)),
    }
    session["id_token"] = tokens.get("id_token", "")
    current_app.logger.info("Inicio de sesión: %s", session["usuario"]["nombre"])
    return redirect(pendiente["siguiente"])


@rutas.get("/logout")
def cerrar_sesion():
    id_token = session.get("id_token")
    session.clear()
    regreso = url_for("rutas.inicio", _external=True)
    try:
        return redirect(oidc().url_cierre(id_token, regreso))
    except ErrorOIDC:
        return redirect(regreso)


# --- Páginas internas (requieren cuenta del grupo grp-trazabilidad) ----------
@rutas.get("/")
def inicio():
    if not session.get("usuario"):
        return render_template("inicio.html")
    return redirect(url_for("rutas.lista_lotes"))


@rutas.get("/lotes")
@requiere_login
def lista_lotes():
    texto = request.args.get("q", "").strip()[:40]
    return render_template("lotes.html", lotes=repo().listar_lotes(texto or None), texto=texto)


@rutas.route("/lotes/nuevo", methods=["GET", "POST"])
@requiere_login
def nuevo_lote():
    if request.method == "GET":
        return render_template("nuevo.html", sedes=SEDES, datos={}, errores=[])
    revisar_csrf()
    datos, errores = validar_lote(request.form)
    if not errores:
        try:
            repo().crear_lote(datos, session["usuario"]["nombre"])
            flash(f"Lote {datos['codigo']} registrado.")
            return redirect(url_for("rutas.detalle_lote", codigo=datos["codigo"]))
        except LoteDuplicado:
            errores.append(f"Ya existe un lote con el código {datos['codigo']}.")
    return render_template("nuevo.html", sedes=SEDES, datos=request.form, errores=errores), 400


@rutas.get("/lotes/<codigo>")
@requiere_login
def detalle_lote(codigo):
    lote = repo().obtener_lote(codigo)
    if lote is None:
        abort(404)
    return render_template("lote.html", lote=lote, sedes=SEDES, etapas=ETAPAS)


@rutas.post("/lotes/<codigo>/eventos")
@requiere_login
def nuevo_evento(codigo):
    revisar_csrf()
    etapa = request.form.get("etapa", "")
    sede = request.form.get("sede", "")
    descripcion = request.form.get("descripcion", "").strip()[:500]
    if etapa not in ETAPAS or sede not in SEDES:
        abort(400, "Etapa o sede no válida.")
    if not repo().agregar_evento(codigo, etapa, sede, descripcion, session["usuario"]["nombre"]):
        abort(404)
    flash(f"Etapa «{etapa}» registrada.")
    return redirect(url_for("rutas.detalle_lote", codigo=codigo))


def validar_lote(formulario):
    errores = []
    codigo = formulario.get("codigo", "").strip().upper()
    producto = formulario.get("producto", "").strip()
    sede = formulario.get("sede_origen", "")
    if not PATRON_CODIGO.match(codigo):
        errores.append("El código debe tener de 3 a 40 letras mayúsculas, números o guiones.")
    if not 2 <= len(producto) <= 80:
        errores.append("El producto debe tener entre 2 y 80 caracteres.")
    if sede not in SEDES:
        errores.append("Elige una sede de origen válida.")
    try:
        fecha = date.fromisoformat(formulario.get("fecha_cosecha", ""))
    except ValueError:
        fecha = None
        errores.append("La fecha de cosecha no es válida.")
    try:
        cantidad = Decimal(formulario.get("cantidad_kg", ""))
        if not cantidad > 0:
            raise InvalidOperation
    except InvalidOperation:
        cantidad = None
        errores.append("La cantidad debe ser un número mayor que cero.")
    datos = {"codigo": codigo, "producto": producto, "sede_origen": sede,
             "fecha_cosecha": fecha, "cantidad_kg": cantidad}
    return datos, errores


# --- Consulta pública (por ejemplo, desde un código QR en el empaque) ---------
@rutas.get("/consulta/<codigo>")
def consulta(codigo):
    datos = repo().consulta_publica(codigo)
    if datos is None:
        abort(404)
    return render_template("consulta.html", lote=datos)


@rutas.get("/api/consulta/<codigo>")
def api_consulta(codigo):
    datos = repo().consulta_publica(codigo)
    if datos is None:
        return jsonify({"error": "lote no encontrado"}), 404
    datos = dict(datos)
    datos["fecha_cosecha"] = datos["fecha_cosecha"].isoformat()
    datos["etapas"] = [dict(e, registrado_en=e["registrado_en"].isoformat())
                       for e in datos["etapas"]]
    return jsonify(datos)


# --- Salud: la usan Docker, Zabbix y la prueba de carga ---------------------
@rutas.get("/salud")
def salud():
    try:
        repo().salud()
        return jsonify({"estado": "ok", "bd": "ok", "sede": current_app.config["SEDE"]})
    except Exception as error:
        current_app.logger.error("Salud: la base de datos no responde: %s", error)
        return jsonify({"estado": "error", "bd": "sin conexión",
                        "sede": current_app.config["SEDE"]}), 503


# --- Páginas de error amigables ----------------------------------------------
MENSAJES = {
    400: "La petición no es válida.",
    403: "Tu cuenta no pertenece al grupo que tiene acceso al portal (grp-trazabilidad).",
    404: "No encontramos lo que buscas.",
    502: "No se pudo completar el inicio de sesión con Keycloak. Intenta más tarde.",
}


@rutas.app_errorhandler(400)
@rutas.app_errorhandler(403)
@rutas.app_errorhandler(404)
@rutas.app_errorhandler(502)
def pagina_error(error):
    descripcion = getattr(error, "description", None)
    mensaje = descripcion if error.code == 400 and descripcion else MENSAJES[error.code]
    return render_template("error.html", codigo=error.code, mensaje=mensaje), error.code
