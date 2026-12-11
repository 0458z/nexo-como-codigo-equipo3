$out = Join-Path $PSScriptRoot 'memoria.txt'
& {
 Get-Process | Group-Object ProcessName | ForEach-Object { [pscustomobject]@{Proceso=$_.Name; MB=[int](($_.Group | Measure-Object WorkingSet64 -Sum).Sum/1MB); N=$_.Count} } | Sort-Object MB -Descending | Select-Object -First 15 | Format-Table -Auto | Out-String
 try { Get-VM | Select Name,State,MemoryAssigned | Format-Table -Auto | Out-String } catch { "Get-VM no disponible" }
 (Get-CimInstance Win32_OperatingSystem | Select FreePhysicalMemory,TotalVisibleMemorySize | Out-String)
} *>&1 | Out-File -Encoding utf8 $out
