# Diagnostico del equipo anfitrion (solo lectura)
$out = Join-Path $PSScriptRoot "diag-host.txt"
& {
  "== OS =="; (Get-CimInstance Win32_OperatingSystem | Select Caption,Version,TotalVisibleMemorySize,FreePhysicalMemory | Format-List | Out-String)
  "== CPU =="; (Get-CimInstance Win32_Processor | Select Name,NumberOfLogicalProcessors | Format-List | Out-String)
  "== Disco C =="; (Get-PSDrive C | Format-List | Out-String)
  "== Vagrant =="; try { vagrant --version } catch { "vagrant no encontrado" }
  "== Plugins =="; try { vagrant plugin list } catch {}
  "== Boxes =="; try { vagrant box list } catch {}
  "== Vagrant global-status =="; try { vagrant global-status --prune } catch {}
  $vbm = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
  "== VBox =="; if (Test-Path $vbm) { & $vbm --version; "-- VMs --"; & $vbm list vms; "-- running --"; & $vbm list runningvms; "-- bridgedifs --"; & $vbm list bridgedifs | Select-String "^Name:|^Status:|^IPAddress:|^MediumType:" } else { "VBoxManage no encontrado" }
  "== Adaptadores activos =="; (Get-NetAdapter | ? Status -eq Up | Select Name,InterfaceDescription,Status | Format-Table -Auto | Out-String)
  "== IPs =="; (Get-NetIPAddress -AddressFamily IPv4 | Select InterfaceAlias,IPAddress,PrefixLength | Format-Table -Auto | Out-String)
  "== git =="; try { git --version } catch { "git no encontrado" }
  "== Hyper-V =="; try { (Get-CimInstance Win32_ComputerSystem).HypervisorPresent } catch {}
} *>&1 | Out-File -Encoding utf8 $out
"FIN" | Out-File -Append -Encoding utf8 $out
