<#
.SYNOPSIS
  Acciones de la sede Coatepec (Integrante B). crear.ps1 y destruir.ps1 lo llaman; nexo.ps1 del equipo llama a esos dos.

  up            Crea la VM cot-mail01 (clon enlazado de la imagen base, NIC2 en modo puente) y la configura con Ansible
  provision     Re-ejecuta la configuracion (corrige deriva)
  twice         Re-ejecuta la configuracion y FALLA si changed > 0 (alias: idempotencia)
  verify        Pruebas de aceptacion tests/validar-coatepec.sh dentro de la VM (alias: validar)
  cliente-up    Crea y configura el cliente Linux de pruebas (10.10.20.20)
  cliente-test  Pruebas desde el cliente Linux: montaje NFS por area, envio SMTP y lectura IMAP
  windows-test  Prueba desde este Windows: montaje SMB por area
  raid-falla    Simulacro: falla y reemplazo de un disco del RAID (mide tiempo de reconstruccion)
  simulacro     Simulacro del auditor: destruye la VM, reconstruye, verifica y mide el RTO
  status        Estado de las VMs de la sede
  ssh           Abre una sesion SSH a cot-mail01
  destroy       Destruye las VMs de la sede (incluye discos del RAID)
#>
param([Parameter(Position = 0)][string]$Accion = 'help')
. (Join-Path $PSScriptRoot 'lib\common.ps1')

# ---------------------------------------------------------------- configuracion de la sede
$SedeDir     = $PSScriptRoot
$Evid        = Join-Path $script:RepoRoot 'evidencias\coatepec'
$SecretsEnv  = Join-Path $script:SecretsDir 'coatepec.env'
$DkimKey     = Join-Path $script:SecretsDir 'dkim\lab.private'
$TeamSecrets = Join-Path $script:RepoRoot 'secrets\secretos.yml'
$Cfg         = Get-NexoConfig
$Vm          = @{ Name = "NEXO-$($Cfg.hostname.ToUpper())"; Port = 2210; Memory = [int]$Cfg.memoria; Cpus = [int]$Cfg.cpus }
$Cli         = @{ Name = 'NEXO-COT-CLIENTE01'; Port = 2211; Memory = 768; Cpus = 1 }
$Bridge      = $Cfg.adaptador_puente
# NIC3 solo-anfitrion (opcional): solo para probar el NAS por SMB desde el Windows del anfitrion
$HostOnly    = if ($null -ne $env:NEXO_HOSTONLY_ADAPTER) { $env:NEXO_HOSTONLY_ADAPTER } else { 'VirtualBox Host-Only Ethernet Adapter #2' }
if ($HostOnly -and -not ((Invoke-VBox list hostonlyifs) -match "^Name:\s+$([regex]::Escape($HostOnly))$")) { $HostOnly = '' }
$HostOnlyIp  = if ($HostOnly) { '192.168.1.110' } else { '' }
New-Item -ItemType Directory -Force $Evid | Out-Null

function Get-Stamp { Get-Date -Format 'yyyyMMdd-HHmmss' }

function Invoke-SshLogged([int]$Port, [string]$Command, [string]$LogFile) {
    # Ejecuta en la VM, muestra la salida y la guarda en UTF-8 (Tee-Object de PS 5.1 escribe UTF-16)
    $enc = New-Object Text.UTF8Encoding($false)
    $a = (Get-SshBaseArgs $Port $script:SshKey) + @('nexo@127.0.0.1', $Command)
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        & ssh.exe @a | ForEach-Object { [IO.File]::AppendAllText($LogFile, "$_`n", $enc); $_ } | Out-Host
        return $LASTEXITCODE
    } finally { $ErrorActionPreference = $prev }
}

function Save-Lines([string]$Path, $Lines) { Write-Utf8NoBom $Path (($Lines -join "`n") + "`n") }

function Initialize-SedeSecrets {
    Initialize-NexoSecrets
    if (-not (Test-Path $SecretsEnv)) {
        Write-Host "[+] Generando secretos de la sede en $SecretsEnv (fuera del repositorio)"
        $example = Get-Content (Join-Path $SedeDir 'secretos.example.env')
        $out = foreach ($l in $example) {
            if ($l -match '^(MAIL_USER_PASSWORD|SMB_USER_PASSWORD|DB_LAB_PASSWORD)=') { "$($Matches[1])=$(New-RandomSecret 20)" } else { $l }
        }
        Write-Utf8NoBom $SecretsEnv (($out -join "`n") + "`n")
        Protect-SecretFile $SecretsEnv
    }
}

