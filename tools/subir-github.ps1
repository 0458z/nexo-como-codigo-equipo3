# Sube el repositorio a GitHub (https://github.com/0458z/nexo-como-codigo) usando las credenciales de git de este equipo.
param([string]$Remoto = 'https://github.com/0458z/nexo-como-codigo.git')
$repo = Split-Path $PSScriptRoot -Parent
Set-Location $repo
$log = Join-Path $repo 'logs\subir-github.txt'
New-Item -ItemType Directory -Force (Join-Path $repo 'logs') | Out-Null
$ErrorActionPreference = 'Continue'
function Paso([string]$t) { "`n>>> $t" | Out-File -Append -Encoding utf8 $log }
"Inicio $(Get-Date)" | Out-File -Encoding utf8 $log
& {
  Paso 'Limpiar bloqueos viejos de git'
  Get-ChildItem .git -Filter 'stale-*' -File -ErrorAction SilentlyContinue | Remove-Item -Force
  Get-ChildItem .git -Recurse -Filter '*.lock' -File -ErrorAction SilentlyContinue | Remove-Item -Force

  Paso 'Autor de los commits'
  git config user.name '0458z'
  git config user.email 'mariogabrielocana@gmail.com'
  $env:GIT_SEQUENCE_EDITOR = ':'
  git rebase --root --exec 'git commit --amend --no-edit --reset-author --quiet' 2>&1
  git add -A
  git commit -q -m 'Equipo 3: integrantes, CONTRIBUTING, guías de B y C y herramientas de publicación' 2>&1
  git log --format='%h %an <%ae> %s'

  Paso 'Verificar que no se suban secretos'
  $mal = git ls-files | Where-Object { $_ -match '^secrets/(?!secretos\.example\.yml|README\.md)' -or $_ -match '^(\.vagrant|logs)/' }
  if ($mal) { "ARCHIVOS PROHIBIDOS EN GIT: $mal"; throw 'Abortado: hay archivos sensibles en el repositorio' }
  'OK: secrets/secretos.yml, .vagrant/ y logs/ no están en git'

  Paso "Publicar en $Remoto"
  git branch -M main
  if (git remote) { git remote set-url origin $Remoto } else { git remote add origin $Remoto }
  git push -u origin main 2>&1
  "push_rc=$LASTEXITCODE"
  git status -sb | Select-Object -First 1
} *>&1 | ForEach-Object { "$_" } | Out-File -Append -Encoding utf8 $log
"FIN $(Get-Date)" | Out-File -Append -Encoding utf8 $log
