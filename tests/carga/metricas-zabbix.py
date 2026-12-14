#!/usr/bin/env python3
"""Exporta de Zabbix las métricas de un equipo en una ventana de tiempo (Integrante C).

Uso: metricas-zabbix.py <equipo> <desde_unix> <hasta_unix> <salida.csv>
Relaciona la prueba de carga con lo observado en el monitoreo (U2).
"""
import csv
import json
import sys
import urllib.request

import yaml

equipo, desde, hasta, salida = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
API = 'http://127.0.0.1:8081/api_jsonrpc.php'
clave_admin = yaml.safe_load(open('/vagrant/secrets/secretos.yml'))['zabbix_admin_password']


def api(metodo, params, token=None):
    cab = {'Content-Type': 'application/json-rpc'}
    if token:
        cab['Authorization'] = 'Bearer ' + token
    datos = json.dumps({'jsonrpc': '2.0', 'method': metodo, 'params': params, 'id': 1}).encode()
    r = json.load(urllib.request.urlopen(urllib.request.Request(API, datos, cab), timeout=20))
    if 'error' in r:
        sys.exit(f'   [INFO] Zabbix {metodo}: {r["error"].get("data")}')
    return r['result']


token = api('user.login', {'username': 'Admin', 'password': clave_admin})
equipos = api('host.get', {'filter': {'host': [equipo]}, 'output': ['hostid']}, token)
if not equipos:
    sys.exit(f'   [INFO] {equipo} no está registrado en Zabbix; no hay métricas que exportar')
hid = equipos[0]['hostid']
claves = ['system.cpu.util', 'system.cpu.load[all,avg1]', 'vm.memory.utilization']
items = api('item.get', {'hostids': hid, 'filter': {'key_': claves},
                         'output': ['itemid', 'key_', 'name', 'value_type', 'units']}, token)
items += [i for i in api('item.get', {'hostids': hid, 'search': {'key_': 'net.if.'},
                                      'output': ['itemid', 'key_', 'name', 'value_type', 'units']}, token)
          if 'eth0' in i['key_'] and ('net.if.in' in i['key_'] or 'net.if.out' in i['key_'])]
filas = []
for it in items:
    if it['value_type'] not in ('0', '3'):
        continue
    hist = api('history.get', {'history': int(it['value_type']), 'itemids': it['itemid'], 'time_from': desde,
                               'time_till': hasta, 'sortfield': 'clock', 'sortorder': 'ASC', 'output': 'extend'}, token)
    for h in hist:
        filas.append([it['key_'], it['name'], it['units'], h['clock'], h['value']])
with open(salida, 'w', newline='') as f:
    w = csv.writer(f)
    w.writerow(['clave', 'nombre', 'unidad', 'clock', 'valor'])
    w.writerows(filas)
cpu = [float(f[4]) for f in filas if f[0] == 'system.cpu.util']
print(f'   Zabbix ({equipo}): {len(filas)} valores exportados'
      + (f'; CPU máxima observada {max(cpu):.1f} %' if cpu else '; sin valores de CPU en la ventana'))
