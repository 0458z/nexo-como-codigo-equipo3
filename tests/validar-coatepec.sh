#!/bin/bash
# Verificacion funcional de la sede Coatepec (se ejecuta con sudo DENTRO de cot-mail01; lo invoca sedes/coatepec/sede.ps1 validar).
# Cada prueba imprime [OK] o [FALLA]; el codigo de salida es el numero de fallas.
set -u
D=sierraverde.test; SEL=lab; FAILS=0
ok() { echo "[OK]    $1"; }
ko() { echo "[FALLA] $1"; FAILS=$((FAILS+1)); }
sec() { echo; echo "=== $1 ==="; }
PW=$(python3 -c 'import json;print(json.load(open("/root/.nexo/vars.json"))["nexo_secrets"]["MAIL_USER_PASSWORD"])')

echo "Verificacion sede Coatepec - $(hostname) - $(date '+%F %T %Z')"
ip -4 -o addr show | awk '{print "  "$2" "$4}'

sec "RAID por software"
cat /proc/mdstat
mdadm --detail /dev/md/nas | grep -E 'Raid Level|Array Size|State :|Active Devices|Failed Devices|/dev/sd'
mdadm --detail /dev/md/nas | grep -Eq 'State : (clean|active)' && ! mdadm --detail /dev/md/nas | grep -q degraded \
  && ok "arreglo /dev/md/nas sano" || ko "arreglo RAID degradado o ausente"
findmnt /srv/nas >/dev/null && ok "montado en /srv/nas ($(df -h --output=size /srv/nas | tail -1 | tr -d ' '))" || ko "/srv/nas no montado"

