# Busca secretos en TODO el historial de git con gitleaks (requiere Docker Desktop).
$repo = Split-Path $PSScriptRoot -Parent
$out  = Join-Path $repo 'logs\gitleaks.txt'
New-Item -ItemType Directory -Force (Join-Path $repo 'logs') | Out-Null
docker run --rm -v "${repo}:/repo" zricethezav/gitleaks:latest git /repo --no-banner -v 2>&1 | Out-File -Encoding utf8 $out
"codigo_salida=$LASTEXITCODE" | Out-File -Append -Encoding utf8 $out
