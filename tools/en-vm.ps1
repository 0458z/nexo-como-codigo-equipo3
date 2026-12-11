# Herramienta de diagnóstico: ejecuta tools/en-vm.sh dentro de la VM indicada y guarda la salida.
param([string]$Sede = 'xalapa')
$repo = Split-Path $PSScriptRoot -Parent
Set-Location $repo
$out = Join-Path $repo 'logs\en-vm.txt'
$ErrorActionPreference = 'Continue'
& vagrant.exe ssh $Sede -c 'sudo bash /vagrant/tools/en-vm.sh' 2>&1 | ForEach-Object { "$_" } | Out-File -Encoding utf8 $out
"FIN rc=$LASTEXITCODE" | Out-File -Append -Encoding utf8 $out
