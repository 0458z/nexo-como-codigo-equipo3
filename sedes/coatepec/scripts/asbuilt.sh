#!/bin/bash
# Genera la seccion "dentro de la VM" de la ficha as-built (Markdown) a partir del sistema en ejecucion.
# La invoca: .\sedes\coatepec\sede.ps1 asbuilt   (agrega los datos del hipervisor y escribe docs/as-built-coatepec.md)
set -u
v() { dpkg-query -W -f='${Version}' "$1" 2>/dev/null || echo "-"; }

echo "## 3. Sistema operativo y red"
echo
echo "| Elemento | Valor |"
echo "|---|---|"
echo "| Nombre de host | \`$(hostname)\` / \`$(hostname -f 2>/dev/null)\` |"
echo "| Sistema operativo | $(. /etc/os-release; echo "$PRETTY_NAME") |"
echo "| Kernel | $(uname -r) |"
echo "| CPU / RAM | $(nproc) vCPU / $(free -m | awk '/Mem:/ {print $2}') MiB |"
ip -4 -o addr show | awk '$2!="lo" && $2!~"^docker" {printf "| Interfaz %s | %s |\n", $2, $4}'
echo "| DNS (resolv.conf) | $(awk '/^nameserver/ {print $2}' /etc/resolv.conf | paste -sd, -) |"
echo

echo "## 4. Software instalado (versiones reales)"
echo
echo "| Servicio | Paquete | Versión |"
echo "|---|---|---|"
for p in postfix dovecot-imapd opendkim dnsmasq mdadm samba nfs-kernel-server docker.io rclone postgresql-client zabbix-agent ansible; do
  echo "| $p | \`$p\` | $(v $p) |"
done
echo "| PostgreSQL (contenedor) | \`$(docker inspect -f '{{.Config.Image}}' trazabilidad-db 2>/dev/null)\` | $(docker exec trazabilidad-db postgres --version 2>/dev/null | awk '{print $3}') |"
echo

echo "## 5. Servicios y puertos en escucha"
echo
echo "| Puerto | Dirección | Proceso |"
echo "|---|---|---|"
ss -Hltnp 2>/dev/null | awk '{split($4,a,":"); port=a[length(a)]; addr=substr($4,1,length($4)-length(port)-1); match($0,/users:\(\("[^"]+"/); proc=substr($0,RSTART+9,RLENGTH-10); print port"|"addr"|"proc}' \
  | sort -t'|' -k1,1n -u | awk -F'|' '{printf "| %s/tcp | %s | %s |\n", $1, $2, $3}'
echo

echo "## 6. Almacenamiento"
echo
echo '```'
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,SERIAL | grep -v '^loop'
echo
mdadm --detail /dev/md/nas | grep -E 'Version|Raid Level|Array Size|Raid Devices|State :|Name :|UUID|active sync'
echo
df -h /srv/nas
echo '```'
echo
echo "| Área (recurso NAS) | Ruta | Grupo | Permisos | Cuota (usado / límite) | Samba | NFS |"
echo "|---|---|---|---|---|---|---|"
for d in /srv/nas/*/; do
  n=$(basename "$d"); [ "$n" = lost+found ] && continue
  unc='\\nas.sierraverde.test\'"$n"
  prj=$(lsattr -pd "$d" | awk '{print $1}')
  q=$(repquota -P -n -s /srv/nas | awk -v p="#$prj" '$1==p {print $3" / "$5}')
  echo "| $n | \`$d\` | $(stat -c %G "$d") | $(stat -c %A "$d") | ${q:-sin cuota} | \`$unc\` | \`10.10.20.10:${d%/}\` |"
done
echo

echo "## 7. Cuentas de la sede"
echo
echo "| Usuario | UID | Grupo (GID) | Buzón | Samba |"
echo "|---|---|---|---|---|"
for u in ana pedro lucia; do
  echo "| $u | $(id -u $u) | $(id -gn $u) ($(id -g $u)) | $u@sierraverde.test | $(pdbedit -L 2>/dev/null | grep -q "^$u:" && echo sí || echo no) |"
done
echo

echo "## 8. Correo y DNS publicado"
echo
echo '```'
cat /var/lib/nexo/dns-records.txt
echo '```'
echo
echo "- Postfix: \`$(postconf -h myhostname)\`, destino \`$(postconf -h mydestination)\`, redes permitidas \`$(postconf -h mynetworks)\`"
echo "- Milter DKIM: \`$(postconf -h smtpd_milters)\`; selector \`lab\`; llave RSA $(openssl rsa -in /etc/dkim/lab.private -noout -text 2>/dev/null | head -1 | grep -o '[0-9]* bit')"
echo "- IMAP: Dovecot $(dovecot --version | awk '{print $1}'), Maildir en \`~/Maildir\`"
echo

echo "## 9. Respaldos"
echo
echo "| Elemento | Valor |"
echo "|---|---|"
echo "| Programación | \`$(systemctl show nexo-backup.timer -p TimersCalendar --value | grep -o 'OnCalendar=[^;]*')\` (persistente) |"
echo "| Próxima ejecución | $(systemctl list-timers nexo-backup.timer --no-pager | awk 'NR==2 {print $1, $2, $3}') |"
echo "| Destino 1 (NAS/RAID) | \`/srv/nas/administracion/respaldos\` |"
echo "| Destino 2 (nube) | $(grep -q '^RCLONE_CONFIG_NUBE_TYPE=.\+' /etc/nexo-backup.env && echo "rclone remoto \`nube\`, bucket \`$(grep ^BACKUP_BUCKET= /etc/nexo-backup.env | cut -d= -f2)\`" || echo 'PENDIENTE: credenciales de la nube (C)') |"
echo "| Retención NAS | $(grep ^BACKUP_KEEP_DAYS= /etc/nexo-backup.env | cut -d= -f2) días |"
echo "| Último respaldo | $(readlink /srv/nas/administracion/respaldos/ultimo.sql.gz 2>/dev/null || echo ninguno) |"
echo

echo "## 10. Monitoreo"
echo
echo '```'
grep -vE '^#|^$' /etc/zabbix/zabbix_agentd.conf.d/nexo.conf
echo '```'
