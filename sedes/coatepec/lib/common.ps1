# sedes/coatepec/lib/common.ps1 - rutas, configuracion, secretos y utilidades de la sede Coatepec
# (dot-source desde crear.ps1, destruir.ps1 y sede.ps1). ASCII a proposito (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
$script:SedeRoot = Split-Path -Parent $PSScriptRoot
$script:RepoRoot = Split-Path -Parent (Split-Path -Parent $script:SedeRoot)
# VMs (discos virtuales) FUERA del repositorio: por defecto en la carpeta padre del clon (NEXO_WORKDIR para cambiarla)
$script:NexoWork   = if ($env:NEXO_WORKDIR) { $env:NEXO_WORKDIR } else { Split-Path -Parent $script:RepoRoot }
$script:VmsDir     = Join-Path $script:NexoWork 'vms'
# Secretos en secrets\coatepec\ (secrets/* esta en .gitignore del equipo)
$script:SecretsDir = if ($env:NEXO_SECRETS_DIR) { $env:NEXO_SECRETS_DIR } else { Join-Path $script:RepoRoot 'secrets\coatepec' }
$script:SshKey     = Join-Path $script:SecretsDir 'ssh\nexo_ed25519'
$script:BaseName   = 'sv-base-debian13'
$script:IsoPath    = if ($env:NEXO_DEBIAN_ISO) { $env:NEXO_DEBIAN_ISO } else { Join-Path $script:NexoWork 'iso\debian-13-amd64-netinst.iso' }

function Get-NexoConfig {
    # Lee de config/nexo.yml (YAML simple del equipo) el adaptador puente y los datos de la sede Coatepec.
    $cfgFile = Join-Path $script:RepoRoot 'config\nexo.yml'
    $c = @{ adaptador_puente = ''; prefijo = '16' }
    $inSede = $false
    foreach ($l in Get-Content $cfgFile -Encoding UTF8) {
        if ($l -match '^\s{2}adaptador_puente:\s*(?:"([^"]*)"|([^#]*?))\s*(#.*)?$') { $c.adaptador_puente = "$($Matches[1])$($Matches[2])".Trim() }
        elseif ($l -match '^\s{2}prefijo:\s*(\d+)') { $c.prefijo = $Matches[1] }
        elseif ($l -match '^\s{2}coatepec:\s*$') { $inSede = $true }
        elseif ($inSede -and $l -match '^\s{2}\S') { $inSede = $false }
        elseif ($inSede -and $l -match '^\s{4}(\w+):\s*(?:"([^"]*)"|([^#]*?))\s*(#.*)?$') { $c[$Matches[1]] = "$($Matches[2])$($Matches[3])".Trim() }
    }
    # Cada PC tiene su propio adaptador fisico: NEXO_ADAPTADOR_PUENTE evita editar config/nexo.yml (CONTRIBUTING, sec. 1)
    if ($env:NEXO_ADAPTADOR_PUENTE) { $c.adaptador_puente = $env:NEXO_ADAPTADOR_PUENTE }
    foreach ($k in 'hostname', 'ip', 'mac_puente', 'memoria', 'cpus') {
        if (-not $c[$k]) { throw "config/nexo.yml: falta sedes.coatepec.$k" }
    }
    if (-not $c.adaptador_puente) { throw 'config/nexo.yml: falta red.adaptador_puente' }
    return $c
}

Import-Module (Join-Path $PSScriptRoot 'vbox.psm1') -Force -DisableNameChecking

function New-RandomSecret([int]$Length = 24) {
    $chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
    $bytes = New-Object byte[] $Length
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    return -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
}

function Write-Utf8NoBom([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding($false)))
}

function Protect-SecretFile([string]$Path) {
    # Solo el usuario actual puede leer el archivo (OpenSSH en Windows lo exige para la llave privada)
    & icacls.exe $Path /inheritance:r /grant:r "$($env:USERNAME):(F)" | Out-Null
}

function Read-EnvFile([string]$Path) {
    $h = [ordered]@{}
    if (-not (Test-Path $Path)) { return $h }
    foreach ($l in Get-Content $Path) {
        if ($l -match '^\s*#' -or $l -notmatch '=') { continue }
        $k, $v = $l -split '=', 2
        $h[$k.Trim()] = $v.Trim()
    }
    return $h
}

function Initialize-NexoSecrets {
    # Crea (solo si faltan) la llave SSH de automatizacion y la contrasena del usuario de la imagen base.
    New-Item -ItemType Directory -Force (Join-Path $script:SecretsDir 'ssh') | Out-Null
    if (-not (Test-Path $script:SshKey)) {
        Write-Host "[+] Generando llave SSH de automatizacion en $script:SshKey"
        $empty = if ($PSVersionTable.PSVersion.Major -ge 7) { '' } else { '""' }
        & ssh-keygen.exe -q -t ed25519 -N $empty -C 'nexo-automatizacion' -f $script:SshKey
        if ($LASTEXITCODE -ne 0) { throw 'ssh-keygen fallo' }
        Protect-SecretFile $script:SshKey
    }
    $pw = Join-Path $script:SecretsDir 'base-user.pw'
    if (-not (Test-Path $pw)) { Write-Utf8NoBom $pw (New-RandomSecret 24); Protect-SecretFile $pw }
}

function Write-Step([string]$Msg) { Write-Host ''; Write-Host "==== $Msg ====" -ForegroundColor Cyan }
