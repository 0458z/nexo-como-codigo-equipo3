<#
  NEXO como Código - PUNTO DE ENTRADA ÚNICO (Windows / PowerShell)
  Uso:
    .\nexo.ps1 up            # crea y configura todo desde cero
    .\nexo.ps1 destroy       # destruye todas las VM (y la nube, si existe)
    .\nexo.ps1 provision     # reaplica la configuración (corrige deriva)
    .\nexo.ps1 reiniciar     # reinicia la(s) VM y reaplica la configuración
    .\nexo.ps1 validar       # pruebas de aceptación
    .\nexo.ps1 idempotencia  # 2a ejecución: debe reportar changed=0 (Linux: Ansible; Windows: PowerShell)
    .\nexo.ps1 asbuilt       # genera docs/as-built/<sede>-generado.md desde la VM real
    .\nexo.ps1 estado
  Opcional: -Sede xalapa   (solo una sede; -Sede nube = solo la nube de Azure;
            -Sede coatepec = solo la sede de la Parte B, que se crea con sus scripts de VBoxManage)
#>
param(
  [ValidateSet('up','destroy','provision','reiniciar','validar','idempotencia','asbuilt','estado','carga','simulacro')]
  [string]$Accion = 'up',
  [string]$Sede = ''
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force -Path logs | Out-Null
$ts  = Get-Date -Format 'yyyyMMdd-HHmmss'
$Log = Join-Path $PSScriptRoot "logs\$Accion-$ts.log"
$Res = Join-Path $PSScriptRoot 'logs\ultimo-resultado.txt'

function Escribe([string]$t) { Write-Host $t; Add-Content -Path $Log -Value $t -Encoding UTF8 }

function Invoke-Vagrant([string[]]$a) {
  Escribe "`n>>> vagrant $($a -join ' ')"
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  & vagrant.exe @a 2>&1 | ForEach-Object { Escribe "$_" }
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  return $code
}

function Sedes() { if ($Sede) { @($Sede) } else { @() } }

# Región de Azure elegida por sedes\nube\crear.ps1 (la misma que lee Keycloak)
function RegionNube() {
  if (Test-Path 'secrets\nube-region.txt') { return (Get-Content 'secrets\nube-region.txt' -Raw).Trim().ToLower() }
  return 'southcentralus'
}

# Ejecuta un script (nube de C, sede Coatepec de B) en otro proceso de PowerShell, para
# que los mensajes por stderr (Terraform, VBoxManage, ssh) no se confundan con errores.
function Invoke-Nube([string]$script, [string[]]$extra = @()) {
  Escribe "`n>>> $script $($extra -join ' ')"
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script @extra 2>&1 | ForEach-Object { Escribe "$_" }
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  return $code
}

# Sedes Windows (Integrante C): se administran por WinRM y su provisionador se llama 'windows'
$SedesWindows = @('cordoba')
# VM encendidas según Vagrant (sin importar -Sede)
function Encendidas() {
  @((& vagrant.exe status --machine-readable 2>$null) | ForEach-Object {
    $c = "$_" -split ','; if ($c.Count -gt 3 -and $c[2] -eq 'state' -and $c[3] -eq 'running') { $c[1] }
  } | Select-Object -Unique)
}
function Maquinas() {
  if ($Sede) { return @($Sede) }
  $lista = @(Encendidas)
  if ((Coatepec-Habilitada) -and (Coatepec-Encendida)) { $lista += 'coatepec' }
  return $lista
}

# ---------------------------------------------------------------------------
# Sede Coatepec (Integrante B): NO usa Vagrant. La crean sus propios scripts con VBoxManage
# (sedes\coatepec\crear.ps1, destruir.ps1 y sede.ps1); el Vagrantfile se la salta porque
# config\nexo.yml trae "aprovisionamiento:". Aquí solo se llaman esos scripts.
$VmCoatepec = 'NEXO-COT-MAIL01'
function Leer-Valor([string]$linea, [string]$clave) {
  # Valor de "clave: valor" con o sin comillas y sin el comentario final ($null si no es esa clave)
  if ($linea -match "^\s*$clave\s*:\s*(?:`"([^`"]*)`"|'([^']*)'|([^#]*?))\s*(#.*)?$") { return "$($Matches[1])$($Matches[2])$($Matches[3])".Trim() }
  return $null
}
function Coatepec-Habilitada() {
  if (-not (Test-Path 'sedes\coatepec\crear.ps1')) { return $false }
  $hab = $false
  foreach ($f in @('config\nexo.yml', 'config\nexo.local.yml')) {   # nexo.local.yml puede apagarla en esta PC
    if (-not (Test-Path $f)) { continue }
    $dentro = $false
    foreach ($l in Get-Content $f -Encoding UTF8) {
      if ($l -match '^\s{2}coatepec:\s*$') { $dentro = $true }
      elseif ($dentro -and $l -match '^\s{0,2}[^\s#]') { $dentro = $false }
      elseif ($dentro -and $l -match '^\s{4}habilitada:\s*(true|false)') { $hab = ($Matches[1] -eq 'true') }
    }
  }
  return $hab
}
function Coatepec-Encendida() {
  $vbox = if ($env:VBOX_MSI_INSTALL_PATH) { Join-Path $env:VBOX_MSI_INSTALL_PATH 'VBoxManage.exe' } else { 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe' }
  if (-not (Test-Path $vbox)) { return $false }
  # 'Continue': en PowerShell 5.1 el texto de stderr de VBoxManage (VM inexistente) sería un error fatal con 'Stop'
  $ErrorActionPreference = 'Continue'
  $info = & $vbox showvminfo $VmCoatepec --machinereadable 2>$null
  return [bool]($info -match '^VMState="running"')
}
# Datos de ESTA PC para los scripts de B sin tocar config\nexo.yml: adaptador puente e ISO de Debian 13
# (los toma de config\nexo.local.yml: red.adaptador_puente e iso_debian)
function Preparar-Coatepec() {
  if (-not (Test-Path 'config\nexo.local.yml')) { return }
  foreach ($l in Get-Content 'config\nexo.local.yml' -Encoding UTF8) {
    $v = Leer-Valor $l 'adaptador_puente'; if ($v -and -not $env:NEXO_ADAPTADOR_PUENTE) { $env:NEXO_ADAPTADOR_PUENTE = $v }
    $v = Leer-Valor $l 'iso_debian';       if ($v -and -not $env:NEXO_DEBIAN_ISO)       { $env:NEXO_DEBIAN_ISO = $v }
  }
}
# Datos que la Parte C entrega a la Parte B para los respaldos: BD del portal en la nube (por el
# túnel de hua-mon01) y SAS del almacenamiento de objetos. Se copian de secrets\ a
# secrets\coatepec\coatepec.env SOLO si ahí están vacíos; nunca se imprimen. $true si cambió algo.
function Completar-SecretosCoatepec() {
  $archivo = Join-Path $PSScriptRoot 'secrets\coatepec\coatepec.env'
  if (-not (Test-Path $archivo)) { return $false }
  $datos = @{}
  foreach ($l in Get-Content 'secrets\secretos.yml' -Encoding UTF8) {
    $v = Leer-Valor $l 'respaldo_ro_password'
    if ($v -and $v -notlike 'CAMBIAR*') { $datos['PORTAL_DB_PASSWORD'] = $v; $datos['PORTAL_DB_HOST'] = '10.10.100.10' }
  }
  if (Test-Path 'secrets\sas-coatepec.txt') {
    foreach ($l in Get-Content 'secrets\sas-coatepec.txt' -Encoding UTF8) {
      $v = Leer-Valor $l 'contenedor'; if ($v) { $datos['BACKUP_BUCKET'] = $v }
      if ($l -match '^\s*url_sas:\s*(\S+)') { $datos['RCLONE_CONFIG_NUBE_SAS_URL'] = $Matches[1]; $datos['RCLONE_CONFIG_NUBE_TYPE'] = 'azureblob' }
    }
  }
  $cambio = $false
  $lineas = foreach ($l in Get-Content $archivo) {
    if ($l -match '^([A-Z0-9_]+)=\s*$' -and $datos[$Matches[1]]) { $cambio = $true; "$($Matches[1])=$($datos[$Matches[1]])" } else { $l }
  }
  if ($cambio) {
    [IO.File]::WriteAllText($archivo, (($lineas -join "`n") + "`n"), (New-Object Text.UTF8Encoding($false)))
    Escribe '[NEXO] coatepec: datos de respaldo de la Parte C (BD del portal y SAS) copiados a secrets\coatepec\coatepec.env'
  }
  return $cambio
}
function Invoke-Coatepec([string]$script, [string[]]$extra = @()) {
  Preparar-Coatepec
  return (Invoke-Nube "sedes\coatepec\$script" $extra)
}
# Crea (o reaplica) Coatepec y le pasa los datos de respaldo de C
function Crear-Coatepec() {
  $antes = Completar-SecretosCoatepec
  if ((Invoke-Coatepec 'crear.ps1') -ne 0) { throw 'la creación de Coatepec falló' }
  # La 1a vez crear.ps1 genera coatepec.env: se completan los datos de C y se reaplica una vez
  if (-not $antes -and (Completar-SecretosCoatepec)) {
    if ((Invoke-Coatepec 'sede.ps1' @('provision')) -ne 0) { throw 'no se pudo reaplicar Coatepec con los datos de respaldo' }
  }
}
# Sedes que maneja Vagrant (todas menos coatepec y nube)
function SedesVagrant() { if ($Sede -and $Sede -ne 'coatepec' -and $Sede -ne 'nube') { @($Sede) } else { @() } }
$SoloCoatepec = ($Sede -eq 'coatepec')
$ConCoatepec  = ((-not $Sede) -or $SoloCoatepec) -and (Coatepec-Habilitada)

# "12 min 5 s" (minutos completos; [int] redondeaba y sumaba un minuto de más)
function Duracion([TimeSpan]$t) { return "$([math]::Floor($t.TotalMinutes)) min $($t.Seconds) s" }

# Crea o actualiza la nube (Integrante C) y activa el túnel en hua-mon01
function Crear-Nube() {
  $regionAntes = RegionNube
  $codigoNube = Invoke-Nube 'sedes\nube\crear.ps1'
  # Si la nube quedó en otra región, Keycloak (Xalapa) debe aceptar la nueva URL del portal
  if ((RegionNube) -ne $regionAntes -and (Encendidas) -contains 'xalapa') {
    Escribe "[NEXO] La nube está en la región $(RegionNube): actualizo Keycloak en xalapa"
    if ((Invoke-Vagrant @('provision', 'xalapa', '--provision-with', 'ansible')) -ne 0) { throw 'no se pudo actualizar Keycloak en xalapa' }
  }
  if ($codigoNube -ne 0) { throw 'la creación de la nube falló' }
  # Activa el túnel en hua-mon01 con la configuración recién generada
  if ((Encendidas) -contains 'huatusco') {
    if ((Invoke-Vagrant @('provision', 'huatusco', '--provision-with', 'ansible')) -ne 0) { throw 'no se pudo activar el túnel en huatusco' }
  }
  # La recuperación termina cuando el portal responde por HTTPS (cloud-init tarda unos minutos
  # en instalar Docker, construir el portal, levantar el túnel y obtener el certificado)
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $url = "https://sierraverde-portal-eq3.$(RegionNube).cloudapp.azure.com/salud"
  Escribe "[NEXO] Esperando a que el portal de la nube responda: $url"
  $espera = [Diagnostics.Stopwatch]::StartNew(); $listo = $false
  while (-not $listo -and $espera.Elapsed.TotalMinutes -lt 15) {
    try { $listo = ((Invoke-WebRequest -UseBasicParsing -TimeoutSec 10 -Uri $url).StatusCode -eq 200) } catch { }
    if (-not $listo) { Start-Sleep -Seconds 10 }
  }
  if (-not $listo) { throw "el portal de la nube no respondió en 15 min: $url" }
  Escribe "[NEXO] Portal de la nube en línea con HTTPS tras $(Duracion $espera.Elapsed) de espera ($(Get-Date -Format 'HH:mm:ss'))"
}

# Ejecuta las pruebas de aceptación de cada sede de la lista; devuelve $false si alguna falla
function Validar-Sedes([string[]]$lista) {
  $bien = $true
  foreach ($s in $lista) {
    if ($s -eq 'coatepec') {
      if ((Invoke-Coatepec 'sede.ps1' @('validar')) -ne 0) { $bien = $false }
    } elseif ($SedesWindows -contains $s) {
      if (-not (Test-Path "tests\validar-$s.ps1")) { Escribe "[NEXO] $s no tiene tests\validar-$s.ps1"; continue }
      $cmd = "powershell -NoProfile -ExecutionPolicy Bypass -File C:\vagrant\tests\validar-$s.ps1"
      if ((Invoke-Vagrant @('winrm', $s, '-e', '-c', $cmd)) -ne 0) { $bien = $false }
    } else {
      if (-not (Test-Path "tests\validar-$s.sh")) { Escribe "[NEXO] $s no tiene tests\validar-$s.sh"; continue }
      if ((Invoke-Vagrant @('ssh', $s, '-c', "sudo bash /vagrant/tests/validar-$s.sh")) -ne 0) { $bien = $false }
    }
  }
  return $bien
}

$sw = [Diagnostics.Stopwatch]::StartNew()
$ok = $true
try {
  if (-not (Get-Command vagrant.exe -ErrorAction SilentlyContinue)) { throw 'Falta Vagrant en el PATH.' }
  if (-not (Test-Path 'secrets\secretos.yml')) { throw 'Falta secrets\secretos.yml (copiar de secrets\secretos.example.yml).' }
  Escribe "[NEXO] Acción: $Accion  Sede: $(if($Sede){$Sede}else{'todas'})  Inicio: $(Get-Date)"

  switch ($Accion) {
    'up' {
      # Descarga de la caja con reintentos (Vagrant reanuda descargas parciales)
      $box = ((Select-String -Path 'config\nexo.yml' -Pattern '^\s*box_debian:\s*(\S+)').Matches[0].Groups[1].Value)
      $tiene = (& vagrant.exe box list 2>$null) -match "^$([regex]::Escape($box))\s"
      for ($i = 1; -not $tiene -and $i -le 8; $i++) {
        Escribe "[NEXO] Descargando caja $box (intento $i/8)"
        Invoke-Vagrant @('box','add',$box,'--provider','virtualbox','--architecture','amd64') | Out-Null
        $tiene = (& vagrant.exe box list 2>$null) -match "^$([regex]::Escape($box))\s"
      }
      if (-not $tiene) { throw "No se pudo descargar la caja $box" }
      # Coatepec (B) primero: así Córdoba encuentra el NAS y lo monta en esta misma ejecución
      # Si Coatepec falla (p. ej. falta la ISO de Debian), se reporta y se siguen creando las demás sedes
      if ($ConCoatepec) { try { Crear-Coatepec } catch { $ok = $false; Escribe "[NEXO] ERROR en coatepec: $_ (sigo con las demás sedes)" } }
      if ($Sede -ne 'nube' -and -not $SoloCoatepec) {
        if ((Invoke-Vagrant (@('up') + (SedesVagrant) + @('--provision'))) -ne 0) { throw 'vagrant up falló' }
      }
      # Nube (Integrante C): con "up" completo o con "-Sede nube"
      if ((-not $Sede -or $Sede -eq 'nube') -and (Test-Path 'sedes\nube\crear.ps1')) { Crear-Nube }
    }
    'provision' {
      if ($ConCoatepec) {
        $null = Completar-SecretosCoatepec
        if ((Invoke-Coatepec 'sede.ps1' @('provision')) -ne 0) { throw 'provision de coatepec falló' }
      }
      if (-not $SoloCoatepec) {
        if ((Invoke-Vagrant (@('provision') + (SedesVagrant))) -ne 0) { throw 'vagrant provision falló' }
      }
    }
    'reiniciar' {
      if ($SoloCoatepec) {
        if ((Invoke-Coatepec 'sede.ps1' @('provision')) -ne 0) { throw 'provision de coatepec falló' }
      } elseif ((Invoke-Vagrant (@('reload') + (SedesVagrant) + @('--provision'))) -ne 0) { throw 'vagrant reload falló' }
    }
    'idempotencia' {
      foreach ($m in (Maquinas)) {
        if ($m -eq 'coatepec') {
          # sede.ps1 idempotencia falla (código 1) si changed > 0
          if ((Invoke-Coatepec 'sede.ps1' @('idempotencia')) -ne 0) { Escribe '[NEXO] IDEMPOTENCIA FALLA: coatepec'; $ok = $false }
          continue
        }
        $prov = if ($SedesWindows -contains $m) { 'windows' } else { 'ansible' }
        if ((Invoke-Vagrant @('provision', $m, '--provision-with', $prov)) -ne 0) { throw "provision de $m falló" }
      }
      $recaps = @(Select-String -Path $Log -Pattern 'changed=(\d+)')
      $malos  = @($recaps | Where-Object { $_.Matches[0].Groups[1].Value -ne '0' })
      if ($recaps.Count -gt 0 -and $malos.Count -eq 0) { Escribe '[NEXO] IDEMPOTENCIA OK: changed=0' }
      else { Escribe "[NEXO] IDEMPOTENCIA FALLA: $(($malos | ForEach-Object { $_.Line.Trim() }) -join ' | ')"; $ok = $false }
    }
    'validar' {
      # Con -Sede valida esa sede; sin -Sede valida todas las VM encendidas que tengan pruebas
      $lista = if ($Sede) { @($Sede) } else { @(Maquinas) }
      if (-not (Validar-Sedes $lista)) { $ok = $false }
    }
    'asbuilt' {
      $s = if ($Sede) { $Sede } else { 'xalapa' }
      if ($s -eq 'coatepec') { if ((Invoke-Coatepec 'sede.ps1' @('asbuilt')) -ne 0) { $ok = $false } }
      elseif ((Invoke-Vagrant @('ssh', $s, '-c', "sudo bash /vagrant/tests/asbuilt-$s.sh")) -ne 0) { $ok = $false }
    }
    'destroy' {
      # Nube (Integrante C): "-Sede nube" destruye solo el portal (simulacro);
      # sin -Sede destruye TODO, respaldos incluidos (cierre del proyecto).
      if ((-not $Sede -or $Sede -eq 'nube') -and (Test-Path 'sedes\nube\destruir.ps1')) {
        $extra = if ($Sede) { @() } else { @('-Todo') }
        if ((Invoke-Nube 'sedes\nube\destruir.ps1' $extra) -ne 0) { throw 'la destrucción de la nube falló' }
      }
      # Coatepec (B): su VM y sus discos del RAID (la imagen base de Debian se conserva,
      # igual que Vagrant conserva sus cajas; se borra con sedes\coatepec\destruir.ps1 -Base)
      if ($ConCoatepec) {
        if ((Invoke-Coatepec 'destruir.ps1') -ne 0) { throw 'la destrucción de coatepec falló' }
      }
      if ($Sede -ne 'nube' -and -not $SoloCoatepec) {
        if ((Invoke-Vagrant (@('destroy','-f') + (SedesVagrant))) -ne 0) { throw 'vagrant destroy falló' }
      }
    }
    'estado' {
      Invoke-Vagrant @('status') | Out-Null
      if (Coatepec-Habilitada) { Invoke-Coatepec 'sede.ps1' @('status') | Out-Null }
    }
    'carga' {
      # Prueba de carga del portal (Integrante C): -Sede nube (por defecto) o -Sede huatusco.
      # k6 corre en un contenedor dentro de hua-mon01; la evidencia queda en evidencias\carga\
      $destino = if ($Sede) { $Sede } else { 'nube' }
      if ((Invoke-Vagrant @('ssh', 'huatusco', '-c', "sudo bash /vagrant/tests/carga/ejecutar-carga.sh $destino")) -ne 0) { $ok = $false }
    }
    'simulacro' {
      # Ensayo del simulacro del auditor (Integrante C): destruye un componente, lo reconstruye
      # SOLO con el código y lo valida; mide el tiempo real de recuperación (RTO).
      # -Sede nube (por defecto) | huatusco | cordoba | coatepec
      $s = if ($Sede) { $Sede } else { 'nube' }
      if ($s -eq 'coatepec') {
        # La Parte B trae su propio simulacro (destruye, reconstruye, valida y mide el RTO)
        $null = Completar-SecretosCoatepec
        if ((Invoke-Coatepec 'sede.ps1' @('simulacro')) -ne 0) { $ok = $false }
        break
      }
      Escribe "[NEXO] SIMULACRO: se destruye '$s' ($(Get-Date -Format 'HH:mm:ss'))"
      if ($s -eq 'nube') {
        if ((Invoke-Nube 'sedes\nube\destruir.ps1') -ne 0) { throw 'la destrucción de la nube falló' }
      } elseif ((Invoke-Vagrant @('destroy', '-f', $s)) -ne 0) { throw "vagrant destroy $s falló" }
      Escribe "[NEXO] SIMULACRO: '$s' destruido ($(Get-Date -Format 'HH:mm:ss')). Reconstrucción solo con el código:"
      $rto = [Diagnostics.Stopwatch]::StartNew()
      if ($s -eq 'nube') { Crear-Nube }
      elseif ((Invoke-Vagrant @('up', $s, '--provision')) -ne 0) { throw "vagrant up $s falló" }
      $reconstruccion = $rto.Elapsed
      $pruebas = if ($s -eq 'nube') { 'huatusco' } else { $s }
      $valido = Validar-Sedes @($pruebas)
      $rto.Stop()
      Escribe "[NEXO] RTO MEDIDO '$s': reconstrucción $(Duracion $reconstruccion) · reconstrucción + validación $(Duracion $rto.Elapsed) · pruebas $(if($valido){'OK'}else{'CON FALLAS'})"
      if (-not $valido) { $ok = $false }
    }
  }
} catch { $ok = $false; Escribe "[NEXO] ERROR: $_" }
$sw.Stop()
$fin = "[NEXO] $Accion -> $(if($ok){'OK'}else{'FALLO'}) en $(Duracion $sw.Elapsed)  (log: $Log)"
Escribe $fin
Set-Content -Path $Res -Value $fin -Encoding UTF8
if (-not $ok) { exit 1 }
