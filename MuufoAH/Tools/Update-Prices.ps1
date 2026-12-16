# Downloads the newest Muufo AH prices into the addon's Data.lua. Run by StartMe.bat now and by
# Windows Task Scheduler every 15 minutes; it downloads only when the prices changed.
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $MyInvocation.MyCommand.Path
$addon = Split-Path -Parent $tools
$target = Join-Path $addon 'Data.lua'
$etagFile = Join-Path $tools 'etag.txt'
$log = Join-Path $tools 'update.log'
$url = 'https://raw.githubusercontent.com/avtobavachka/muufo-ah/data/Data.lua'

function Write-Log($text) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $text" | Set-Content -Path $log -Encoding UTF8 }

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$headers = @{}
if ((Test-Path $etagFile) -and (Test-Path $target)) { $headers['If-None-Match'] = (Get-Content $etagFile -Raw).Trim() }

try {
  $r = Invoke-WebRequest -Uri $url -Headers $headers -UseBasicParsing -TimeoutSec 120
} catch {
  $resp = $_.Exception.Response
  if ($resp -and [int]$resp.StatusCode -eq 304) { Write-Log 'unchanged'; exit 0 }
  Write-Log "failed: $($_.Exception.Message)"
  exit 1
}

$bytes = $r.RawContentStream.ToArray()
$head = [Text.Encoding]::UTF8.GetString($bytes, 0, [Math]::Min(40, $bytes.Length))
if (-not $head.StartsWith('MuufoAH_PriceData')) { Write-Log 'failed: the download is not a price file'; exit 1 }

$tmp = "$target.tmp"
[IO.File]::WriteAllBytes($tmp, $bytes)
Move-Item -Path $tmp -Destination $target -Force
if ($r.Headers['ETag']) { Set-Content -Path $etagFile -Value $r.Headers['ETag'] -Encoding ASCII }
Write-Log "updated ($($bytes.Length) bytes)"
exit 0