function Get-Secrets {
    # coatepec.env manda, salvo la contrasena Samba: si secrets/secretos.yml (compartido por el equipo) trae
    # coatepec_smb_password, esa es la que usan ana, pedro y lucia, para que cor-win01 (C) monte el NAS con el mismo valor
    $s = Read-EnvFile $SecretsEnv
    if (Test-Path $TeamSecrets) {
        foreach ($l in Get-Content $TeamSecrets -Encoding UTF8) {
            if ($l -match '^coatepec_smb_password:\s*"?(.*?)"?\s*(#.*)?$' -and $Matches[1] -and $Matches[1] -notlike 'CAMBIAR*') { $s['SMB_USER_PASSWORD'] = $Matches[1] }
        }
    }
    return $s
}

function Get-TeamUser {
    # Usuario administrativo comun del equipo (usuario_vm/password_vm de secrets/secretos.yml), si existe
    $u = @{}
    if (Test-Path $TeamSecrets) {
        foreach ($l in Get-Content $TeamSecrets -Encoding UTF8) {
            if ($l -match '^(usuario_vm|password_vm):\s*"?(.*?)"?\s*$' -and $Matches[2] -and $Matches[2] -notlike 'CAMBIAR*') { $u[$Matches[1]] = $Matches[2] }
        }
    }
    return $u
}

function Send-Playbook([hashtable]$Target, [string]$Playbook, [string]$LogFile, [switch]$WithSecrets) {
    $key = $script:SshKey
    $tgz = Join-Path $env:TEMP "nexo-$($Target.Name).tgz"
    & (Join-Path $env:SystemRoot 'System32\tar.exe') -czf $tgz -C $SedeDir ansible scripts -C $script:RepoRoot tests/validar-coatepec.sh
    if ($LASTEXITCODE -ne 0) { throw 'tar fallo' }
    Copy-ToVM -Port $Target.Port -Key $key -Source $tgz -Dest '/tmp/nexo.tgz'
    Remove-Item $tgz -Force
    $prep = 'sudo rm -rf /opt/nexo && sudo mkdir -p /opt/nexo && sudo tar --warning=no-timestamp -xzf /tmp/nexo.tgz -C /opt/nexo && rm -f /tmp/nexo.tgz && sudo chown -R root:root /opt/nexo && sudo chmod -R go-w,a+rX /opt/nexo && sudo install -d -m 700 /root/.nexo'
    $extra = ''
    if ($WithSecrets) {
        # Datos de config/nexo.yml (fuente unica del equipo) como variables extra: mandan sobre group_vars
        $vars = @{ nexo_secrets = (Get-Secrets); nexo_dkim_private_key = ''; vm_hostname = $Cfg.hostname; lab_ip = $Cfg.ip
                   lab_prefix = [int]$Cfg.prefijo; hostonly_ip = $HostOnlyIp; nexo_usuario_equipo = (Get-TeamUser) }
        if (Test-Path $DkimKey) { $vars.nexo_dkim_private_key = (Get-Content $DkimKey -Raw).Replace("`r`n", "`n") }
        $tmpVars = Join-Path $env:TEMP "nexo-vars-$([guid]::NewGuid()).json"
        try {
            Write-Utf8NoBom $tmpVars ($vars | ConvertTo-Json -Depth 4)
            Copy-ToVM -Port $Target.Port -Key $key -Source $tmpVars -Dest '/tmp/nexo-vars.json'
        } finally { Remove-Item $tmpVars -Force -ErrorAction SilentlyContinue }
        $prep += ' && sudo install -m 600 /tmp/nexo-vars.json /root/.nexo/vars.json && rm -f /tmp/nexo-vars.json'
        $extra = ' -e @/root/.nexo/vars.json'
    }
    Invoke-VMSsh -Port $Target.Port -Key $key -Command $prep
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo copiar el codigo a la VM' }
    $cmd = "cd /opt/nexo/ansible && sudo ansible-playbook -i localhost, -c local $Playbook$extra 2>&1"
    $rc = Invoke-SshLogged $Target.Port $cmd $LogFile
    $recap = Select-String -Path $LogFile -Pattern 'ok=(\d+)\s+changed=(\d+)\s+unreachable=(\d+)\s+failed=(\d+)' | Select-Object -Last 1
    if (-not $recap) { throw "ansible-playbook no termino (codigo $rc). Ver $LogFile" }
    $r = [pscustomobject]@{ ok = [int]$recap.Matches[0].Groups[1].Value; changed = [int]$recap.Matches[0].Groups[2].Value;
                            failed = [int]$recap.Matches[0].Groups[4].Value; rc = $rc; log = $LogFile }
    if ($r.failed -gt 0 -or $rc -ne 0) { throw "La configuracion fallo (failed=$($r.failed), codigo=$rc). Ver $LogFile" }
    return $r
}

