#!/usr/bin/env bash
# Prepara un nodo Debian para ser configurado con Ansible (ansible_local).
# Idempotente: solo instala si falta algo.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
PAQ="ansible python3-passlib python3-ldap python3-docker python3-requests python3-yaml"
faltan=0
for p in $PAQ; do dpkg -s "$p" >/dev/null 2>&1 || faltan=1; done
if [ "$faltan" = 1 ]; then
  apt-get update -q
  apt-get install -y -q $PAQ
fi
. /etc/os-release
echo "[NEXO] $PRETTY_NAME | $(ansible --version | head -1)"
