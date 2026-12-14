<#
  NUBE - creación (Integrante C). Lo ejecuta ".\nexo.ps1 up" (todo) o ".\nexo.ps1 up -Sede nube".
  1) respaldos: cuenta de almacenamiento + contenedor + token SAS de la Parte B
  2) infra:     VM del portal con HTTPS, túnel WireGuard y agente de Zabbix
  Requisitos: Terraform y una sesión de Azure ("az login" con Azure for Students).
#>
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) { throw 'Falta Terraform en el PATH.' }
. "$PSScriptRoot\sesion-azure.ps1"
Confirmar-SesionAzure
Elegir-RegionAzure

# Ejecuta "terraform init" y "apply" en una carpeta; muestra la salida y la devuelve
function Aplicar([string]$raiz) {
  Write-Host "[NUBE] terraform init/apply en sedes\nube\$raiz"
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    & terraform "-chdir=$raiz" init -input=false -no-color 2>&1 | ForEach-Object { Write-Host "$_" }
    if ($LASTEXITCODE -ne 0) { return @{ codigo = $LASTEXITCODE; texto = 'init' } }
    $salida = @(& terraform "-chdir=$raiz" apply -input=false -auto-approve -no-color 2>&1 | ForEach-Object { $t = "$_"; Write-Host $t; $t })
    return @{ codigo = $LASTEXITCODE; texto = ($salida -join "`n") }
  } finally { $ErrorActionPreference = $prev }
}

$r = Aplicar 'respaldos'
if ($r.codigo -ne 0) { throw 'terraform apply falló en respaldos' }
for ($intento = 1; $true; $intento++) {
  $r = Aplicar 'infra'
  if ($r.codigo -eq 0) { break }
  # Azure for Students: a veces no hay capacidad para un tamaño en una región -> probar otra combinación
  if ($intento -lt 4 -and $r.texto -match 'SkuNotAvailable|AllocationFailed|OverconstrainedAllocationRequest') {
    Write-Host "[NUBE] Azure no tiene capacidad para $env:TF_VAR_tamano_vm en $env:TF_VAR_region; pruebo otra combinación (intento $($intento + 1))."
    Descartar-Combinacion
    Elegir-RegionAzure
    continue
  }
  # Recurso que quedó a medias en un intento anterior (solo dentro del grupo del portal): se borra y se reintenta
  if ($intento -lt 4 -and $r.texto -match 'A resource with the ID "([^"]+/resourceGroups/nexo-nube-[a-z0-9]+-rg/[^"]+)" already exists') {
    $id = $Matches[1]
    Write-Host "[NUBE] Quedó un recurso de un intento anterior fuera del estado de Terraform; lo borro y reintento: $id"
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & az resource delete --ids $id 2>&1 | ForEach-Object { Write-Host "$_" }
    $ErrorActionPreference = $prev
    continue
  }
  # Errores temporales de Azure (p. ej. al recrear un grupo con el mismo nombre en otra región)
  if ($intento -lt 4 -and $r.texto -match 'ResourceNotFound|RetryableError|AnotherOperationInProgress|InternalServerError|TooManyRequests') {
    Write-Host "[NUBE] Azure respondió un error temporal; espero 60 s y reintento (intento $($intento + 1))."
    Start-Sleep -Seconds 60
    continue
  }
  throw 'terraform apply falló en infra'
}
& terraform -chdir=infra output
Write-Host '[NUBE] Listo. El portal tarda 3-5 minutos más en instalarse dentro de la VM (cloud-init).'
