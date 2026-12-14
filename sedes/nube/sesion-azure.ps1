<#
  Comprobación de la sesión de Azure antes de usar Terraform (Integrante C).
  La usan crear.ps1 y destruir.ps1:  . "$PSScriptRoot\sesion-azure.ps1"; Confirmar-SesionAzure
  Elegir-RegionAzure: Azure for Students solo deja crear recursos en algunas regiones
  (política "Allowed resource deployment regions") y no todas ofrecen todos los tamaños de VM.
  Se elige la primera combinación región + tamaño disponible y se guarda en
  secrets\nube-region.txt y secrets\nube-tamano.txt; Keycloak (Xalapa) lee la región para
  aceptar la URL del portal. Si Azure rechaza una combinación por falta de capacidad,
  crear.ps1 la anota en secrets\nube-descartadas.txt y prueba la siguiente.
#>
function Confirmar-SesionAzure {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    $json = (& az account show -o json 2>$null | Out-String)
    if ($LASTEXITCODE -ne 0 -or -not $json.Trim()) {
      throw 'No hay sesión de Azure: ejecuta "az login" (Azure for Students) y vuelve a intentar.'
    }
    $cuenta = $json | ConvertFrom-Json
    # Terraform trabaja exactamente en la suscripción que muestra "az account show".
    $env:ARM_SUBSCRIPTION_ID = $cuenta.id
    Write-Host "[NUBE] Suscripción de Azure: $($cuenta.name)"
    # El proveedor azurerm pide un token de Microsoft Graph para identificar al usuario.
    # La Universidad Veracruzana exige verificación en dos pasos (MFA) reciente para ese token.
    & az account get-access-token --resource-type ms-graph -o none 2>$null
    if ($LASTEXITCODE -ne 0) {
      Write-Host ''
      Write-Host '[NUBE] Tu sesión de Azure necesita renovar la verificación en dos pasos (MFA).'
      Write-Host '[NUBE] En Símbolo del sistema ejecuta estos 3 comandos y vuelve a intentar:'
      Write-Host '         az logout'
      Write-Host "         az login --tenant $($cuenta.tenantId) --scope https://graph.microsoft.com/.default"
      Write-Host "         az account set --subscription $($cuenta.id)"
      throw 'La sesión de Azure no tiene MFA vigente para Terraform.'
    }
  } finally { $ErrorActionPreference = $prev }
}

$script:ArchivoRegion      = Join-Path $PSScriptRoot '..\..\secrets\nube-region.txt'
$script:ArchivoTamano      = Join-Path $PSScriptRoot '..\..\secrets\nube-tamano.txt'
$script:ArchivoDescartadas = Join-Path $PSScriptRoot '..\..\secrets\nube-descartadas.txt'

# Tamaños de VM x64 baratos, en orden de preferencia (vCPU / memoria)
$script:TamanosVM = @(
  'Standard_B1ms',      # 1 / 2 GiB
  'Standard_B2als_v2',  # 2 / 4 GiB
  'Standard_B2as_v2',   # 2 / 8 GiB
  'Standard_B2ls_v2',   # 2 / 4 GiB
  'Standard_B2s_v2',    # 2 / 8 GiB
  'Standard_D2als_v5',  # 2 / 4 GiB
  'Standard_D2as_v5',   # 2 / 8 GiB
  'Standard_B2ats_v2'   # 2 / 1 GiB (último recurso)
)
# Regiones preferidas (cercanía a Veracruz); después, cualquier otra permitida
$script:RegionesPreferidas = @('southcentralus','mexicocentral','centralus','eastus2','eastus','westus3',
  'northcentralus','westus2','westus','canadacentral','brazilsouth','chilecentral')

function Leer-Archivo([string]$ruta) {
  if (Test-Path $ruta) { return (Get-Content $ruta -Raw).Trim() }
  return ''
}
function Leer-RegionGuardada { return (Leer-Archivo $script:ArchivoRegion).ToLower() }

