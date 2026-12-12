<#
.SYNOPSIS
  Crea la sede Coatepec (Integrante B) desde cero: imagen base Debian 13 (si falta), VM cot-mail01 con
  3 discos para el RAID 5 y NIC2 en modo puente, y la configura con Ansible. Idempotente: si ya existe, solo reaplica.

  Lo llama nexo.ps1 del equipo (.\nexo.ps1 up -Sede coatepec). Tambien se puede ejecutar solo:
    .\sedes\coatepec\crear.ps1

  Lee de config/nexo.yml: red.adaptador_puente, red.prefijo y sedes.coatepec (hostname, ip, mac_puente, memoria, cpus).
  Variables opcionales: NEXO_ADAPTADOR_PUENTE (adaptador de esta PC sin editar config/nexo.yml),
  NEXO_DEBIAN_ISO (ISO de Debian 13), NEXO_WORKDIR (carpeta de las VMs), NEXO_HOSTONLY_ADAPTER ('' = sin NIC3).
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\common.ps1')
$t = [Diagnostics.Stopwatch]::StartNew()
Initialize-NexoSecrets
New-Item -ItemType Directory -Force $script:VmsDir | Out-Null
New-NexoBaseImage -Name $script:BaseName -VmsDir $script:VmsDir -IsoPath $script:IsoPath `
    -PreseedTemplate (Join-Path $PSScriptRoot 'lib\preseed-debian13.cfg') `
    -PublicKeyFile "$($script:SshKey).pub" -PrivateKeyFile $script:SshKey `
    -PasswordFile (Join-Path $script:SecretsDir 'base-user.pw')
& (Join-Path $PSScriptRoot 'sede.ps1') up
if ($LASTEXITCODE) { exit $LASTEXITCODE }
Write-Host ("[OK] Sede Coatepec construida en {0:N1} min" -f $t.Elapsed.TotalMinutes) -ForegroundColor Green
