#!/usr/bin/env bash
# NEXO como Código - punto de entrada único (Linux/macOS). Equivalente a nexo.ps1
set -uo pipefail
cd "$(dirname "$0")"
ACCION="${1:-up}"; SEDE="${2:-}"
mkdir -p logs; LOG="logs/$ACCION-$(date +%Y%m%d-%H%M%S).log"
[ -f secrets/secretos.yml ] || { echo "Falta secrets/secretos.yml"; exit 1; }
inicio=$(date +%s)
case "$ACCION" in
  up)           vagrant up $SEDE --provision ;;
  provision)    vagrant provision $SEDE ;;
  idempotencia) vagrant provision $SEDE --provision-with ansible | tee /dev/stderr | grep -q 'changed=0 ' && echo "IDEMPOTENCIA OK" ;;
  validar)      vagrant ssh "${SEDE:-xalapa}" -c "sudo bash /vagrant/tests/validar-${SEDE:-xalapa}.sh" ;;
  destroy)      [ -x sedes/nube/destruir.sh ] && sedes/nube/destruir.sh; vagrant destroy -f $SEDE ;;
  asbuilt)      vagrant ssh "${SEDE:-xalapa}" -c "sudo bash /vagrant/tests/asbuilt-${SEDE:-xalapa}.sh" ;;
  estado)       vagrant status ;;
  *) echo "Uso: $0 {up|destroy|provision|validar|idempotencia|asbuilt|estado} [sede]"; exit 2 ;;
esac 2>&1 | tee "$LOG"
rc=${PIPESTATUS[0]}
echo "[NEXO] $ACCION terminó en $(( $(date +%s) - inicio )) s (rc=$rc)" | tee -a "$LOG"
exit $rc
