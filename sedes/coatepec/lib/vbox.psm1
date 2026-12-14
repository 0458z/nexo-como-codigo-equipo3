# infra/virtualbox/vbox.psm1
# Funciones de aprovisionamiento sobre VirtualBox (VBoxManage) reutilizables por todas las sedes.
#  - New-NexoBaseImage : instala Debian 13 desatendido desde la ISO y deja una imagen base con snapshot "base"
#  - New-NexoClone     : crea la VM de una sede como clon enlazado de la imagen base (+ discos y NICs)
#  - Remove-NexoVM     : apaga y borra una VM con todos sus discos
#  - Invoke-VMSsh / Copy-ToVM / Wait-VMSsh : acceso SSH por el port-forward de la NIC NAT
# Nota: archivo en ASCII a proposito (Windows PowerShell 5.1 lee .psm1 sin BOM como ANSI).

Set-StrictMode -Version 2

$script:VBoxManage = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
if ($env:VBOX_MSI_INSTALL_PATH) { $script:VBoxManage = Join-Path $env:VBOX_MSI_INSTALL_PATH 'VBoxManage.exe' }

function Invoke-VBox {
    # Ejecuta VBoxManage y lanza excepcion si falla
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & $script:VBoxManage @args 2>&1 | ForEach-Object { "$_" } }
    finally { $ErrorActionPreference = $prev }
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage $($args -join ' ') -> codigo $LASTEXITCODE`n$($out -join "`n")" }
    return $out
}

function Get-VMInfo([string]$Name) {
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & $script:VBoxManage showvminfo $Name --machinereadable 2>$null }
    finally { $ErrorActionPreference = $prev }
    if ($LASTEXITCODE -ne 0) { return $null }
    $h = @{}
    foreach ($l in $out) { if ($l -match '^"?([^"=]+)"?="?(.*?)"?$') { $h[$Matches[1]] = $Matches[2] } }
    return $h
}

function Test-VMExists([string]$Name) { return ($null -ne (Get-VMInfo $Name)) }

function Get-VMState([string]$Name) { $i = Get-VMInfo $Name; if ($i) { return $i['VMState'] } else { return 'absent' } }

function Wait-VMState([string]$Name, [string]$State, [int]$TimeoutSec = 300) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    while ((Get-VMState $Name) -ne $State) {
        if ($t.Elapsed.TotalSeconds -gt $TimeoutSec) { throw "La VM $Name no llego al estado $State en $TimeoutSec s" }
        Start-Sleep -Seconds 3
    }
}

function Get-VMDir([string]$Name) { return (Split-Path -Parent (Get-VMInfo $Name)['CfgFile']) }

function Stop-NexoVM([string]$Name) {
    if ((Get-VMState $Name) -eq 'running') {
        Invoke-VBox controlvm $Name acpipowerbutton | Out-Null
        try { Wait-VMState $Name 'poweroff' 90 } catch { Invoke-VBox controlvm $Name poweroff | Out-Null; Wait-VMState $Name 'poweroff' 60 }
    }
}

# ---------------------------------------------------------------- SSH
function Get-SshBaseArgs([int]$Port, [string]$Key) {
    return @('-i', $Key, '-p', "$Port", '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL',
             '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=5', '-o', 'BatchMode=yes', '-o', 'ServerAliveInterval=15')
}

function Invoke-VMSsh {
    # Ejecuta un comando en la VM. Evitar comillas dobles dentro de $Command (PowerShell 5.1 las altera).
    param([int]$Port, [string]$Key, [string]$Command, [switch]$Quiet)
    $a = (Get-SshBaseArgs $Port $Key) + @('nexo@127.0.0.1', $Command)
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        if ($Quiet) { & ssh.exe @a 2>$null | Out-Null } else { & ssh.exe @a }
    } finally { $ErrorActionPreference = $prev }
    return
}

function Invoke-VMSshOutput {
    param([int]$Port, [string]$Key, [string]$Command)
    $a = (Get-SshBaseArgs $Port $Key) + @('nexo@127.0.0.1', $Command)
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & ssh.exe @a 2>$null } finally { $ErrorActionPreference = $prev }
    return $out
}

function Copy-ToVM {
    param([int]$Port, [string]$Key, [string]$Source, [string]$Dest)
    $a = @('-q', '-i', $Key, '-P', "$Port", '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL',
           '-o', 'LogLevel=ERROR', '-o', 'BatchMode=yes', $Source, "nexo@127.0.0.1:$Dest")
    & scp.exe @a
    if ($LASTEXITCODE -ne 0) { throw "scp de $Source fallo" }
}

