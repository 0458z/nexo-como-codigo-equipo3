#!/usr/bin/env bash
# Pruebas de aceptación - Sede Huatusco (Integrante C). Se ejecuta en hua-mon01.
# Uso: sudo bash /vagrant/tests/validar-huatusco.sh   (o .\nexo.ps1 validar -Sede huatusco)
set -uo pipefail
S=/vagrant/secrets/secretos.yml
sec(){ python3 -c "import yaml;print(yaml.safe_load(open('$S'))['$1'])"; }
API=http://127.0.0.1:8081/api_jsonrpc.php
OK=0; FALLA=0
prueba(){ local d="$1"; shift; if out=$("$@" 2>&1); then echo "  [OK]    $d"; OK=$((OK+1)); else echo "  [FALLA] $d"; echo "$out" | sed 's/^/          /' | head -5; FALLA=$((FALLA+1)); fi; }
zbx(){ curl -s -X POST -H 'Content-Type: application/json-rpc' ${TOKEN:+-H "Authorization: Bearer $TOKEN"} \
       -d "{\"jsonrpc\":\"2.0\",\"method\":\"$1\",\"params\":$2,\"id\":1}" $API; }

# SSO del portal: dentro del contenedor del portal se pide un token a Keycloak con el usuario de
# prueba zeta y se valida con el MISMO código del portal (emisor, audiencia, firma y reloj).
LLAVE_NUBE=/tmp/nube-ssh-validar.pem
nube_ssh(){ ssh -i $LLAVE_NUBE -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
                -o ConnectTimeout=8 -o BatchMode=yes nexoadmin@10.10.250.1 "$@"; }
probar_sso(){  # $1 = local | nube
  local py
  py=$(cat <<PY
import os, sys, time, requests, jwt
from app.oidc import ClienteOIDC
c = ClienteOIDC(os.environ["OIDC_ISSUER"], os.environ.get("OIDC_CLIENT_ID", "portal-trazabilidad"),
                os.environ["OIDC_CLIENT_SECRET"], os.environ["OIDC_REDIRECT_URI"], "openid",
                url_navegador=os.environ.get("OIDC_URL_NAVEGADOR", ""))
d = c.descubrimiento()
r = requests.post(d["token_endpoint"], auth=(c.client_id, c.client_secret), timeout=10,
                  data={"grant_type": "password", "username": "zeta", "password": "$(sec usuarios_password_inicial)", "scope": "openid"})
if r.status_code != 200:
    sys.exit(f"Keycloak respondió {r.status_code}: {r.text[:160]}")
t = r.json()["id_token"]
sin = jwt.decode(t, options={"verify_signature": False})
print(f"emisor del token: {sin['iss']} | emisor esperado: {d['issuer']} | desfase de reloj: {int(time.time()) - int(sin['iat'])} s")
c.validar_id_token(t, sin.get("nonce"))
print("token validado por el portal")
PY
)
  if [ "$1" = nube ]; then echo "$py" | nube_ssh 'sudo docker exec -i nexo-portal python -'
  else echo "$py" | docker exec -i nexo-portal python -; fi
}
prueba_sso(){  # muestra siempre el detalle (emisores y reloj) porque sirve para el runbook
  local d="$1" salida; shift
  if salida=$("$@" 2>&1); then echo "  [OK]    $d"; OK=$((OK+1)); else echo "  [FALLA] $d"; FALLA=$((FALLA+1)); fi
  echo "$salida" | tail -n 3 | sed 's/^/          /'
}

echo "== NEXO - validación sede Huatusco ($(hostname -f), $(date '+%F %T')) =="
. /etc/os-release; echo "   SO: $PRETTY_NAME"
echo "-- Red"
prueba "IP de sede 10.10.40.10/16 en la interfaz puente" bash -c "ip -4 -br addr | grep -q '10.10.40.10/16'"
echo "-- Contenedores"
for c in nexo-zabbix-db nexo-zabbix-server nexo-zabbix-web nexo-portal-db nexo-portal; do
  prueba "contenedor $c en ejecución" bash -c "[ \"\$(docker inspect -f '{{.State.Running}}' $c)\" = true ]"
