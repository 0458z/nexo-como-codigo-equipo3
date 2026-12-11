$out = Join-Path $PSScriptRoot 'buscar-box.txt'
$r = foreach ($b in 'bento/debian-13','bento/debian-13.2','bento/debian-13.1','bento/debian-13.0','debian/trixie64','boxomatic/debian-13','generic/debian13','alvistack/debian-13') {
  "== $b"
  try {
    $d = Invoke-RestMethod "https://vagrantcloud.com/api/v2/vagrant/$b" -TimeoutSec 30
    $d.versions | Select-Object -First 2 | ForEach-Object { "  $($_.version): " + (($_.providers | ForEach-Object { "$($_.name)/$($_.architecture)" }) -join ', ') }
  } catch { "  error: $($_.Exception.Message)" }
}
$r | Out-File -Encoding utf8 $out
