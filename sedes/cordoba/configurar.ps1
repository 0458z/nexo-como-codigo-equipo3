<#
  Sede CÓRDOBA - Integrante C (Cristóbal). Configura cor-win01 (Windows Server 2025).
  Vagrant lo ejecuta DENTRO de la VM, por WinRM, cada vez que se aprovisiona.
  Es IDEMPOTENTE: revisa cada cosa y solo la cambia si no está como debe.
  Al final imprime "changed=N" (igual que Ansible) para la prueba de idempotencia.
#>
param(
  [string]$Ip = '10.10.30.10',
  [int]$Prefijo = 16,
  [string]$Mac = '080027A0300A',
  [string]$Dns = '10.10.10.10',
  [string]$Dominio = 'sierraverde.test',
  [string]$Nombre = 'cor-win01',
  [string]$ZabbixServidor = '10.10.40.10',
  [string]$ZabbixMetadata = 'sierraverde windows cordoba',
  [string]$ZabbixMsi = 'https://cdn.zabbix.com/zabbix/binaries/stable/7.0/7.0.22/zabbix_agent2-7.0.22-windows-amd64-openssl.msi',
  [string]$NasIp = '10.10.20.10',                 # NAS de Coatepec (Integrante B)
  [string]$NasRecurso = 'administracion',         # carpeta compartida del área de Córdoba
  [string]$NasUsuario = 'SIERRAVERDE\ana',        # usuario de Samba de esa área
  [string]$NasUnidad = 'Z:'
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$script:cambios = 0
function Cambio([string]$t) { $script:cambios++; Write-Host "[NEXO] cambio: $t" }
function Ok([string]$t) { Write-Host "[NEXO] ok:     $t" }

Write-Host "[NEXO] Configurando $Nombre ($((Get-CimInstance Win32_OperatingSystem).Caption))"

# 1. Zona horaria de México
$zona = 'Central Standard Time (Mexico)'
if ((Get-TimeZone).Id -ne $zona) { Set-TimeZone -Id $zona; Cambio 'zona horaria' } else { Ok 'zona horaria' }

# 2. Interfaz de la sede (adaptador en modo puente), localizada por su MAC fija
$macFmt = ($Mac.ToUpper() -replace '(..)(?!$)', '$1-')          # 080027A0300A -> 08-00-27-A0-30-0A
$nic = Get-NetAdapter | Where-Object { $_.MacAddress -eq $macFmt }
if (-not $nic) { throw "No hay interfaz con MAC $macFmt" }
if ($nic.Name -ne 'NEXO-Sede') {
  Rename-NetAdapter -Name $nic.Name -NewName 'NEXO-Sede'; Cambio 'nombre de la interfaz'
  $nic = Get-NetAdapter -Name 'NEXO-Sede'
} else { Ok 'nombre de la interfaz' }

# 3. IP fija del plan 10.10.0.0/16 (sin puerta de enlace: internet sale por el adaptador NAT)
$ips = @(Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue)
if (-not ($ips | Where-Object { $_.IPAddress -eq $Ip -and $_.PrefixLength -eq $Prefijo })) {
  Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Disabled
  $ips | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
  New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $Ip -PrefixLength $Prefijo | Out-Null
  Cambio "IP $Ip/$Prefijo"
} else { Ok "IP $Ip/$Prefijo" }

# 4. DNS interno de Xalapa y sufijo del dominio
$dnsActual = @((Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses)
if (($dnsActual -join ',') -ne $Dns) {
  Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $Dns; Cambio "DNS $Dns"
} else { Ok "DNS $Dns" }
if ((Get-DnsClient -InterfaceIndex $nic.ifIndex).ConnectionSpecificSuffix -ne $Dominio) {
  Set-DnsClient -InterfaceIndex $nic.ifIndex -ConnectionSpecificSuffix $Dominio; Cambio "sufijo $Dominio"
} else { Ok "sufijo $Dominio" }

# 5. Firewall: ping y agente de Zabbix, solo desde la red del laboratorio
$reglas = @(
  @{ Nombre = 'NEXO-Ping';          Extra = @{ Protocol = 'ICMPv4'; IcmpType = 8 } },
  @{ Nombre = 'NEXO-Zabbix-Agente'; Extra = @{ Protocol = 'TCP'; LocalPort = 10050 } }
)
foreach ($r in $reglas) {
  if (-not (Get-NetFirewallRule -Name $r.Nombre -ErrorAction SilentlyContinue)) {
    $extra = $r.Extra
    New-NetFirewallRule -Name $r.Nombre -DisplayName $r.Nombre -Direction Inbound -Action Allow `
      -RemoteAddress '10.10.0.0/16' @extra | Out-Null
    Cambio "regla de firewall $($r.Nombre)"
  } else { Ok "regla de firewall $($r.Nombre)" }
}

# 6. Agente 2 de Zabbix con autorregistro (metadata "sierraverde windows cordoba")
$servicio = 'Zabbix Agent 2'
if (-not (Get-Service -Name $servicio -ErrorAction SilentlyContinue)) {
  $msi = Join-Path $env:TEMP 'zabbix_agent2.msi'
  Invoke-WebRequest -Uri $ZabbixMsi -OutFile $msi -UseBasicParsing
  $argumentos = "/i `"$msi`" /qn SERVER=$ZabbixServidor SERVERACTIVE=$ZabbixServidor HOSTNAME=$Nombre HOSTMETADATA=`"$ZabbixMetadata`""
  $p = Start-Process -FilePath msiexec.exe -ArgumentList $argumentos -Wait -PassThru
  if ($p.ExitCode -ne 0) { throw "La instalación del agente terminó con código $($p.ExitCode)" }
  Cambio 'agente de Zabbix instalado'
} else { Ok 'agente de Zabbix instalado' }

$conf = 'C:\Program Files\Zabbix Agent 2\zabbix_agent2.conf'
$deseado = [ordered]@{ Server = $ZabbixServidor; ServerActive = $ZabbixServidor; Hostname = $Nombre; HostMetadata = $ZabbixMetadata }
$lineas = [System.Collections.Generic.List[string]](Get-Content $conf)
$modificado = $false
foreach ($clave in $deseado.Keys) {
  $linea = "$clave=$($deseado[$clave])"
  $i = $lineas.FindLastIndex([Predicate[string]]{ param($l) $l -match "^\s*$clave=" })
  if ($i -ge 0) { if ($lineas[$i] -ne $linea) { $lineas[$i] = $linea; $modificado = $true } }
  else { $lineas.Add($linea); $modificado = $true }
}
if ($modificado) {
  Set-Content -Path $conf -Value $lineas -Encoding ASCII
  Restart-Service -Name $servicio; Cambio 'configuración del agente'
} else { Ok 'configuración del agente' }
if ((Get-Service -Name $servicio).Status -ne 'Running') { Start-Service -Name $servicio; Cambio 'agente encendido' }
Set-Service -Name $servicio -StartupType Automatic

# 7. Cliente del NAS de Coatepec (Integrante B): unidad Z: -> \\10.10.20.10\administracion como SIERRAVERDE\ana.
#    Mapeo GLOBAL (New-SmbGlobalMapping): sirve a todos los usuarios del servidor y sobrevive reinicios.
#    La contraseña se lee de secrets\secretos.yml (clave coatepec_smb_password, la misma que aplica
#    cot-mail01 de la Parte B) por la carpeta compartida
#    de Vagrant; nunca viaja en la línea de comandos ni se imprime.
function Leer-Secreto([string]$clave) {
  $archivo = 'C:\vagrant\secrets\secretos.yml'
  if (-not (Test-Path $archivo)) { return $null }
  foreach ($l in Get-Content $archivo -Encoding UTF8) {
    if ($l -match "^\s*$clave\s*[:=]\s*(.+?)\s*$") {
      $v = $Matches[1]
      if ($v -match '^"(.*)"' -or $v -match "^'(.*)'") { return $Matches[1] }
      return ($v -replace '\s+#.*$', '').Trim()
    }
  }
  return $null
}
# El NAS puede tardar unos segundos en responder justo después de crear o reiniciar Coatepec:
# hasta 2 intentos antes de dejarlo "pendiente"
function NAS-Responde([string]$ip) {
  for ($i = 1; $i -le 2; $i++) {
    if (Test-NetConnection $ip -Port 445 -InformationLevel Quiet -WarningAction SilentlyContinue) { return $true }
    if ($i -lt 2) { Start-Sleep -Seconds 10 }
  }
  return $false
}
$recurso = "\\$NasIp\$NasRecurso"
$mapeo = Get-SmbGlobalMapping -RemotePath $recurso -ErrorAction SilentlyContinue
if ($mapeo -and $mapeo.Status -eq 'OK') { Ok "NAS $recurso en $NasUnidad" }
else {
  $claveNas = Leer-Secreto 'coatepec_smb_password'
  if (-not $claveNas -or $claveNas -like 'CAMBIAR*') { $claveNas = Leer-Secreto 'smb_user_password' }   # nombre anterior de la clave
  if (-not $claveNas -or $claveNas -like 'CAMBIAR*') {
    Write-Host "[NEXO] pendiente: falta coatepec_smb_password en secrets\secretos.yml (NAS sin montar)"
  } elseif (-not (NAS-Responde $NasIp)) {
    Write-Host "[NEXO] pendiente: el NAS $NasIp no responde en el puerto 445 (se monta en la siguiente provisión)"
  } else {
    if ($mapeo) { Remove-SmbGlobalMapping -RemotePath $recurso -Force }
    $cred = New-Object System.Management.Automation.PSCredential($NasUsuario, (ConvertTo-SecureString $claveNas -AsPlainText -Force))
    New-SmbGlobalMapping -RemotePath $recurso -Credential $cred -LocalPath $NasUnidad -Persistent $true | Out-Null
    Cambio "NAS $recurso montado en $NasUnidad como $NasUsuario"
  }
  $claveNas = $null
}

Write-Host "[NEXO] cordoba : changed=$script:cambios"