function Obtener-RegionesPermitidas {
  $locs = (& az account list-locations -o json 2>$null | Out-String) | ConvertFrom-Json
  $validas = @($locs | Where-Object { $_.metadata.regionType -eq 'Physical' } | ForEach-Object { $_.name.ToLower() })
  $permitidas = @()
  # 1) Asignaciones de Azure Policy con una lista de regiones (p. ej. "Allowed resource deployment regions")
  $json = (& az policy assignment list --disable-scope-strict-match -o json 2>$null | Out-String)
  if ($LASTEXITCODE -eq 0 -and $json.Trim()) {
    foreach ($a in ($json | ConvertFrom-Json)) {
      if (-not $a.parameters) { continue }
      foreach ($p in $a.parameters.PSObject.Properties) {
        $v = @($p.Value.value)
        if ($v.Count -eq 0) { continue }
        $lista = @($v | ForEach-Object { "$_".ToLower().Replace(' ', '') })
        if (@($lista | Where-Object { $validas -notcontains $_ }).Count -gt 0) { continue }
        Write-Host "[NUBE] Política '$($a.displayName)': $($lista -join ', ')"
        if ($permitidas.Count) { $permitidas = @($permitidas | Where-Object { $lista -contains $_ }) } else { $permitidas = $lista }
      }
    }
  }
  # 2) Plan B: preguntar a Azure Policy qué regiones aceptaría para una VM
  if (-not $permitidas.Count) {
    $sub = (& az account show --query id -o tsv 2>$null)
    $tmp = [IO.Path]::GetTempFileName()
    Set-Content -Path $tmp -Encoding ASCII -Value '{"resourceDetails":{"resourceContent":{"type":"Microsoft.Compute/virtualMachines"},"apiVersion":"2024-07-01"},"pendingFields":[{"field":"location"}]}'
    $json = (& az rest --method post --url "https://management.azure.com/subscriptions/$sub/providers/Microsoft.PolicyInsights/checkPolicyRestrictions?api-version=2022-03-01" --body "@$tmp" -o json 2>$null | Out-String)
    $codigo = $LASTEXITCODE
    Remove-Item $tmp -ErrorAction SilentlyContinue
    if ($codigo -eq 0 -and $json.Trim()) {
      $r = $json | ConvertFrom-Json
      $permitidas = @($r.fieldRestrictions | Where-Object { $_.field -eq 'location' } | ForEach-Object { $_.restrictions } |
                      Where-Object { $_.result -eq 'Required' } | ForEach-Object { $_.values } |
                      ForEach-Object { "$_".ToLower() } | Where-Object { $validas -contains $_ })
      if ($permitidas.Count) { Write-Host "[NUBE] Azure Policy acepta: $($permitidas -join ', ')" }
    }
  }
  if (-not $permitidas.Count) { return @($script:RegionesPreferidas) }
  return @(@($script:RegionesPreferidas | Where-Object { $permitidas -contains $_ }) + @($permitidas | Where-Object { $script:RegionesPreferidas -notcontains $_ }))
}

# Anota la combinación actual como "sin capacidad" para que Elegir-RegionAzure elija otra
function Descartar-Combinacion {
  Add-Content -Path $script:ArchivoDescartadas -Value "$($env:TF_VAR_region) $($env:TF_VAR_tamano_vm)" -Encoding ASCII
}

function Elegir-RegionAzure {
  $region = Leer-RegionGuardada
  $tamano = Leer-Archivo $script:ArchivoTamano
  $descartadas = @()
  if (Test-Path $script:ArchivoDescartadas) { $descartadas = @(Get-Content $script:ArchivoDescartadas | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ }) }
  if ($env:NEXO_REGION) { $region = $env:NEXO_REGION.Trim().ToLower() }
  if ($env:NEXO_TAMANO) { $tamano = $env:NEXO_TAMANO.Trim() }

  if ($region -and $tamano -and ($descartadas -notcontains "$region $tamano".ToLower())) {
    Write-Host "[NUBE] Región y tamaño guardados: $region / $tamano"
  } else {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
      Write-Host '[NUBE] Buscando una región permitida con un tamaño de VM disponible...'
      $candidatas = Obtener-RegionesPermitidas
      $region = ''; $tamano = ''
      foreach ($c in $candidatas) {
        # Sin --all, Azure solo lista los tamaños que esta suscripción puede usar en la región
        $nombres = @(& az vm list-skus --location $c --resource-type virtualMachines --query "[].name" -o tsv 2>$null | ForEach-Object { "$_".Trim() })
        foreach ($t in $script:TamanosVM) {
          if ($nombres -contains $t -and $descartadas -notcontains "$c $t".ToLower()) { $region = $c; $tamano = $t; break }
        }
        if ($tamano) { break }
        Write-Host "[NUBE] La región $c no ofrece ninguno de los tamaños de VM previstos; pruebo la siguiente."
      }
    } finally { $ErrorActionPreference = $prev }
    if (-not $tamano) {
      throw 'No encontré una región permitida con un tamaño de VM disponible. Revisa secrets\nube-descartadas.txt o usa set NEXO_REGION=... y set NEXO_TAMANO=...'
    }
    Set-Content -Path $script:ArchivoRegion -Value $region -Encoding ASCII -NoNewline
    Set-Content -Path $script:ArchivoTamano -Value $tamano -Encoding ASCII -NoNewline
  }
  $env:TF_VAR_region = $region
  $env:TF_VAR_tamano_vm = $tamano
  Write-Host "[NUBE] Región: $region  Tamaño de VM: $tamano  (portal: https://sierraverde-portal-eq3.$region.cloudapp.azure.com)"
}