function Save-DkimKey {
    if (Test-Path $DkimKey) { return }
    New-Item -ItemType Directory -Force (Split-Path $DkimKey) | Out-Null
    $k = Invoke-VMSshOutput -Port $Vm.Port -Key $script:SshKey -Command 'sudo cat /etc/dkim/lab.private'
    if (-not ($k -match 'PRIVATE KEY')) { throw 'No se pudo leer la llave DKIM de la VM' }
    Write-Utf8NoBom $DkimKey (($k -join "`n") + "`n")
    Protect-SecretFile $DkimKey
    Write-Host "[+] Llave DKIM guardada en $DkimKey (se reutiliza en cada reconstruccion)"
}

function Invoke-Up {
    Initialize-SedeSecrets
    $t = [Diagnostics.Stopwatch]::StartNew()
    $null = New-NexoClone -Base $script:BaseName -Name $Vm.Name -VmsDir $script:VmsDir -MemoryMB $Vm.Memory -Cpus $Vm.Cpus `
        -SshPort $Vm.Port -BridgeAdapter $Bridge -Mac2 $Cfg.mac_puente -HostOnlyAdapter $HostOnly -RaidDisks 3 -RaidDiskMB 1024
    Start-NexoVM $Vm.Name
    Write-Step "Esperando SSH de $($Vm.Name)"
    Wait-VMSsh -Port $Vm.Port -Key $script:SshKey -TimeoutSec 300
    Write-Step 'Configurando con Ansible'
    $r = Send-Playbook -Target $Vm -Playbook site.yml -LogFile (Join-Path $Evid "up-$(Get-Stamp).log") -WithSecrets
    Save-DkimKey
    Write-Host ("[OK] {0} lista en {1:N1} min (ok={2} changed={3})" -f $Vm.Name, $t.Elapsed.TotalMinutes, $r.ok, $r.changed) -ForegroundColor Green
}

function Invoke-Twice {
    Write-Step 'Prueba de idempotencia: segunda ejecucion de la configuracion'
    $log = Join-Path $Evid "idempotencia-$(Get-Stamp).log"
    $r = Send-Playbook -Target $Vm -Playbook site.yml -LogFile $log -WithSecrets
    if ($r.changed -ne 0) {
        Write-Host "[FALLA] La configuracion NO es idempotente: changed=$($r.changed). Ver $log" -ForegroundColor Red; exit 1
    }
    Write-Host "[OK] Idempotente: changed=0 (ok=$($r.ok)). Evidencia: $log" -ForegroundColor Green
}

function Invoke-Verify {
    $log = Join-Path $Evid "verify-$(Get-Stamp).log"
    $rc = Invoke-SshLogged $Vm.Port 'sudo bash /opt/nexo/tests/validar-coatepec.sh 2>&1' $log
    Write-Host "Evidencia: $log"
    if ($rc -ne 0) { exit $rc }
}

function Invoke-ClienteUp {
    $null = New-NexoClone -Base $script:BaseName -Name $Cli.Name -VmsDir $script:VmsDir -MemoryMB $Cli.Memory -Cpus $Cli.Cpus `
        -SshPort $Cli.Port -BridgeAdapter $Bridge
    Start-NexoVM $Cli.Name
    Wait-VMSsh -Port $Cli.Port -Key $script:SshKey -TimeoutSec 300
    $r = Send-Playbook -Target $Cli -Playbook cliente.yml -LogFile (Join-Path $Evid "cliente-up-$(Get-Stamp).log")
    Write-Host "[OK] Cliente Linux listo (changed=$($r.changed))" -ForegroundColor Green
}

