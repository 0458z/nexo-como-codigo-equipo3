<#
  NUBE - destrucción con el propio código (condición de aprobación 3).
    .\sedes\nube\destruir.ps1          -> destruye el despliegue del portal (simulacro)
    .\sedes\nube\destruir.ps1 -Todo    -> además destruye los respaldos (cierre del proyecto)
  ".\nexo.ps1 destroy" (sin -Sede) usa -Todo; ".\nexo.ps1 destroy -Sede nube" no.
#>
param([switch]$Todo)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$raices = @('infra'); if ($Todo) { $raices += 'respaldos' }
. "$PSScriptRoot\sesion-azure.ps1"
if ($raices | Where-Object { Test-Path "$_\terraform.tfstate" }) { Confirmar-SesionAzure }
$guardada = Leer-RegionGuardada
if ($guardada) { $env:TF_VAR_region = $guardada }
$tamano = Leer-Archivo $script:ArchivoTamano
if ($tamano) { $env:TF_VAR_tamano_vm = $tamano }
foreach ($raiz in $raices) {
  if (Test-Path "$raiz\terraform.tfstate") {
    Write-Host "[NUBE] terraform destroy en sedes\nube\$raiz"
    & terraform "-chdir=$raiz" destroy -input=false -auto-approve
    if ($LASTEXITCODE -ne 0) { throw "terraform destroy falló en $raiz" }
  } else { Write-Host "[NUBE] sedes\nube\$raiz no tiene recursos creados (sin estado)." }
}
Write-Host '[NUBE] Comprobación en Azure (grupos de recursos nexo-*):'
& az group list --query "[?starts_with(name, 'nexo-')].name" -o tsv
