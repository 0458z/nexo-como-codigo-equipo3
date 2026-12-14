"""Pruebas del script de configuración con un Zabbix "de mentira" en memoria."""
import importlib.util
from pathlib import Path

import pytest

RUTA = Path(__file__).resolve().parents[2] / "ansible" / "roles" / "zabbix_server" / "files" / "configurar-zabbix.py"
spec = importlib.util.spec_from_file_location("configurar_zabbix", RUTA)
cz = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cz)


class ZabbixFalso:
    def __init__(self):
        self.token = None
        self.contrasena = "zabbix"
        self.grupos = {}
        self.plantillas = {"Linux by Zabbix agent active": "101", "Windows by Zabbix agent active": "102"}
        self.importados = []
        self.correo = {"mediatypeid": "1", "name": "Email", "status": "1"}
        self.medias = []
        self.acciones = {ACC: {"actionid": "3", "status": "1", "eventsource": 0}}
        self.hosts = {"Zabbix server": {"hostid": "10084", "status": "0"}}
        self.llamadas = []

    def llamar(self, metodo, p=None):
        p = p or {}
        self.llamadas.append(metodo)
        if metodo == "apiinfo.version":
            return "7.0.10"
        if metodo == "user.login":
            if p["password"] != self.contrasena:
                raise cz.ErrorZabbix("Incorrect user name or password")
            return "tok-" + p["password"]
        if metodo == "user.get":
            return [{"userid": "1"}]
        if metodo == "user.update":
            if "passwd" in p:
                assert p["current_passwd"] == self.contrasena
                self.contrasena = p["passwd"]
            if "medias" in p:
                self.medias = p["medias"]
            return {"userids": ["1"]}
        if metodo == "host.get":
            h = self.hosts.get(p["filter"]["host"][0])
            return [h] if h else []
        if metodo == "host.update":
            for h in self.hosts.values():
                if h["hostid"] == p["hostid"]:
                    h["status"] = str(p["status"])
            return {}
        if metodo == "hostgroup.get":
            n = p["filter"]["name"][0]
            return [{"groupid": self.grupos[n]}] if n in self.grupos else []
        if metodo == "hostgroup.create":
            self.grupos[p["name"]] = str(50 + len(self.grupos))
            return {"groupids": [self.grupos[p["name"]]]}
        if metodo == "configuration.import":
            self.importados.append(p["source"])
            if "NEXO Sede" in p["source"]:
                self.plantillas["NEXO Sede"] = "200"
            return True
        if metodo == "mediatype.get":
            return [dict(self.correo)]
        if metodo == "mediatype.update":
            self.correo.update(p)
            return {}
        if metodo == "template.get":
            return [{"host": n, "templateid": self.plantillas[n]} for n in p["filter"]["host"] if n in self.plantillas]
        if metodo == "action.get":
            a = self.acciones.get(p["filter"]["name"])
            return [a] if a and a["eventsource"] == p["filter"]["eventsource"] else []
        if metodo == "action.create":
            self.acciones[p["name"]] = dict(p, actionid=str(100 + len(self.acciones)), status=str(p["status"]))
            return {}
        if metodo == "action.update":
            for a in self.acciones.values():
                if a["actionid"] == p["actionid"]:
                    a.update({k: (str(v) if k == "status" else v) for k, v in p.items()})
            return {}
        raise AssertionError(f"Método inesperado: {metodo}")


ACC = cz.ACCION_ALERTAS


@pytest.fixture
def entorno(tmp_path):
    (tmp_path / "nexo-sede.yaml").write_text("zabbix_export:\n  templates:\n    - template: NEXO Sede\n")
    # Valor inventado solo para la prueba (no es una contraseña real).
    return {"ZBX_ADMIN_PASSWORD": "a1b2c3d4e5f60718293a4b5c6d7e8f90", "ZBX_PLANTILLAS_DIR": str(tmp_path)}  # gitleaks:allow


def test_configuracion_completa(entorno, monkeypatch):
    monkeypatch.setattr(cz.time, "sleep", lambda s: None)
    z = ZabbixFalso()
    cz.principal(entorno, z)
    assert z.contrasena == entorno["ZBX_ADMIN_PASSWORD"]
    assert z.hosts["Zabbix server"]["status"] == "1"
    assert "Sedes NEXO" in z.grupos
    assert len(z.importados) == 1
    assert z.correo["smtp_server"] == "10.10.20.10" and z.correo["smtp_port"] == "25"
    assert z.correo["smtp_security"] == 0 and z.correo["smtp_authentication"] == 0
    assert z.medias[0]["sendto"] == ["ana@sierraverde.test"]
    assert z.acciones[ACC]["status"] == "0"
    alta = z.acciones["NEXO: alta de sedes"]
    assert alta["eventsource"] == 2
    assert alta["filter"]["conditions"] == [{"conditiontype": 24, "operator": 2, "value": "sierraverde"}]
    assert {"operationtype": 4, "opgroup": [{"groupid": z.grupos["Sedes NEXO"]}]} in alta["operations"]
    assert z.acciones["NEXO: plantillas linux"]["operations"][0]["optemplate"] == [{"templateid": "101"}]
    assert z.acciones["NEXO: plantillas coatepec"]["operations"][0]["optemplate"] == [{"templateid": "200"}]


def test_segunda_ejecucion_no_duplica(entorno, monkeypatch):
    monkeypatch.setattr(cz.time, "sleep", lambda s: None)
    z = ZabbixFalso()
    cz.principal(entorno, z)
    acciones, grupos = len(z.acciones), dict(z.grupos)
    z.llamadas.clear()
    cz.principal(entorno, z)
    assert len(z.acciones) == acciones and z.grupos == grupos
    assert "action.create" not in z.llamadas and "hostgroup.create" not in z.llamadas
    assert z.llamadas.count("user.login") == 1  # entra directo con la contraseña nueva


def test_plantilla_faltante_avisa_sin_fallar(entorno, monkeypatch, tmp_path_factory):
    monkeypatch.setattr(cz.time, "sleep", lambda s: None)
    vacia = tmp_path_factory.mktemp("sin_plantillas")
    entorno = dict(entorno, ZBX_PLANTILLAS_DIR=str(vacia))
    z = ZabbixFalso()
    cz.principal(entorno, z)
    assert "NEXO: plantillas coatepec" not in z.acciones
    assert "NEXO: plantillas windows" in z.acciones


def test_rechaza_contrasena_de_fabrica():
    with pytest.raises(SystemExit):
        cz.leer_configuracion({"ZBX_ADMIN_PASSWORD": "zabbix"})
    with pytest.raises(SystemExit):
        cz.leer_configuracion({})


def test_leer_reglas():
    r = cz.leer_reglas("linux=A, B;windows=C;")
    assert r == {"linux": ["A", "B"], "windows": ["C"]}
