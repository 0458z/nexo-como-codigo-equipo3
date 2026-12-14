#!/usr/bin/env bash
# Prueba de carga automatizada del portal de trazabilidad (Integrante C · U2 Rendimiento).
# Se ejecuta en hua-mon01:  sudo bash /vagrant/tests/carga/ejecutar-carga.sh [nube|huatusco]
# Desde Windows:            6-carga.bat   o   nexo.ps1 carga [-Sede huatusco]
# Deja la evidencia en evidencias/carga/<fecha>-<destino>/ (resumen de k6, series, escalones,
# CPU del servidor cada 5 s y métricas de Zabbix de la misma ventana).
set -uo pipefail
DESTINO=${1:-nube}
DIR=/vagrant/tests/carga
SEC=/vagrant/secrets
if [ "$DESTINO" = nube ]; then
  REGION=$(cat $SEC/nube-region.txt 2>/dev/null || echo southcentralus)
  URL="https://sierraverde-portal-eq3.${REGION}.cloudapp.azure.com"
  EQUIPO=nube-portal01
else
  URL="http://10.10.40.10:8090"
  EQUIPO=hua-mon01
fi
ESCALONES=${ESCALONES:-5,10,25,50,100,150,200,300}
DURACION=${DURACION:-40}
SALIDA=/vagrant/evidencias/carga/$(date +%Y%m%d-%H%M)-$DESTINO
TMP=$(mktemp -d)
mkdir -p "$SALIDA"
echo "== NEXO - prueba de carga del portal ($DESTINO, $(date '+%F %T')) =="
echo "   URL: $URL"
echo "   Escalones (peticiones/s): $ESCALONES · ${DURACION} s estables por escalón"
curl -fsS -m 15 "$URL/salud" >/dev/null || { echo "[ERROR] el portal no responde en $URL/salud"; exit 1; }

# CPU y memoria del servidor cada 5 s durante la prueba (en la nube, por SSH DENTRO del túnel)
if [ "$DESTINO" = nube ] && [ -f $SEC/nube-ssh.pem ]; then
  install -m 600 $SEC/nube-ssh.pem "$TMP/llave"
  ssh -i "$TMP/llave" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
      -o ConnectTimeout=8 nexoadmin@10.10.250.1 "vmstat -n -t 5 400" > "$SALIDA/vmstat.txt" 2>&1 &
else
  vmstat -n -t 5 400 > "$SALIDA/vmstat.txt" 2>&1 &
fi
VMSTAT=$!
INICIO=$(date +%s)
docker run --rm -u root --network host \
  -e URL="$URL" -e ESCALONES="$ESCALONES" -e DURACION="${DURACION}s" \
  -v $DIR:/scripts:ro -v "$TMP":/out \
  grafana/k6:latest run --quiet --summary-export /out/resumen.json --out csv=/out/muestras.csv.gz /scripts/portal.js \
  2>&1 | tee "$SALIDA/k6.txt"
CODIGO=${PIPESTATUS[0]}
FIN=$(date +%s)
sleep 10
kill $VMSTAT 2>/dev/null
cp "$TMP/resumen.json" "$SALIDA/" 2>/dev/null
echo "$INICIO $FIN $URL" > "$SALIDA/ventana.txt"
echo
python3 $DIR/resumir.py "$TMP/muestras.csv.gz" "$SALIDA" "$ESCALONES" "$DURACION"
python3 $DIR/metricas-zabbix.py "$EQUIPO" $((INICIO - 300)) $((FIN + 300)) "$SALIDA/zabbix.csv"
rm -rf "$TMP"
echo "   k6 terminó con código $CODIGO (99 = se superó un umbral del SLO; es lo esperado al buscar el límite)"
echo "   Evidencia: evidencias/carga/$(basename "$SALIDA")"
[ "$CODIGO" = 0 ] || [ "$CODIGO" = 99 ]
