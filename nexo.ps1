<#
  NEXO como Código - PUNTO DE ENTRADA ÚNICO (Windows / PowerShell)
  Uso:
    .\nexo.ps1 up            # crea y configura todo desde cero
    .\nexo.ps1 destroy       # destruye todas las VM (y la nube, si existe)
    .\nexo.ps1 provision     # reaplica la configuración (corrige deriva)
    .\nexo.ps1 reiniciar     # reinicia la(s) VM y reaplica la configuración
    .\nexo.ps1 validar       # pruebas de aceptación
    .\nexo.ps1 idempotencia  # 2a ejecución: debe reportar changed=0
    .\nexo.ps1 asbuilt       # genera docs/as-built/<sede>-generado.md desde la VM real
    .\nexo.ps1 estado
  Opcional: -Sede xalapa   (solo una sede)
#>
param(
  [ValidateSet('up','destroy','provision','reiniciar','validar','idempotencia','asbuilt','estado')]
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
      if ((Invoke-Vagrant (@('up') + (Sedes) + @('--provision'))) -ne 0) { throw 'vagrant up falló' }
    }
    'provision' {
      if ((Invoke-Vagrant (@('provision') + (Sedes))) -ne 0) { throw 'vagrant provision falló' }
    }
    'reiniciar' {
      if ((Invoke-Vagrant (@('reload') + (Sedes) + @('--provision'))) -ne 0) { throw 'vagrant reload falló' }
    }
    'idempotencia' {
      if ((Invoke-Vagrant (@('provision') + (Sedes) + @('--provision-with','ansible'))) -ne 0) { throw 'provision falló' }
      $recap = Select-String -Path $Log -Pattern 'changed=(\d+)' | Select-Object -Last 1
      if ($recap -and $recap.Matches[0].Groups[1].Value -eq '0') { Escribe '[NEXO] IDEMPOTENCIA OK: changed=0' }
      else { Escribe "[NEXO] IDEMPOTENCIA FALLA: $($recap.Line)"; $ok = $false }
    }
    'validar' {
      $s = if ($Sede) { $Sede } else { 'xalapa' }
      if ((Invoke-Vagrant @('ssh', $s, '-c', "sudo bash /vagrant/tests/validar-$s.sh")) -ne 0) { $ok = $false }
    }
    'asbuilt' {
      $s = if ($Sede) { $Sede } else { 'xalapa' }
      if ((Invoke-Vagrant @('ssh', $s, '-c', "sudo bash /vagrant/tests/asbuilt-$s.sh")) -ne 0) { $ok = $false }
    }
    'destroy' {
      if (Test-Path 'sedes\nube\destruir.ps1') { & 'sedes\nube\destruir.ps1' }   # Integrante C
      if ((Invoke-Vagrant (@('destroy','-f') + (Sedes))) -ne 0) { throw 'vagrant destroy falló' }
    }
    'estado' { Invoke-Vagrant @('status') | Out-Null }
  }
} catch { $ok = $false; Escribe "[NEXO] ERROR: $_" }
$sw.Stop()
$fin = "[NEXO] $Accion -> $(if($ok){'OK'}else{'FALLO'}) en $([int]$sw.Elapsed.TotalMinutes) min $($sw.Elapsed.Seconds) s  (log: $Log)"
Escribe $fin
Set-Content -Path $Res -Value $fin -Encoding UTF8
if (-not $ok) { exit 1 }
