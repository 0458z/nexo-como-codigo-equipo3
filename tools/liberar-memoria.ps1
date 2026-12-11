# Cierra programas que no se usan en el laboratorio para liberar RAM (pedido por el usuario).
$out = Join-Path $PSScriptRoot 'liberar-memoria.txt'
& {
  "Libre antes (MB): " + [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)
  foreach ($p in 'msedge','copilotapp','Docker Desktop','com.docker.backend','com.docker.build') {
    $l = Get-Process -Name $p -ErrorAction SilentlyContinue
    if ($l) { $l | Stop-Process -Force -ErrorAction SilentlyContinue; "Cerrado: $p ($($l.Count))" }
  }
  Start-Sleep 3
  try { wsl.exe --terminate docker-desktop 2>&1 | Out-String } catch {}
  Start-Sleep 5
  "Libre despues (MB): " + [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)
} *>&1 | Out-File -Encoding utf8 $out