sec "NAS: Samba y NFS con permisos por area"
ls -ld /srv/nas/*/
for s in administracion produccion calidad; do
  exportfs -v | grep -q "/srv/nas/$s" && ok "NFS exporta $s" || ko "NFS no exporta $s"
done
smbclient -L localhost -U "pedro%$PW" -m SMB3 2>/dev/null | grep -Eq 'produccion' || true
SMBPW=$(python3 -c 'import json;print(json.load(open("/root/.nexo/vars.json"))["nexo_secrets"]["SMB_USER_PASSWORD"])')
smbclient //localhost/produccion -U "pedro%$SMBPW" -c 'ls' >/dev/null 2>&1 && ok "Samba: pedro accede a produccion" || ko "Samba: pedro no accede a produccion"
smbclient //localhost/administracion -U "pedro%$SMBPW" -c 'ls' >/dev/null 2>&1 && ko "Samba: pedro NO deberia acceder a administracion" || ok "Samba: pedro denegado en administracion (permiso por area)"

sec "NAS: cuotas por area (cuota de proyecto ext4; id = GID del area)"
repquota -P -s /srv/nas | grep -E '^#300[1-3]|Project'
for a in administracion:3001 produccion:3002 calidad:3003; do
  n=${a%%:*}; id=${a##*:}
  [ "$(lsattr -pd /srv/nas/$n | awk '{print $1}')" = "$id" ] && repquota -P -n /srv/nas | awk -v p="#$id" '$1==p && $5>0 {f=1} END {exit !f}' \
    && ok "cuota activa en $n ($(df -h --output=size /srv/nas/$n | tail -1 | tr -d ' ') visibles)" || ko "sin cuota en $n"
done
LIM=$(( $(repquota -P -n /srv/nas | awk '$1=="#3003" {print $5}') / 1024 ))
if sudo -u lucia dd if=/dev/zero of=/srv/nas/calidad/.prueba-cuota bs=1M count=$((LIM + 20)) 2>&1 | grep -q 'quota exceeded'; then
  ok "lucia no puede escribir mas de ${LIM} MiB en calidad (Disk quota exceeded)"
else ko "la cuota de calidad no se aplico"; fi
rm -f /srv/nas/calidad/.prueba-cuota

sec "DNS de laboratorio: MX, SPF, DKIM, DMARC"
echo "MX:    $(dig +short MX $D @127.0.0.1)"
echo "SPF:   $(dig +short TXT $D @127.0.0.1)"
echo "DMARC: $(dig +short TXT _dmarc.$D @127.0.0.1)"
echo "DKIM:  $(dig +short TXT $SEL._domainkey.$D @127.0.0.1 | cut -c1-90)..."
dig +short MX $D @127.0.0.1 | grep -q "mail.$D" && ok "registro MX" || ko "registro MX"
dig +short TXT $D @127.0.0.1 | grep -q 'v=spf1' && ok "registro SPF" || ko "registro SPF"
dig +short TXT _dmarc.$D @127.0.0.1 | grep -q 'v=DMARC1' && ok "registro DMARC" || ko "registro DMARC"
opendkim-testkey -d $D -s $SEL -vvv 2>&1 | tail -3
opendkim-testkey -d $D -s $SEL -vvv 2>&1 | grep -q 'key OK' && ok "opendkim-testkey: la llave publicada coincide con la privada" || ko "opendkim-testkey"

sec "Correo: envio ana -> pedro, firma DKIM y lectura por IMAP"
SUBJ="NEXO verificacion $(date +%s)"
echo "Mensaje de prueba de la sede Coatepec $(date)" | sudo -u ana mail -s "$SUBJ" -r "ana@$D" "pedro@$D"
MSG=""
for i in $(seq 1 20); do
  MSG=$(grep -l "Subject: $SUBJ" /home/pedro/Maildir/new/* 2>/dev/null | head -1); [ -n "$MSG" ] && break; sleep 1
done
if [ -n "$MSG" ]; then
  ok "entregado en el buzon de pedro ($MSG)"
  echo "--- encabezados relevantes ---"
  grep -E '^(From|To|Subject|DKIM-Signature|Authentication-Results):' "$MSG" | cut -c1-160
  grep -A3 '^DKIM-Signature:' "$MSG" | head -4
  echo "------------------------------"
  grep -q '^DKIM-Signature:' "$MSG" && ok "mensaje firmado con DKIM (d=$D s=$SEL)" || ko "mensaje sin DKIM-Signature"
  dkimverify < "$MSG" 2>&1 | tail -1
  dkimverify < "$MSG" 2>&1 | grep -q 'signature ok' && ok "firma DKIM VALIDA (dkimverify contra el DNS)" || ko "firma DKIM invalida"
else
  ko "el correo no llego al buzon de pedro"; tail -20 /var/log/mail.log 2>/dev/null || journalctl -u postfix -n 20 --no-pager
fi
N=$(curl -s --url "imap://127.0.0.1/INBOX" --user "pedro:$PW" -X 'STATUS INBOX (MESSAGES)' | grep -o 'MESSAGES [0-9]*')
[ "${N#MESSAGES }" -gt 0 ] 2>/dev/null && ok "IMAP (Dovecot): pedro inicia sesion y ve su buzon ($N)" || ko "IMAP: no se pudo leer el buzon de pedro ($N)"

sec "Respaldo automatico de la BD de trazabilidad y restauracion"
systemctl list-timers nexo-backup.timer --no-pager | head -2
systemctl start nexo-backup.service && ok "respaldo ejecutado (nexo-backup.service)" || ko "respaldo fallo"
journalctl -u nexo-backup.service -n 4 --no-pager -o cat
ls -l /srv/nas/administracion/respaldos | tail -4
/usr/local/bin/restore-db.sh ultimo && ok "respaldo restaurado y comprobado" || ko "restauracion"

sec "Monitoreo"
systemctl is-active --quiet zabbix-agent && ok "agente Zabbix activo (servidor: $(grep ^Server= /etc/zabbix/zabbix_agentd.conf.d/nexo.conf | cut -d= -f2))" || ko "agente Zabbix"
grep -q '^HostMetadata=sierraverde linux coatepec' /etc/zabbix/zabbix_agentd.conf.d/nexo.conf && ok "metadata de autorregistro: sierraverde linux coatepec" || ko "metadata de autorregistro"

sec "Red: IP del plan y ruta a la nube por hua-mon01"
ip -4 -o addr show dev enp0s8 | grep -q ' 10.10.20.10/16 ' && ok "cot-mail01 = 10.10.20.10/16 (modo puente)" || ko "IP de sede 10.10.20.10/16"
ip route show 10.10.100.0/24 | grep -q 'via 10.10.40.10' && ok "ruta 10.10.100.0/24 via 10.10.40.10 (WireGuard de hua-mon01)" || ko "ruta a la nube"

sec "Servicios"
for s in postfix dovecot opendkim dnsmasq smbd nfs-server docker mdmonitor; do
  systemctl is-active --quiet $s && ok "servicio $s activo" || ko "servicio $s inactivo"
done

echo; echo "RESULTADO: $FAILS falla(s)"
exit $FAILS
