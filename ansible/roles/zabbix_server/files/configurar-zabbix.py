#!/usr/bin/env python3
"""Configura el servidor Zabbix de la Parte C SIN CLICS (por su API).

Qué deja listo (y se puede ejecutar muchas veces: es idempotente):
  1. Cambia la contraseña por defecto del usuario Admin por la de secretos.yml.
  2. Crea el grupo de equipos "Sedes NEXO".
  3. Importa las plantillas .yaml de la carpeta de plantillas (p. ej. la de Coatepec).
  4. Configura el correo de alertas con el servidor de la Parte B.
  5. Le pone al Admin el buzón que recibe las alertas y activa el envío.
  6. Crea las reglas de AUTORREGISTRO: cuando un agente se presenta con
     "sierraverde" en su metadata, Zabbix lo da de alta solo y le asigna
     plantillas según las palabras de su metadata (linux, windows, coatepec...).

Solo usa la biblioteca estándar de Python (viene con Debian 13).
Configuración por variables de entorno (ver VARIABLES abajo).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

VARIABLES = {
    "ZBX_URL": "http://127.0.0.1:8081/api_jsonrpc.php",
    "ZBX_ADMIN_PASSWORD": None,               # obligatoria (de secretos.yml)
    "ZBX_SMTP_SERVER": "10.10.20.10",         # correo de Coatepec (Parte B)
    "ZBX_SMTP_PORT": "25",
    "ZBX_SMTP_HELO": "sierraverde.test",
    "ZBX_SMTP_EMAIL": "zabbix@sierraverde.test",
    "ZBX_ALERTAS_PARA": "ana@sierraverde.test",
    "ZBX_PLANTILLAS_DIR": str(Path(__file__).parent / "plantillas"),
    "ZBX_GRUPO": "Sedes NEXO",
    # palabra de la metadata = plantillas que se enlazan (separadas por coma)
    "ZBX_REGLAS": ("linux=Linux by Zabbix agent active;"
                   "windows=Windows by Zabbix agent active;"
                   "coatepec=NEXO Sede"),
}
CONTRASENA_DE_FABRICA = "zabbix"
ACCION_ALERTAS = "Report problems to Zabbix administrators"


class ErrorZabbix(Exception):
    pass


class Zabbix:
    """Cliente mínimo de la API JSON-RPC de Zabbix 7.0."""

    def __init__(self, url):
        self.url = url
        self.token = None
        self._id = 0

    def llamar(self, metodo, parametros=None):
        self._id += 1
        cuerpo = json.dumps({"jsonrpc": "2.0", "method": metodo,
                             "params": parametros if parametros is not None else {},
                             "id": self._id}).encode()
        cabeceras = {"Content-Type": "application/json-rpc"}
        if self.token and metodo not in ("apiinfo.version", "user.login"):
            cabeceras["Authorization"] = f"Bearer {self.token}"
        peticion = urllib.request.Request(self.url, data=cuerpo, headers=cabeceras)
        with urllib.request.urlopen(peticion, timeout=30) as respuesta:
            datos = json.loads(respuesta.read())
        if "error" in datos:
            error = datos["error"]
            raise ErrorZabbix(f"{metodo}: {error.get('message')} {error.get('data', '')}".strip())
        return datos["result"]


def log(mensaje):
    print(f"[zabbix] {mensaje}", flush=True)


def esperar_api(zbx, segundos=300):
    limite = time.time() + segundos
    while True:
        try:
            version = zbx.llamar("apiinfo.version")
            log(f"API disponible (Zabbix {version})")
            return version
        except (urllib.error.URLError, OSError, ErrorZabbix, ValueError) as error:
            if time.time() > limite:
                raise SystemExit(f"[zabbix] La API no respondió a tiempo: {error}")
            time.sleep(5)


def iniciar_sesion(zbx, contrasena):
    """Entra con la contraseña nueva; si aún es la de fábrica, la cambia."""
    try:
        zbx.token = zbx.llamar("user.login", {"username": "Admin", "password": contrasena})
        log("Sesión iniciada como Admin (contraseña ya configurada)")
        return False
    except ErrorZabbix:
        pass
    zbx.token = zbx.llamar("user.login", {"username": "Admin", "password": CONTRASENA_DE_FABRICA})
    admin = zbx.llamar("user.get", {"filter": {"username": "Admin"}, "output": ["userid"]})[0]
    zbx.llamar("user.update", {"userid": admin["userid"], "current_passwd": CONTRASENA_DE_FABRICA,
                               "passwd": contrasena})
    zbx.token = zbx.llamar("user.login", {"username": "Admin", "password": contrasena})
    log("Contraseña de fábrica del Admin reemplazada")
    return True


def asegurar_grupo(zbx, nombre):
    existentes = zbx.llamar("hostgroup.get", {"filter": {"name": [nombre]}, "output": ["groupid"]})
    if existentes:
        return existentes[0]["groupid"], False
    creado = zbx.llamar("hostgroup.create", {"name": nombre})
    log(f"Grupo creado: {nombre}")
    return creado["groupids"][0], True


def importar_plantillas(zbx, carpeta):
    reglas = {
        "template_groups": {"createMissing": True, "updateExisting": True},
        "templates": {"createMissing": True, "updateExisting": True},
        "items": {"createMissing": True, "updateExisting": True},
        "triggers": {"createMissing": True, "updateExisting": True},
        "discoveryRules": {"createMissing": True, "updateExisting": True},
        "graphs": {"createMissing": True, "updateExisting": True},
        "valueMaps": {"createMissing": True, "updateExisting": True},
    }
    archivos = sorted(Path(carpeta).glob("*.yaml")) + sorted(Path(carpeta).glob("*.yml"))
    for archivo in archivos:
        zbx.llamar("configuration.import", {"format": "yaml", "rules": reglas,
                                            "source": archivo.read_text(encoding="utf-8")})
        log(f"Plantilla importada/actualizada: {archivo.name}")
    return len(archivos)


def configurar_correo(zbx, cfg):
    tipos = zbx.llamar("mediatype.get", {"filter": {"type": 0}, "output": ["mediatypeid", "name"]})
    correo = next((t for t in tipos if t["name"] == "Email"), tipos[0] if tipos else None)
    if correo is None:
        raise ErrorZabbix("No existe ningún tipo de medio de correo en Zabbix")
    zbx.llamar("mediatype.update", {
        "mediatypeid": correo["mediatypeid"], "status": 0,
        "smtp_server": cfg["ZBX_SMTP_SERVER"], "smtp_port": cfg["ZBX_SMTP_PORT"],
        "smtp_helo": cfg["ZBX_SMTP_HELO"], "smtp_email": cfg["ZBX_SMTP_EMAIL"],
        "smtp_security": 0, "smtp_authentication": 0,
    })
    log(f"Correo de alertas: {cfg['ZBX_SMTP_SERVER']}:{cfg['ZBX_SMTP_PORT']} sin TLS ni autenticación")
    return correo["mediatypeid"]


def configurar_destinatario(zbx, mediatypeid, destino):
    admin = zbx.llamar("user.get", {"filter": {"username": "Admin"}, "output": ["userid"]})[0]
    zbx.llamar("user.update", {"userid": admin["userid"], "medias": [{
        "mediatypeid": mediatypeid, "sendto": [destino], "active": 0,
        "severity": 63, "period": "1-7,00:00-24:00"}]})
    acciones = zbx.llamar("action.get", {"filter": {"name": ACCION_ALERTAS, "eventsource": 0},
                                         "output": ["actionid", "status"]})
    if acciones and acciones[0]["status"] != "0":
        zbx.llamar("action.update", {"actionid": acciones[0]["actionid"], "status": 0})
        log(f"Acción activada: {ACCION_ALERTAS}")
    log(f"Las alertas llegarán a {destino}")


def leer_reglas(texto):
    reglas = {}
    for parte in filter(None, (p.strip() for p in texto.split(";"))):
        palabra, _, plantillas = parte.partition("=")
        reglas[palabra.strip()] = [p.strip() for p in plantillas.split(",") if p.strip()]
    return reglas


def ids_de_plantillas(zbx, nombres):
    encontradas = zbx.llamar("template.get", {"filter": {"host": nombres},
                                              "output": ["templateid", "host"]})
    por_nombre = {t["host"]: t["templateid"] for t in encontradas}
    faltan = [n for n in nombres if n not in por_nombre]
    return [por_nombre[n] for n in nombres if n in por_nombre], faltan


def asegurar_accion(zbx, nombre, palabras, operaciones):
    condiciones = [{"conditiontype": 24, "operator": 2, "value": p} for p in palabras]
    definicion = {"name": nombre, "status": 0,
                  "filter": {"evaltype": 1, "conditions": condiciones},  # 1 = Y (todas)
                  "operations": operaciones}
    existentes = zbx.llamar("action.get", {"filter": {"name": nombre, "eventsource": 2},
                                           "output": ["actionid"]})
    if existentes:
        zbx.llamar("action.update", dict(definicion, actionid=existentes[0]["actionid"]))
        return "actualizada"
    zbx.llamar("action.create", dict(definicion, eventsource=2))
    return "creada"


def configurar_autorregistro(zbx, grupo_id, reglas):
    estado = asegurar_accion(zbx, "NEXO: alta de sedes", ["sierraverde"], [
        {"operationtype": 2},                                    # agregar equipo
        {"operationtype": 4, "opgroup": [{"groupid": grupo_id}]},  # meterlo al grupo
    ])
    log(f"Autorregistro 'sierraverde' {estado}")
    avisos = []
    for palabra, nombres in reglas.items():
        ids, faltan = ids_de_plantillas(zbx, nombres)
        for nombre in faltan:
            avisos.append(f"La plantilla «{nombre}» no existe todavía (regla '{palabra}')")
        if not ids:
            continue
        estado = asegurar_accion(zbx, f"NEXO: plantillas {palabra}", ["sierraverde", palabra],
                                 [{"operationtype": 6,
                                   "optemplate": [{"templateid": i} for i in ids]}])
        log(f"Autorregistro '{palabra}' {estado} -> {', '.join(n for n in nombres if n not in faltan)}")
    for aviso in avisos:
        log(f"AVISO: {aviso}")
    return avisos


def desactivar_equipo_de_fabrica(zbx):
    """Zabbix trae un equipo "Zabbix server" que busca un agente dentro de su propio
    contenedor (no existe) y saldría en rojo. Se desactiva: la VM hua-mon01 se
    registra sola con su propio agente."""
    equipos = zbx.llamar("host.get", {"filter": {"host": ["Zabbix server"]},
                                      "output": ["hostid", "status"]})
    if equipos and equipos[0]["status"] == "0":
        zbx.llamar("host.update", {"hostid": equipos[0]["hostid"], "status": 1})
        log("Equipo de fábrica 'Zabbix server' desactivado")


def leer_configuracion(entorno):
    cfg = {clave: entorno.get(clave, defecto) for clave, defecto in VARIABLES.items()}
    if not cfg["ZBX_ADMIN_PASSWORD"]:
        raise SystemExit("[zabbix] Falta ZBX_ADMIN_PASSWORD")
    if cfg["ZBX_ADMIN_PASSWORD"] == CONTRASENA_DE_FABRICA:
        raise SystemExit("[zabbix] ZBX_ADMIN_PASSWORD no puede ser la contraseña de fábrica")
    return cfg


def principal(entorno=None, zbx=None):
    cfg = leer_configuracion(os.environ if entorno is None else entorno)
    zbx = zbx or Zabbix(cfg["ZBX_URL"])
    esperar_api(zbx)
    iniciar_sesion(zbx, cfg["ZBX_ADMIN_PASSWORD"])
    desactivar_equipo_de_fabrica(zbx)
    grupo_id, _ = asegurar_grupo(zbx, cfg["ZBX_GRUPO"])
    importar_plantillas(zbx, cfg["ZBX_PLANTILLAS_DIR"])
    mediatypeid = configurar_correo(zbx, cfg)
    configurar_destinatario(zbx, mediatypeid, cfg["ZBX_ALERTAS_PARA"])
    configurar_autorregistro(zbx, grupo_id, leer_reglas(cfg["ZBX_REGLAS"]))
    log("Configuración de Zabbix completa")


if __name__ == "__main__":
    try:
        principal()
    except ErrorZabbix as error:
        sys.exit(f"[zabbix] Error de la API: {error}")