function Invoke-ClienteTest {
    $s = Get-Secrets
    $tmp = Join-Path $env:TEMP "nexo-test-$([guid]::NewGuid()).env"
    try {
        Write-Utf8NoBom $tmp "MAIL_PW=$($s.MAIL_USER_PASSWORD)`n"
        Copy-ToVM -Port $Cli.Port -Key $script:SshKey -Source $tmp -Dest '/tmp/nexo-test.env'
    } finally { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
    $log = Join-Path $Evid "cliente-linux-$(Get-Stamp).log"
    $rc = Invoke-SshLogged $Cli.Port 'sudo bash /opt/nexo/scripts/test-cliente-linux.sh /tmp/nexo-test.env 2>&1' $log
    Write-Host "Evidencia: $log"
    if ($rc -ne 0) { exit $rc }
}

function Invoke-WindowsTest {
    # Por la NIC solo-anfitrion si existe; si no, directo a la IP de la sede (el anfitrion debe estar en 10.10.0.0/16)
    $HostOnlyIp = if ($HostOnlyIp) { $HostOnlyIp } else { $Cfg.ip }
    $s = Get-Secrets
    $log = Join-Path $Evid "cliente-windows-$(Get-Stamp).log"
    $lines = New-Object System.Collections.Generic.List[string]
    function Out-Log([string]$m) { $lines.Add($m); Write-Host $m }
    Out-Log "Cliente Windows: $env:COMPUTERNAME ($((Get-CimInstance Win32_OperatingSystem).Caption)) -> NAS \\$HostOnlyIp"
    $fail = 0
    $cases = @(
        @{ user = 'pedro'; share = 'produccion';     expect = $true },
        @{ user = 'pedro'; share = 'administracion'; expect = $false },
        @{ user = 'ana';   share = 'administracion'; expect = $true }
    )
    function Clear-NasMappings {
        Get-SmbMapping -ErrorAction SilentlyContinue | Where-Object { $_.RemotePath -like "\\$HostOnlyIp\*" } |
            ForEach-Object { Remove-SmbMapping -RemotePath $_.RemotePath -Force -UpdateProfile -ErrorAction SilentlyContinue }
    }
    Clear-NasMappings
    foreach ($c in $cases) {
        $root = "\\$HostOnlyIp\$($c.share)"
        $ok = $false
        try {
            # New-SmbMapping recibe la contrasena dentro del proceso (no queda en la linea de comandos)
            New-SmbMapping -RemotePath $root -UserName "SIERRAVERDE\$($c.user)" -Password $s.SMB_USER_PASSWORD `
                -Persistent $false -ErrorAction Stop | Out-Null
            $f = Join-Path $root "prueba-windows-$($c.user).txt"
            [IO.File]::WriteAllText($f, "Escrito desde Windows por $($c.user) $(Get-Date -Format s)`r`n")
            $listing = ([IO.Directory]::GetFiles($root) | ForEach-Object { Split-Path $_ -Leaf }) -join ', '
            $conn = Get-SmbConnection -ServerName $HostOnlyIp -ErrorAction SilentlyContinue | Where-Object { $_.ShareName -eq $c.share } | Select-Object -First 1
            $ok = $true
            $smb = if ($conn) { " (SMB $($conn.Dialect), firmado=$($conn.Signed), cifrado=$($conn.Encrypted))" } else { '' }
            Out-Log "  $($c.user) -> $root : montado y escrito$smb. Contenido: $listing"
        } catch {
            Out-Log "  $($c.user) -> $root : ACCESO DENEGADO ($($_.Exception.Message.Trim()))"
        } finally {
            Clear-NasMappings
        }
        $res = if ($ok -eq $c.expect) { 'OK' } else { $fail++; 'FALLA' }
        Out-Log "  [$res] esperado=$(if ($c.expect) {'permitido'} else {'denegado'})"
    }
    Save-Lines $log $lines
    Write-Host "Evidencia: $log"
    if ($fail) { exit 1 }
}

function Invoke-RaidFalla {
    $log = Join-Path $Evid "simulacro-raid-$(Get-Stamp).log"
    $L = New-Object System.Collections.Generic.List[string]
    function Out-Log([string]$m) { $x = "$(Get-Date -Format 'HH:mm:ss') $m"; $L.Add($x); Write-Host $x }
    $key = $script:SshKey
    $t = [Diagnostics.Stopwatch]::StartNew()
    Out-Log 'Estado inicial:'
    (Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command 'cat /proc/mdstat') | ForEach-Object { Out-Log "  $_" }
    $member = (Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command 'sudo mdadm --detail /dev/md/nas | awk ''/active sync/ {print $NF}'' | sed -n 2p').Trim()
    $cnt = 'sudo grep -rl ^Subject:.Fail.event /home/ana/Maildir/new /home/ana/Maildir/cur | wc -l'
    $before = [int](Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command $cnt | Select-Object -Last 1)
    Out-Log "FALLA simulada en el disco $member (mdadm --fail)"
    Invoke-VMSsh -Port $Vm.Port -Key $key -Command "sudo mdadm --manage /dev/md/nas --fail $member && sudo mdadm --manage /dev/md/nas --remove $member" -Quiet
    (Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command 'cat /proc/mdstat') | ForEach-Object { Out-Log "  $_" }
    Out-Log 'Deteccion: esperando el correo de alerta de mdadm (mdmonitor revisa cada 60 s) en el buzon de ana...'
    $alert = $null
    for ($i = 0; $i -lt 24 -and -not $alert; $i++) {
        Start-Sleep -Seconds 5
        if ([int](Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command $cnt | Select-Object -Last 1) -gt $before) {
            $alert = Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command 'sudo grep -rh ^Subject:.Fail.event /home/ana/Maildir/new | tail -1'
        }
    }
    if ($alert) { Out-Log "  ALERTA RECIBIDA por correo ($([int]$t.Elapsed.TotalSeconds) s): $($alert | Select-Object -First 1)" }
    else { Out-Log '  [AVISO] no llego el correo de alerta en 120 s' }
    # Reemplazo fisico: apagar, quitar el disco fallido y conectar uno nuevo en blanco
    # El disco fisico se identifica por su numero de serie: VirtualBox lo forma con "VB" + los 8 primeros
    # hex del UUID del VDI (el nombre sdX y el numero ataN del kernel no son fiables).
    $serial = ((Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command "lsblk -dno SERIAL $member") | Select-Object -Last 1).Trim()
    $info = Get-VMInfo $Vm.Name
    $port = $null
    foreach ($k in @($info.Keys)) {
        if ($k -match '^SATA-ImageUUID-(\d+)-0$' -and $serial.StartsWith('VB' + $info[$k].Substring(0, 8))) { $port = [int]$Matches[1] }
    }
    if ($null -eq $port) { throw "No se encontro el VDI del disco $member (serie $serial)" }
    Out-Log "Reemplazo del disco $member (serie $serial, puerto SATA $port): apagado, disco nuevo en blanco, arranque"
    Stop-NexoVM $Vm.Name
    $old = $info["SATA-$port-0"]
    $dir = Split-Path -Parent $old
    Invoke-VBox storageattach $Vm.Name --storagectl SATA --port $port --device 0 --medium none | Out-Null
    Invoke-VBox closemedium disk $old --delete | Out-Null
    $new = Join-Path $dir "raid-reemplazo-$(Get-Stamp).vdi"
    Invoke-VBox createmedium disk --filename $new --size 1024 --format VDI | Out-Null
    Invoke-VBox storageattach $Vm.Name --storagectl SATA --port $port --device 0 --type hdd --medium $new | Out-Null
    Start-NexoVM $Vm.Name
    Wait-VMSsh -Port $Vm.Port -Key $key -TimeoutSec 300
    Out-Log 'Reconstruccion SOLO con el codigo: sede.ps1 provision'
    $r = Send-Playbook -Target $Vm -Playbook site.yml -LogFile (Join-Path $Evid "simulacro-raid-provision-$(Get-Stamp).log") -WithSecrets
    Out-Log "provision: changed=$($r.changed)"
    do {
        Start-Sleep -Seconds 5
        $st = Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command 'sudo mdadm --detail /dev/md/nas | grep -E ''State :|Rebuild'''
    } while ($st -match 'recovering|resyncing|Rebuild')
    (Invoke-VMSshOutput -Port $Vm.Port -Key $key -Command 'cat /proc/mdstat; sudo mdadm --detail /dev/md/nas | grep -E ''State :|Active Devices|Failed Devices''') | ForEach-Object { Out-Log "  $_" }
    Out-Log ("TIEMPO TOTAL DE RECUPERACION DEL DISCO: {0:N1} min" -f $t.Elapsed.TotalMinutes)
    Save-Lines $log $L
    Write-Host "Evidencia: $log"
}

function Invoke-Simulacro {
    $log = Join-Path $Evid "simulacro-rto-$(Get-Stamp).log"
    $t0 = Get-Date
    Write-Utf8NoBom $log "Simulacro del auditor - sede Coatepec. Inicio: $t0`n"
    Remove-NexoVM $Vm.Name $script:VmsDir
    $tDestroyed = Get-Date
    Add-Content $log "VM destruida: $tDestroyed" -Encoding UTF8
    Invoke-Up
    $tUp = Get-Date
    Add-Content $log "Reconstruida y configurada: $tUp" -Encoding UTF8
    Invoke-Verify
    $tEnd = Get-Date
    Add-Content $log "Verificacion terminada: $tEnd" -Encoding UTF8
    $m = "RTO MEDIDO (destruccion -> servicio verificado): {0:N1} min" -f ($tEnd - $tDestroyed).TotalMinutes
    Add-Content $log $m -Encoding UTF8; Write-Host $m
    Write-Host "Evidencia: $log"
}

function Invoke-AsBuilt {
    # Ficha as-built generada a partir del codigo (group_vars, sede.ps1) y del sistema en ejecucion
    $out = Join-Path $script:RepoRoot 'docs\as-built-coatepec.md'
    $i = Get-VMInfo $Vm.Name
    if (-not $i) { throw "La VM $($Vm.Name) no existe; ejecuta primero: .\sedes\coatepec\crear.ps1" }
    $b = Get-VMInfo $script:BaseName
    $nics = for ($n = 1; $n -le 3; $n++) {
        $t = $i["nic$n"]; $det = switch ($t) { 'intnet' { "red interna ``$($i["intnet$n"])``" } 'hostonly' { "solo-anfitrion ``$($i["hostonlyadapter$n"])``" } 'bridged' { "modo puente ``$($i["bridgeadapter$n"])`` (red de servicios 10.10.0.0/16)" } 'nat' { 'NAT (SSH 127.0.0.1:' + $Vm.Port + ' -> 22)' } default { $t } }
        "| NIC$n | $t | $det | ``$($i["macaddress$n"])`` |"
    }
    $disks = foreach ($k in ($i.Keys | Where-Object { $_ -match '^SATA-\d+-0$' -and $i[$_] -ne 'none' } | Sort-Object)) {
        $p = $i[$k]; $sz = (Get-Item $p -ErrorAction SilentlyContinue).Length
        "| $k | ``$p`` | $([math]::Round($sz / 1MB, 0)) MB en uso |"
    }
    $verify = Get-ChildItem $Evid -Filter 'verify-*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
    $rto = Get-ChildItem $Evid -Filter 'simulacro-rto-*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
    $inside = Invoke-VMSshOutput -Port $Vm.Port -Key $script:SshKey -Command 'sudo bash /opt/nexo/scripts/asbuilt.sh'
    $md = @"
# Ficha técnica as-built — Sede Coatepec (Integrante B)

> **Generada automáticamente** con ``.\sedes\coatepec\sede.ps1 asbuilt`` el $(Get-Date -Format 'yyyy-MM-dd HH:mm') a partir del código del
> repositorio (``sedes/coatepec/ansible``, ``sedes/coatepec/sede.ps1``, ``config/nexo.yml``) y del estado real de la VM. No editar a mano:
> regenerar después de cada cambio.

## 1. Identificación

| Campo | Valor |
|---|---|
| Organización | Grupo Sierra Verde Agroindustrial S.A. de C.V. |
| Sede | Coatepec — interlocutor: Sr. Iván Mendoza |
| Responsable | Integrante B — Roberto Pérez de la Garza |
| Función | Correo ``sierraverde.test`` (SMTP/IMAP, SPF, DKIM, DMARC), NAS (RAID 5, Samba, NFS), respaldos de la BD de trazabilidad |
| VM | ``$($Vm.Name)`` — hostname ``$($Cfg.hostname)``, IP ``$($Cfg.ip)/$($Cfg.prefijo)`` (UUID ``$($i['UUID'])``) |
| Imagen base | ``$($script:BaseName)`` (snapshot ``base``), Debian 13 instalado desde la ISO oficial con ``sedes/coatepec/lib/preseed-debian13.cfg`` |
| Punto de entrada | ``.\sedes\coatepec\crear.ps1`` / ``.\sedes\coatepec\destruir.ps1`` (llamados por ``nexo.ps1``) |

## 2. Hardware virtual (VirtualBox $((Invoke-VBox --version) -join ''))

| Recurso | Valor |
|---|---|
| vCPU / RAM | $($i['cpus']) / $($i['memory']) MiB |
| Tipo de SO | $($i['ostype']) |
| Carpeta | ``$(Split-Path -Parent $i['CfgFile'])`` |

| NIC | Tipo | Conexión | MAC |
|---|---|---|---|
$($nics -join "`n")

| Puerto SATA | Disco | Tamaño |
|---|---|---|
$($disks -join "`n")

$($inside -join "`n")

## 11. Código que define esta sede

| Capa | Archivo |
|---|---|
| Aprovisionamiento (VM, discos, NICs) | ``sedes/coatepec/lib/vbox.psm1``, ``sedes/coatepec/sede.ps1``, ``crear.ps1``, ``destruir.ps1`` |
| Configuración | ``sedes/coatepec/ansible/site.yml`` → roles ``common, network, raid, nas, mail, dns_lab, db_lab, backup, monitoring`` |
| Variables no secretas | ``config/nexo.yml`` (sede ``coatepec``) y ``sedes/coatepec/ansible/group_vars/all.yml`` |
| Secretos | ``secrets/coatepec/coatepec.env`` y ``secrets/coatepec/dkim/lab.private`` (ignorados por git) |
| Verificación | ``tests/validar-coatepec.sh``, ``sedes/coatepec/scripts/test-cliente-linux.sh``, ``sede.ps1 windows-test`` |

## 12. Última verificación

- Verificación funcional: ``$(if ($verify) { "evidencias/coatepec/$($verify.Name)" } else { 'sin ejecutar' })`` — $(if ($verify) { (Select-String -Path $verify.FullName -Pattern 'RESULTADO').Line } )
- Simulacro (destruir y reconstruir): ``$(if ($rto) { "evidencias/coatepec/$($rto.Name)" } else { 'sin ejecutar' })`` — $(if ($rto) { (Select-String -Path $rto.FullName -Pattern 'RTO MEDIDO').Line } )
"@
    Write-Utf8NoBom $out $md
    Write-Host "[OK] As-built generado: $out"
}

switch ($Accion) {
    'asbuilt'      { Invoke-AsBuilt }
    'capturas'     { & (Join-Path $SedeDir 'scripts\capturas.ps1') }
    'up'           { Invoke-Up }
    'provision'    { $r = Send-Playbook -Target $Vm -Playbook site.yml -LogFile (Join-Path $Evid "provision-$(Get-Stamp).log") -WithSecrets; Save-DkimKey; "changed=$($r.changed)" }
    { $_ -in 'twice', 'idempotencia' } { Invoke-Twice }
    { $_ -in 'verify', 'validar' }     { Invoke-Verify }
    'cliente-up'   { Invoke-ClienteUp }
    'cliente-test' { Invoke-ClienteTest }
    'windows-test' { Invoke-WindowsTest }
    'raid-falla'   { Invoke-RaidFalla }
    'simulacro'    { Invoke-Simulacro }
    { $_ -in 'status', 'estado' }      { foreach ($n in $Vm.Name, $Cli.Name, $script:BaseName) { '{0,-22} {1}' -f $n, (Get-VMState $n) } }
    'ssh'          { & ssh.exe @((Get-SshBaseArgs $Vm.Port $script:SshKey) + @('nexo@127.0.0.1')) }
    'destroy'      { Remove-NexoVM $Cli.Name $script:VmsDir; Remove-NexoVM $Vm.Name $script:VmsDir }
    default        { Get-Help $PSCommandPath -Detailed | Out-Host }
}