function Wait-VMSsh([int]$Port, [string]$Key, [int]$TimeoutSec = 600) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        Invoke-VMSsh -Port $Port -Key $Key -Command 'true' -Quiet
        if ($LASTEXITCODE -eq 0) { return }
        if ($t.Elapsed.TotalSeconds -gt $TimeoutSec) { throw "SSH no responde en 127.0.0.1:$Port tras $TimeoutSec s" }
        Start-Sleep -Seconds 10
    }
}

# ---------------------------------------------------------------- Imagen base
function New-NexoBaseImage {
    param(
        [string]$Name, [string]$VmsDir, [string]$IsoPath, [string]$PreseedTemplate,
        [string]$PublicKeyFile, [string]$PrivateKeyFile, [string]$PasswordFile,
        [int]$SshPort = 2299, [int]$MemoryMB = 2048, [int]$DiskMB = 20480,
        [string]$Hostname = 'sv-base.sierraverde.test', [string]$TimeZone = 'America/Mexico_City'
    )
    if (Test-VMExists $Name) {
        $i = Get-VMInfo $Name
        if ($i.ContainsKey('SnapshotName')) { Write-Host "[=] La imagen base $Name ya existe (nada que hacer)"; return }
        Write-Host "[!] La imagen base $Name quedo incompleta (sin snapshot); se recrea"
        Remove-NexoVM $Name $VmsDir
    }
    if (-not (Test-Path $IsoPath)) { throw "No existe la ISO de Debian 13 en $IsoPath. Descargar debian-13.x.x-amd64-netinst.iso de https://www.debian.org/CD/netinst/ y ponerla ahi, o definir NEXO_DEBIAN_ISO." }
    Write-Host "[+] Creando VM base $Name en $VmsDir"
    Invoke-VBox createvm --name $Name --ostype Debian13_64 --basefolder $VmsDir --groups /NEXO --register | Out-Null
    $dir = Get-VMDir $Name    # con --groups, VirtualBox crea la carpeta <VmsDir>\NEXO\<nombre>
    Invoke-VBox modifyvm $Name --memory $MemoryMB --cpus 2 --graphicscontroller vmsvga --vram 16 --audio-enabled off `
        --usb-ohci off --rtc-use-utc on --boot1 dvd --boot2 disk --boot3 none --boot4 none `
        --nic1 nat --nictype1 82540EM --natpf1 "ssh,tcp,127.0.0.1,$SshPort,,22" | Out-Null
    $disk = Join-Path $dir "$Name.vdi"
    Invoke-VBox createmedium disk --filename $disk --size $DiskMB --format VDI | Out-Null
    Invoke-VBox storagectl $Name --name SATA --add sata --controller IntelAhci --portcount 8 --bootable on | Out-Null
    Invoke-VBox storagectl $Name --name IDE --add ide | Out-Null
    Invoke-VBox storageattach $Name --storagectl SATA --port 0 --device 0 --type hdd --medium $disk | Out-Null
    Invoke-VBox storageattach $Name --storagectl IDE --port 0 --device 0 --type dvddrive --medium emptydrive | Out-Null

    $pub = (Get-Content $PublicKeyFile -Raw).Trim()
    $rendered = Join-Path $dir 'preseed-nexo.cfg'
    $text = (Get-Content $PreseedTemplate -Raw).Replace('@@NEXO_SSH_PUBKEY@@', $pub).Replace("`r`n", "`n")
    [IO.File]::WriteAllText($rendered, $text, (New-Object Text.UTF8Encoding($false)))

    Write-Host "[+] Instalacion desatendida de Debian 13 (ISO netinst: descarga paquetes; 15-30 min)"
    Invoke-VBox unattended install $Name "--iso=$IsoPath" --user=nexo "--user-password-file=$PasswordFile" `
        "--full-user-name=NEXO Automatizacion" "--hostname=$Hostname" --locale=en_US --country=MX `
        "--time-zone=$TimeZone" --no-install-additions "--script-template=$rendered" `
        "--auxiliary-base-path=$(Join-Path $dir 'unattended-')" --start-vm=headless | Out-Null

    Wait-VMSsh -Port $SshPort -Key $PrivateKeyFile -TimeoutSec 3600
    Write-Host "[+] Instalacion terminada; limpiando y apagando la imagen base"
    Invoke-VMSsh -Port $SshPort -Key $PrivateKeyFile -Command 'sudo apt-get clean; sudo truncate -s0 /etc/machine-id; sudo rm -f /var/lib/dbus/machine-id; sudo poweroff' -Quiet
    Wait-VMState $Name 'poweroff' 180
    Invoke-VBox storageattach $Name --storagectl IDE --port 0 --device 0 --type dvddrive --medium emptydrive | Out-Null
    $info = Get-VMInfo $Name
    foreach ($k in @($info.Keys)) {
        if ($k -match '^(IDE|SATA)-(\d+)-(\d+)$' -and $info[$k] -match '\.(iso|viso)$') {
            Invoke-VBox storageattach $Name --storagectl $Matches[1] --port $Matches[2] --device $Matches[3] --medium emptydrive | Out-Null
        }
    }
    Invoke-VBox modifyvm $Name --boot1 disk --boot2 none | Out-Null
    Get-ChildItem $dir -Filter 'unattended-*' -ErrorAction SilentlyContinue | Remove-Item -Force -Confirm:$false
    Invoke-VBox snapshot $Name take base --description 'Debian 13 base NEXO (instalacion desatendida)' | Out-Null
    Write-Host "[OK] Imagen base $Name lista (snapshot 'base')"
}

# ---------------------------------------------------------------- VM de sede
function New-NexoClone {
    param(
        [string]$Base, [string]$Name, [string]$VmsDir, [int]$MemoryMB = 2048, [int]$Cpus = 2,
        [int]$SshPort, [string]$IntNet = '', [string]$HostOnlyAdapter = '',
        [string]$BridgeAdapter = '', [string]$Mac2 = '',
        [int]$RaidDisks = 0, [int]$RaidDiskMB = 1024
    )
    if (Test-VMExists $Name) { Write-Host "[=] La VM $Name ya existe"; return $false }
    if (-not (Test-VMExists $Base)) { throw "No existe la imagen base $Base. Ejecuta primero: .\sedes\coatepec\crear.ps1" }
    Write-Host "[+] Clonando $Base -> $Name (clon enlazado)"
    Invoke-VBox clonevm $Base --snapshot base --options link --name $Name --basefolder $VmsDir --groups /NEXO --register | Out-Null
    Invoke-VBox modifyvm $Name --memory $MemoryMB --cpus $Cpus --natpf1 delete ssh | Out-Null
    Invoke-VBox modifyvm $Name --natpf1 "ssh,tcp,127.0.0.1,$SshPort,,22" | Out-Null
    # NIC2 = red de servicios del plan 10.10.0.0/16: modo puente (como las demas sedes) o red interna
    if ($BridgeAdapter) {
        Invoke-VBox modifyvm $Name --nic2 bridged --nictype2 82540EM --bridgeadapter2 $BridgeAdapter --nicpromisc2 allow-all | Out-Null
    } elseif ($IntNet) { Invoke-VBox modifyvm $Name --nic2 intnet --nictype2 82540EM --intnet2 $IntNet | Out-Null }
    if ($Mac2) { Invoke-VBox modifyvm $Name --macaddress2 $Mac2 | Out-Null }
    if ($HostOnlyAdapter) { Invoke-VBox modifyvm $Name --nic3 hostonly --nictype3 82540EM --host-only-adapter3 $HostOnlyAdapter | Out-Null }
    $dir = Get-VMDir $Name
    for ($i = 1; $i -le $RaidDisks; $i++) {
        $f = Join-Path $dir "raid$i.vdi"
        Invoke-VBox createmedium disk --filename $f --size $RaidDiskMB --format VDI | Out-Null
        Invoke-VBox storageattach $Name --storagectl SATA --port $i --device 0 --type hdd --medium $f | Out-Null
    }
    return $true
}

function Start-NexoVM([string]$Name) {
    if ((Get-VMState $Name) -ne 'running') { Invoke-VBox startvm $Name --type headless | Out-Null }
}

function Remove-NexoVM([string]$Name, [string]$VmsDir) {
    if (-not (Test-VMExists $Name)) { Write-Host "[=] $Name no existe"; return }
    Write-Host "[-] Apagando y eliminando $Name (incluye sus discos)"
    $vmDir = Get-VMDir $Name
    if ((Get-VMState $Name) -eq 'running') { Invoke-VBox controlvm $Name poweroff | Out-Null; Wait-VMState $Name 'poweroff' 60 }
    Start-Sleep -Seconds 2
    Invoke-VBox unregistervm $Name --delete | Out-Null
    foreach ($d in @($vmDir, (Join-Path $VmsDir $Name))) {
        if (Test-Path $d) { Remove-Item $d -Recurse -Force -Confirm:$false }
    }
}

Export-ModuleMember -Function *
