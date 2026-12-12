<#
  Une las documentaciones del equipo (NEXO como Código) en DOCUMENTACION-FINAL.md
  y, si pandoc está instalado, en DOCUMENTACION-FINAL.docx.
  Uso (desde docs/documentacion):  powershell -ExecutionPolicy Bypass -File unir.ps1
  Reglas: UNIR-DOCUMENTACIONES.md
#>
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$salida   = 'DOCUMENTACION-FINAL.md'
$secciones = 13
$problemas = New-Object System.Collections.Generic.List[string]
$salto = "`n`n<div style=`"page-break-after: always;`"></div>`n`n"

$archivos = Get-ChildItem -File -Filter '*.md' |
  Where-Object { $_.Name -match '^\d\d-.+\.md$' } | Sort-Object Name
if (-not $archivos) { Write-Host 'No hay archivos NN-*.md para unir.'; exit 1 }

$bloques = @()
$indice  = @()
foreach ($f in $archivos) {
  $texto = Get-Content -Raw -Encoding UTF8 $f.FullName
  $texto = [regex]::Replace($texto, '(?s)<!--.*?-->', '').Trim()

  # --- Revisión de la estructura de cada parte (01..98)
  if ($f.Name -match '^(0[1-9]|[1-8]\d|9[0-8])-') {
    $m = [regex]::Match($texto, '(?m)^# Parte ([A-Z])\b')
    if (-not $m.Success) { $problemas.Add("$($f.Name): falta el título '# Parte <letra> — …'") }
    else {
      $L = $m.Groups[1].Value
      if ($L -eq 'X') { $problemas.Add("$($f.Name): reemplaza la letra X de la plantilla por tu letra (B o C)") }
      for ($i = 1; $i -le $secciones; $i++) {
        if ($texto -notmatch "(?m)^## $L\.$i ") { $problemas.Add("$($f.Name): falta la sección '## $L.$i'") }
      }
    }
    if ($texto -match '(?m)^#{2,4} X\.') { $problemas.Add("$($f.Name): quedan títulos con 'X.' sin reemplazar") }
    if (([regex]::Matches($texto, '(?m)^# ')).Count -gt 1) { $problemas.Add("$($f.Name): tiene más de un título de nivel '#'") }
  }

  # --- Imágenes que no existen
  foreach ($img in [regex]::Matches($texto, '!\[[^\]]*\]\(([^)\s]+)\)')) {
    $ruta = $img.Groups[1].Value
    if ($ruta -notmatch '^https?://' -and -not (Test-Path (Join-Path $PSScriptRoot $ruta))) {
      $problemas.Add("$($f.Name): no existe la imagen '$ruta'")
    }
  }

  # --- Posibles secretos
  $patrones = @{
    'línea Cookie de una captura'   = '(?im)^\s*Cookie:\s*\S'
    'contraseña escrita'            = '(?i)(password|contrase(ñ|n)a)\s*[:=]\s*[^\s`|*(]{3,}'
    'llave privada'                 = 'BEGIN [A-Z ]*PRIVATE KEY'
    'secreto hexadecimal (32+)'     = '\b[0-9a-f]{32,}\b'
  }
  foreach ($p in $patrones.GetEnumerator()) {
    if ($texto -match $p.Value) { $problemas.Add("$($f.Name): posible secreto ($($p.Key))") }
  }

  foreach ($h in [regex]::Matches($texto, '(?m)^(#{1,2}) (.+)$')) {
    $sangria = if ($h.Groups[1].Value.Length -eq 1) { '' } else { '    ' }
    $indice += "$sangria- $($h.Groups[2].Value.Trim())"
  }
  $bloques += $texto
}

$encabezado = "<!-- Archivo generado por unir.ps1 el $(Get-Date -Format 'yyyy-MM-dd HH:mm'). No editar a mano: corregir cada parte y volver a unir. -->`n`n"
$tocMd = "## Índice`n`n" + ($indice -join "`n")
$final = $encabezado + $bloques[0] + "`n`n" + $tocMd + $salto + (($bloques | Select-Object -Skip 1) -join $salto) + "`n"
Set-Content -Path $salida -Value $final -Encoding UTF8
Write-Host "Unidas $($archivos.Count) partes -> $salida"

# --- Word con pandoc (opcional)
if (Get-Command pandoc -ErrorAction SilentlyContinue) {
  $tmp = Join-Path $env:TEMP 'nexo-docx.md'
  $pb  = "`n`n``````{=openxml}`n<w:p><w:r><w:br w:type=`"page`"/></w:r></w:p>`n```````n`n"
  $paraWord = $encabezado + (($bloques) -join $pb)
  Set-Content -Path $tmp -Value $paraWord -Encoding UTF8
  & pandoc $tmp -o 'DOCUMENTACION-FINAL.docx' --toc --toc-depth=2 --resource-path=$PSScriptRoot -M 'lang=es-MX'
  if ($LASTEXITCODE -eq 0) { Write-Host 'Generado DOCUMENTACION-FINAL.docx' } else { $problemas.Add('pandoc no pudo generar el .docx') }
} else {
  Write-Host 'pandoc no está instalado: solo se generó el .md (puedes abrirlo en Word o VS Code y exportar).'
}

if ($problemas.Count -eq 0) { Write-Host "`nOK: todo cuadra." -ForegroundColor Green; exit 0 }
Write-Host "`nProblemas a corregir ($($problemas.Count)):" -ForegroundColor Yellow
$problemas | ForEach-Object { Write-Host " - $_" }
exit 2
