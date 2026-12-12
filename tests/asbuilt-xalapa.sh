#!/usr/bin/env bash
# Genera la ficha as-built de xal-idm01 a partir del estado REAL de la VM.
# Uso: sudo bash /vagrant/tests/asbuilt-xalapa.sh  -> docs/as-built/xalapa-generado.md
set -uo pipefail
OUT=/vagrant/docs/as-built/xalapa-generado.md; mkdir -p "$(dirname "$OUT")"
S=/vagrant/secrets/secretos.yml; sec(){ python3 -c "import yaml;print(yaml.safe_load(open('$S'))['$1'])"; }
. /etc/os-release
RO=$(sec ldap_readonly_password); BASE=dc=sierraverde,dc=test
{
echo "# Ficha as-built generada — $(hostname -f)"
echo
echo "> Generada automáticamente por \`tests/asbuilt-xalapa.sh\` el $(date '+%Y-%m-%d %H:%M %Z') a partir del estado real de la VM. No editar a mano."
echo
echo "## Sistema"
echo
echo "| Campo | Valor |"
echo "| --- | --- |"
echo "| Hostname | \`$(hostname -f)\` |"
echo "| Sistema operativo | $PRETTY_NAME (kernel $(uname -r)) |"
echo "| vCPU | $(nproc) |"
echo "| RAM | $(free -m | awk '/Mem:/{print $2}') MB |"
echo "| Disco raíz | $(df -h / | awk 'NR==2{print $2" ("$5" usado)"}') |"
echo "| Docker | $(docker version --format '{{.Server.Version}}' 2>/dev/null) |"
echo "| Ansible | $(ansible --version | head -1 | sed 's/ansible //') |"
echo "| Usuario administrativo | \`$(sec usuario_vm)\` (grupos: $(id -nG $(sec usuario_vm) | tr ' ' ',')) |"
echo
echo "## Red"
echo
echo "| Interfaz | Estado | Direcciones IPv4 | MAC |"
echo "| --- | --- | --- | --- |"
for i in $(ls /sys/class/net | grep -E '^(eth|enp)'); do
  echo "| $i | $(cat /sys/class/net/$i/operstate) | $(ip -4 -o addr show $i | awk '{print $4}' | paste -sd ', ') | $(cat /sys/class/net/$i/address) |"
done
echo
echo "## Contenedores"
echo
echo "| Contenedor | Imagen | Estado | Puertos |"
echo "| --- | --- | --- | --- |"
docker ps --format '| {{.Names}} | `{{.Image}}` | {{.Status}} | {{.Ports}} |' | sort
echo
echo "## Volúmenes persistentes"
echo
docker volume ls --format '- `{{.Name}}`' | grep nexo
echo
echo "## DNS (zona sierraverde.test)"
echo
echo "| Consulta | Respuesta |"
echo "| --- | --- |"
for q in "xal-idm01 A" "sso CNAME" "mail CNAME" "sierraverde.test MX" "_dmarc TXT"; do
  set -- $q; n=$1; [ "$n" = sierraverde.test ] || n="$n.sierraverde.test"
  echo "| \`$n $2\` | \`$(dig +short @127.0.0.1 $n $2 | paste -sd ' ')\` |"
done
echo
echo "## Directorio LDAP"
echo
echo "| Unidad organizacional | Entradas directas |"
echo "| --- | --- |"
for ou in $(ldapsearch -x -LLL -H ldap://127.0.0.1 -D cn=readonly,$BASE -w "$RO" -b $BASE -s one '(objectClass=organizationalUnit)' ou | awk '/^ou:/{print $2}'); do
  n=$(ldapsearch -x -LLL -H ldap://127.0.0.1 -D cn=readonly,$BASE -w "$RO" -b ou=$ou,$BASE -s one dn | grep -c '^dn:')
  echo "| ou=$ou | $n |"
done
echo
echo "Usuarios: $(ldapsearch -x -LLL -H ldap://127.0.0.1 -D cn=readonly,$BASE -w "$RO" -b $BASE '(objectClass=inetOrgPerson)' uid | awk '/^uid:/{print $2}' | paste -sd ', ')"
echo
echo "## Proveedor de identidad"
echo
echo "| Campo | Valor |"
echo "| --- | --- |"
echo "| Salud de Keycloak | $(curl -s http://127.0.0.1:9000/health/ready | jq -r .status) |"
echo "| Emisor OIDC | \`$(curl -s http://localhost:8080/realms/sierraverde/.well-known/openid-configuration | jq -r .issuer)\` (visto desde la VM) |"
} > "$OUT"
echo "Generado $OUT"
