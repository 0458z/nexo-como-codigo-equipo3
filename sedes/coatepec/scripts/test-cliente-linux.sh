#!/bin/bash
# Pruebas desde el cliente Linux (10.10.20.20) contra el NAS y el correo de Coatepec (10.10.20.10).
# Uso: sudo bash test-cliente-linux.sh /tmp/nexo-test.env   (el archivo trae MAIL_PW y se borra al leerlo)
set -u
. "$1"; rm -f "$1"
NAS=10.10.20.10; D=sierraverde.test; FAILS=0
ok() { echo "[OK]    $1"; }
ko() { echo "[FALLA] $1"; FAILS=$((FAILS+1)); }
echo "Cliente Linux: $(hostname) $(ip -4 -o addr show dev enp0s8 | awk '{print $4}') - $(date '+%F %T')"

echo; echo "=== Montaje NFS desde el cliente Linux ==="
for a in administracion produccion calidad; do
  mountpoint -q /mnt/nas/$a || mount -t nfs -o vers=4.2 $NAS:/srv/nas/$a /mnt/nas/$a
done
findmnt -t nfs4 -o TARGET,SOURCE,FSTYPE,OPTIONS | cut -c1-120
probar() { # usuario area esperado(si/no)
  f=/mnt/nas/$2/prueba-nfs-$1.txt
  if sudo -u "$1" sh -c "echo 'escrito por $1 desde $(hostname)' > $f" 2>/dev/null; then r=si; else r=no; fi
  [ "$r" = "$3" ] && ok "$1 escribe en $2: $r (esperado $3)" || ko "$1 escribe en $2: $r (esperado $3)"
}
probar pedro produccion si
probar pedro administracion no
probar ana administracion si
probar lucia calidad si
probar lucia produccion no
probar root produccion no   # root_squash
echo 'Contenido de produccion visto por pedro (UID/GID numericos):'; sudo -u pedro ls -ln /mnt/nas/produccion

echo; echo "=== Correo por la red: SMTP (envio) e IMAP (recepcion) ==="
SUBJ="Prueba desde cliente $(date +%s)"
printf 'From: ana@%s\r\nTo: pedro@%s\r\nSubject: %s\r\n\r\nEnviado por SMTP desde el cliente Linux.\r\n' $D $D "$SUBJ" > /tmp/msg.txt
curl -s --url "smtp://$NAS" --mail-from "ana@$D" --mail-rcpt "pedro@$D" -T /tmp/msg.txt && ok "SMTP: ana envia a pedro via $NAS:25" || ko "SMTP"
sleep 3
UID_=$(curl -s --url "imap://$NAS/INBOX" --user "pedro:$MAIL_PW" -X "SEARCH SUBJECT \"$SUBJ\"" | tr -d '\r' | grep -o '[0-9]*$' | tail -1)
if [ -n "$UID_" ]; then
  ok "IMAP: pedro encuentra el mensaje (#$UID_) en su buzon"
  curl -s --url "imap://$NAS/INBOX;MAILINDEX=$UID_;SECTION=HEADER.FIELDS%20(FROM%20SUBJECT%20DKIM-SIGNATURE)" --user "pedro:$MAIL_PW" | tr -d '\r' | cut -c1-140
else
  ko "IMAP: el mensaje no aparece en el buzon de pedro"
fi
for a in administracion produccion calidad; do umount /mnt/nas/$a; done
echo; echo "RESULTADO: $FAILS falla(s)"; exit $FAILS
