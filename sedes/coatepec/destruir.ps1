<#
.SYNOPSIS
  Destruye la sede Coatepec (Integrante B): VM cot-mail01 con sus discos del RAID y el cliente de pruebas.
  Con -Base tambien elimina la imagen base Debian 13. Lo llama nexo.ps1 del equipo (.\nexo.ps1 destroy).
#>
param([switch]$Base)
$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'sede.ps1') destroy
if ($Base) {
    . (Join-Path $PSScriptRoot 'lib\common.ps1')
    Remove-NexoVM $script:BaseName $script:VmsDir
}
Write-Host '[OK] Sede Coatepec destruida' -ForegroundColor Green
