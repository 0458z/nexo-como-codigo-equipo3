# Diagnóstico de GitHub en el anfitrión (no muestra tokens ni contraseñas)
$out = Join-Path (Split-Path $PSScriptRoot -Parent) 'logs\github-diag.txt'
$ErrorActionPreference = 'Continue'
& {
  "== gh =="; $gh = Get-Command gh -ErrorAction SilentlyContinue
  if ($gh) { & gh --version | Select-Object -First 1; & gh auth status 2>&1 | Where-Object { $_ -notmatch 'Token:' } } else { 'gh no instalado' }
  "== git global =="; "user.name=$(git config --global user.name)"; "user.email=$(git config --global user.email)"; "credential.helper=$(git config --global credential.helper)"
  "== otros repos con remoto GitHub =="
  foreach ($d in Get-ChildItem $env:USERPROFILE -Directory -ErrorAction SilentlyContinue) { $r = git -C $d.FullName remote get-url origin 2>$null; if ($r -match 'github') { "$($d.Name): $r" } }
} *>&1 | Out-File -Encoding utf8 $out
