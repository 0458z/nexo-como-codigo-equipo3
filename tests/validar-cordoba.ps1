# Pruebas de aceptación - Sede Córdoba (Integrante C). Se ejecuta DENTRO de cor-win01.
# Uso: .\nexo.ps1 validar -Sede cordoba   (usa "vagrant winrm" en lugar de "vagrant ssh")
$ok = 0; $falla = 0
function Prueba([string]$d, [scriptblock]$b) {
  try { if (& $b) { Write-Host "  [OK]    $d"; $script:ok++ } else { Write-Host "  [FALLA] $d"; $script:falla++ } }
  catch { Write-Host "  [FALLA] $d : $($_.Exception.Message)"; $script:falla++ }
}
$so = Get-CimInstance Win32_OperatingSystem
Write-Host "== NEXO - validación sede Córdoba ($env:COMPUTERNAME, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) =="
Write-Host "   SO: $($so.Caption) ($($so.Version))"
Write-Host "-- Sistema"
Prueba 'Sistema operativo Windows Server 2025'      { $so.Caption -match 'Windows Server 2025' }
Prueba 'Nombre del equipo cor-win01'                 { $env:COMPUTERNAME -eq 'COR-WIN01' }
Prueba 'Zona horaria de México'                      { (Get-TimeZone).Id -eq 'Central Standard Time (Mexico)' }
Write-Host "-- Red"
Prueba 'IP 10.10.30.10/16 en la interfaz NEXO-Sede'  { [bool](Get-NetIPAddress -InterfaceAlias 'NEXO-Sede' -IPAddress 10.10.30.10 -PrefixLength 16 -ErrorAction Stop) }
Prueba 'DNS de la sede = 10.10.10.10 (Xalapa)'       { (Get-DnsClientServerAddress -InterfaceAlias 'NEXO-Sede' -AddressFamily IPv4).ServerAddresses -contains '10.10.10.10' }
Prueba 'Resuelve xal-idm01.sierraverde.test'         { (Resolve-DnsName xal-idm01.sierraverde.test -Server 10.10.10.10 -Type A -ErrorAction Stop).IPAddress -contains '10.10.10.10' }
Write-Host "-- Monitoreo"
Prueba 'Servicio Zabbix Agent 2 en ejecución'        { (Get-Service 'Zabbix Agent 2').Status -eq 'Running' }
Prueba 'Agente con metadata de autorregistro'        { Select-String -Path 'C:\Program Files\Zabbix Agent 2\zabbix_agent2.conf' -Pattern '^HostMetadata=sierraverde windows' -Quiet }
Prueba 'Llega al servidor Zabbix 10.10.40.10:10051'  { Test-NetConnection 10.10.40.10 -Port 10051 -InformationLevel Quiet -WarningAction SilentlyContinue }
Write-Host "-- Almacenamiento (NAS de Coatepec, Integrante B)"
$nas = '\\10.10.20.10\administracion'
if (Test-NetConnection 10.10.20.10 -Port 445 -InformationLevel Quiet -WarningAction SilentlyContinue) {
  Prueba "Unidad Z: montada en $nas (SIERRAVERDE\ana)" { (Get-SmbGlobalMapping -RemotePath $nas -ErrorAction Stop).Status -eq 'OK' }
  Prueba 'Escribe, lee y borra un archivo en el NAS' {
    $f = "$nas\nexo-prueba-cor-win01.txt"; $t = "cor-win01 $(Get-Date -Format s)"
    Set-Content -Path $f -Value $t; $leido = (Get-Content -Path $f) -join ''; Remove-Item -Path $f
    $leido -eq $t
  }
} else {
  Write-Host "  [INFO]  El NAS 10.10.20.10 (Coatepec) no responde en el puerto 445: se prueba cuando su VM esté en la red"
}
Write-Host "== Resultado: $ok correctas, $falla fallidas =="
if ($falla -gt 0) { exit 1 }
