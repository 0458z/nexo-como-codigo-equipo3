#!/usr/bin/env bash
# Une las documentaciones del equipo (NEXO como Código) en DOCUMENTACION-FINAL.md
# y, si pandoc está instalado, en DOCUMENTACION-FINAL.docx. Reglas: UNIR-DOCUMENTACIONES.md
set -uo pipefail
cd "$(dirname "$0")"
SALIDA=DOCUMENTACION-FINAL.md
SECCIONES=13
PROBLEMAS=()
SALTO=$'\n\n<div style="page-break-after: always;"></div>\n\n'
PB_WORD=$'\n\n```{=openxml}\n<w:p><w:r><w:br w:type="page"/></w:r></w:p>\n```\n\n'

mapfile -t ARCHIVOS < <(ls | grep -E '^[0-9]{2}-.+\.md$' | sort)
[ ${#ARCHIVOS[@]} -gt 0 ] || { echo "No hay archivos NN-*.md para unir."; exit 1; }

limpio() { perl -0pe 's/<!--.*?-->//gs; s/^\s+|\s+$//g' "$1"; }

BLOQUES=(); INDICE=""
for f in "${ARCHIVOS[@]}"; do
  t="$(limpio "$f")"
  if [[ "$f" =~ ^(0[1-9]|[1-8][0-9]|9[0-8])- ]]; then
    L="$(grep -oP '^# Parte \K[A-Z]\b' <<<"$t" | head -1)"
    if [ -z "$L" ]; then PROBLEMAS+=("$f: falta el título '# Parte <letra> — …'")
    else [ "$L" = X ] && PROBLEMAS+=("$f: reemplaza la letra X de la plantilla por tu letra (B o C)")
      for i in $(seq 1 $SECCIONES); do grep -qE "^## $L\.$i " <<<"$t" || PROBLEMAS+=("$f: falta la sección '## $L.$i'"); done; fi
    grep -qE '^#{2,4} X\.' <<<"$t" && PROBLEMAS+=("$f: quedan títulos con 'X.' sin reemplazar")
    [ "$(grep -cE '^# ' <<<"$t")" -gt 1 ] && PROBLEMAS+=("$f: tiene más de un título de nivel '#'")
  fi
  while read -r img; do
    [ -z "$img" ] && continue
    [[ "$img" =~ ^https?:// ]] || [ -e "$img" ] || PROBLEMAS+=("$f: no existe la imagen '$img'")
  done < <(grep -oP '!\[[^\]]*\]\(\K[^)\s]+' <<<"$t")
  grep -qiP '^\s*Cookie:\s*\S' <<<"$t" && PROBLEMAS+=("$f: posible secreto (línea Cookie de una captura)")
  grep -qiP '(password|contrase(ñ|n)a)\s*[:=]\s*[^\s`|*(]{3,}' <<<"$t" && PROBLEMAS+=("$f: posible secreto (contraseña escrita)")
  grep -qP 'BEGIN [A-Z ]*PRIVATE KEY' <<<"$t" && PROBLEMAS+=("$f: posible secreto (llave privada)")
  grep -qP '\b[0-9a-f]{32,}\b' <<<"$t" && PROBLEMAS+=("$f: posible secreto (secreto hexadecimal)")
  INDICE+="$(grep -E '^#{1,2} ' <<<"$t" | sed -E 's/^# (.*)/- \1/; s/^## (.*)/    - \1/')"$'\n'
  BLOQUES+=("$t")
done

{
  echo "<!-- Archivo generado por unir.sh el $(date '+%Y-%m-%d %H:%M'). No editar a mano: corregir cada parte y volver a unir. -->"
  echo
  printf '%s\n\n## Índice\n\n%s' "${BLOQUES[0]}" "$INDICE"
  for ((k=1; k<${#BLOQUES[@]}; k++)); do printf '%s%s' "$SALTO" "${BLOQUES[$k]}"; done
  echo
} > "$SALIDA"
echo "Unidas ${#ARCHIVOS[@]} partes -> $SALIDA"

if command -v pandoc >/dev/null; then
  TMP="$(mktemp --suffix=.md)"
  { printf '%s' "${BLOQUES[0]}"; for ((k=1; k<${#BLOQUES[@]}; k++)); do printf '%s%s' "$PB_WORD" "${BLOQUES[$k]}"; done; } > "$TMP"
  if pandoc "$TMP" -o DOCUMENTACION-FINAL.docx --toc --toc-depth=2 --resource-path="$PWD" -M lang=es-MX; then
    echo "Generado DOCUMENTACION-FINAL.docx"; else PROBLEMAS+=("pandoc no pudo generar el .docx"); fi
  rm -f "$TMP"
else
  echo "pandoc no está instalado: solo se generó el .md"
fi

if [ ${#PROBLEMAS[@]} -eq 0 ]; then echo; echo "OK: todo cuadra."; exit 0; fi
echo; echo "Problemas a corregir (${#PROBLEMAS[@]}):"; printf ' - %s\n' "${PROBLEMAS[@]}"; exit 2