done
echo "-- Monitoreo (Zabbix)"
prueba "API de Zabbix responde" bash -c "curl -s -X POST -H 'Content-Type: application/json-rpc' -d '{\"jsonrpc\":\"2.0\",\"method\":\"apiinfo.version\",\"params\":{},\"id\":1}' $API | jq -e '.result'"
prueba "La contraseña de fábrica del Admin ya no sirve" bash -c "curl -s -X POST -H 'Content-Type: application/json-rpc' -d '{\"jsonrpc\":\"2.0\",\"method\":\"user.login\",\"params\":{\"username\":\"Admin\",\"password\":\"zabbix\"},\"id\":1}' $API | jq -e '.error'"
ZP=$(sec zabbix_admin_password)
TOKEN=$(zbx user.login "{\"username\":\"Admin\",\"password\":\"$ZP\"}" | jq -r '.result // empty')
prueba "Admin entra con la contraseña de secretos.yml" test -n "$TOKEN"
prueba "Puerto 10051 abierto para los agentes" bash -c "timeout 3 bash -c '</dev/tcp/10.10.40.10/10051'"
prueba "Agente local (zabbix-agent2) activo" systemctl is-active --quiet zabbix-agent2
prueba "Correo de alertas apunta al SMTP de Coatepec" bash -c "[ \"\$(curl -s -X POST -H 'Content-Type: application/json-rpc' -H 'Authorization: Bearer $TOKEN' -d '{\"jsonrpc\":\"2.0\",\"method\":\"mediatype.get\",\"params\":{\"filter\":{\"name\":\"Email\"},\"output\":[\"smtp_server\"]},\"id\":1}' $API | jq -r '.result[0].smtp_server')\" = 10.10.20.10 ]"
prueba "Acción de autorregistro 'NEXO: alta de sedes' activa" bash -c "curl -s -X POST -H 'Content-Type: application/json-rpc' -H 'Authorization: Bearer $TOKEN' -d '{\"jsonrpc\":\"2.0\",\"method\":\"action.get\",\"params\":{\"filter\":{\"name\":\"NEXO: alta de sedes\",\"eventsource\":2,\"status\":0}},\"id\":1}' $API | jq -e '.result | length == 1'"
# El autorregistro tarda unos segundos después de encender el agente
for i in $(seq 1 24); do
  N=$(zbx host.get '{"filter":{"host":["hua-mon01"]},"output":["host"]}' | jq -r '.result | length')
  [ "$N" = 1 ] && break; sleep 5
