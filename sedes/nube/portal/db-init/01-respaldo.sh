#!/bin/sh
# Crea el usuario de SOLO LECTURA que usa la Parte B (Coatepec) para respaldar
# la base con pg_dump. PostgreSQL ejecuta este archivo solo la primera vez que
# crea la base (cuando el volumen de datos está vacío).
set -eu
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
     -v clave="$RESPALDO_RO_PASSWORD" <<'EOSQL'
CREATE ROLE respaldo_ro LOGIN PASSWORD :'clave';
GRANT pg_read_all_data TO respaldo_ro;
EOSQL
