$out = Join-Path $PSScriptRoot 'disco.txt'
& {
 Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object { "{0} libre={1:N1} GB de {2:N1} GB" -f $_.DeviceID, ($_.FreeSpace/1GB), ($_.Size/1GB) }
 "RAM libre MB: " + [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory/1024)
 Get-CimInstance Win32_PageFileUsage | ForEach-Object { "Paginacion: $($_.Name) uso=$($_.CurrentUsage) MB de $($_.AllocatedBaseSize) MB" }
 Get-ChildItem "$env:USERPROFILE\VirtualBox VMs\NEXO\NEXO-XAL-IDM01" -ErrorAction SilentlyContinue | Select Name,@{n='MB';e={[int]($_.Length/1MB)}} | Format-Table -Auto | Out-String
} *>&1 | Out-File -Encoding utf8 $out