done
prueba "hua-mon01 se registró sola en Zabbix (autorregistro)" test "${N:-0}" = 1
echo "   Equipos registrados: $(zbx host.get '{"output":["host"],"filter":{"status":0}}' | jq -r '[.result[].host] | join(", ")')"
echo "-- Portal de trazabilidad"
prueba "Portal responde en /salud con la base de datos" bash -c "curl -fsS http://127.0.0.1:8090/salud | jq -e '.bd == \"ok\"'"
prueba "Consulta pública del lote CAF-2026-001" bash -c "curl -fsS http://127.0.0.1:8090/api/consulta/CAF-2026-001 | jq -e '.sede_origen == \"Coatepec\"'"
prueba "Las páginas internas exigen iniciar sesión" bash -c "curl -s -o /dev/null -w '%{http_code} %{redirect_url}' http://127.0.0.1:8090/lotes | grep -q '^302 .*/login'"
prueba "Usuario de respaldos respaldo_ro puede leer" bash -c "docker exec nexo-portal-db psql -U respaldo_ro -d trazabilidad -tAc 'SELECT count(*) FROM lotes' | grep -qE '^[1-9]'"
prueba "Usuario de respaldos respaldo_ro NO puede escribir" bash -c "! docker exec nexo-portal-db psql -U respaldo_ro -d trazabilidad -c \"DELETE FROM lotes WHERE codigo='X'\""
prueba_sso "SSO: el portal local obtiene y valida un token de Keycloak (zeta)" probar_sso local
echo "   Últimos errores del portal local:"; docker logs --since 6h nexo-portal 2>&1 | grep -E "ERROR|Callback|Login:" | tail -n 3 | sed 's/^/          /'
echo "-- Nube (túnel WireGuard hacia Azure)"
if [ -f /etc/wireguard/wg0.conf ]; then
  prueba "Interfaz del túnel wg0 activa (10.10.250.2)" bash -c "ip -4 -br addr show wg0 | grep -q '10.10.250.2/'"
  # hasta 2 min de espera: tras recrear la nube, cloud-init levanta el túnel al final
  prueba "La nube responde por el túnel (10.10.250.1:443)" bash -c 'for i in $(seq 1 24); do timeout 5 bash -c "</dev/tcp/10.10.250.1/443" && exit 0; sleep 5; done; exit 1'
  prueba "Saludo WireGuard reciente con la nube (menos de 3 min)" bash -c "t=\$(wg show wg0 latest-handshakes | awk '{print \$2}' | sort -n | tail -1); [ \"\${t:-0}\" -gt 0 ] && [ \$(( \$(date +%s) - t )) -lt 180 ]"
  prueba "Base del portal en la nube alcanzable por el túnel (10.10.100.10:5432)" timeout 5 bash -c '</dev/tcp/10.10.100.10/5432'
  if [ -f /vagrant/secrets/nube-ssh.pem ]; then
    install -m 600 /vagrant/secrets/nube-ssh.pem $LLAVE_NUBE
    prueba_sso "SSO: el portal de Azure obtiene y valida un token de Keycloak por el túnel (zeta)" probar_sso nube
    echo "   Momentos clave en la VM de Azure (para medir el RTO):"
    nube_ssh 'echo "VM arrancó: $(uptime -s) · portal activo desde: $(sudo docker inspect -f "{{.State.StartedAt}}" nexo-portal | cut -c1-19) UTC · túnel activo desde: $(systemctl show wg-quick@wg0 -p ActiveEnterTimestamp --value)"' 2>&1 | sed 's/^/          /'
    echo "   Últimos errores del portal en Azure:"
    nube_ssh 'sudo docker logs --since 6h nexo-portal 2>&1 | grep -E "ERROR|Callback|Login:" | tail -n 3' 2>&1 | sed 's/^/          /'
  fi
  for i in $(seq 1 36); do
    N=$(zbx host.get '{"filter":{"host":["nube-portal01"]},"output":["host"]}' | jq -r '.result | length')
    [ "$N" = 1 ] && break; sleep 5
  done
  prueba "nube-portal01 (Azure) se registró sola en Zabbix por el túnel" test "${N:-0}" = 1
  if [ "${N:-0}" != 1 ] && [ -f /vagrant/secrets/nube-ssh.pem ]; then
    # Diagnóstico de solo lectura: entra a la VM de Azure por SSH DENTRO del túnel
    install -m 600 /vagrant/secrets/nube-ssh.pem /tmp/nube-ssh.pem
    echo "   Diagnóstico del agente en la nube (SSH por el túnel, solo lectura):"
    ssh -i /tmp/nube-ssh.pem -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=8 -o BatchMode=yes \
        -o LogLevel=ERROR nexoadmin@10.10.250.1 \
        'cloud-init status; systemctl is-active zabbix-agent2 zabbix-agent; dpkg -l | grep -i zabbix | cut -c1-70;
         grep -hE "^(Server|ServerActive|Hostname|HostMetadata|Include)=" /etc/zabbix/zabbix_agent*.conf;
         sudo tail -n 12 /var/log/zabbix/zabbix_agent2.log /var/log/zabbix/zabbix_agentd.log 2>/dev/null;
         sudo grep -iE "zabbix|E: |error" /var/log/cloud-init-output.log | tail -n 12' 2>&1 | sed 's/^/          /'
    rm -f /tmp/nube-ssh.pem
    echo "   Bitácora del servidor Zabbix (autorregistro):"
    docker logs --since 30m nexo-zabbix-server 2>&1 | grep -iE "nube|autoreg|cannot|reject" | tail -n 8 | sed 's/^/          /'
  fi
else
  echo "  [INFO]  Sin túnel todavía: la nube no se ha creado (.\\nexo.ps1 up -Sede nube)"
fi
echo "-- Integración con las otras sedes (informativo si la sede aún no existe)"
prueba "Keycloak de Xalapa alcanzable desde Huatusco" curl -fsS -m 5 http://10.10.10.10:8080/realms/sierraverde/.well-known/openid-configuration
prueba "El portal redirige a Keycloak para iniciar sesión" bash -c "curl -s -o /dev/null -w '%{http_code} %{redirect_url}' http://127.0.0.1:8090/login | grep -q '^302 .*protocol/openid-connect/auth'"
if timeout 3 bash -c '</dev/tcp/10.10.20.10/25' 2>/dev/null; then echo "  [INFO]  SMTP de Coatepec (10.10.20.10:25) alcanzable"; else echo "  [INFO]  SMTP de Coatepec aún no disponible (sede B pendiente)"; fi
rm -f $LLAVE_NUBE
echo "== Resultado: $OK correctas, $FALLA fallidas =="
[ "$FALLA" -eq 0 ]
