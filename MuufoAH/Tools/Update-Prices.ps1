# Downloads the newest Muufo AH prices into the addon's Data.lua. Run by StartMe.bat now and by Windows
# Task Scheduler every 2 minutes. It first asks GitHub which commit the branch "data" is at (a few bytes,
# never cached), and downloads Data.lua only when that commit is new.
$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent $MyInvocation.MyCommand.Path
$addon = Split-Path -Parent $tools
$target = Join-Path $addon 'Data.lua'
$shaFile = Join-Path $tools 'data-commit.txt'
$log = Join-Path $tools 'update.log'
$repo = 'avtobavachka/Muufo-AH'

function Write-Log($text) { "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $text" | Set-Content -Path $log -Encoding UTF8 }

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try {
  $refs = Invoke-WebRequest -Uri "https://github.com/$repo.git/info/refs?service=git-upload-pack" -UseBasicParsing -TimeoutSec 30
  $text = [Text.Encoding]::ASCII.GetString($refs.RawContentStream.ToArray())
  $m = [regex]::Match($text, '([0-9a-f]{40}) refs/heads/data')
  if (-not $m.Success) { Write-Log 'failed: no data branch'; exit 1 }
  $sha = $m.Groups[1].Value
  # unchanged only when the file on disk is a real price file (an update of the addon puts back an empty one)
  $real = (Test-Path $target) -and ((Get-Content $target -TotalCount 1) -match '^MuufoAH_PriceData = \{')
  if ($real -and (Test-Path $shaFile) -and ((Get-Content $shaFile -Raw).Trim() -eq $sha)) { Write-Log 'unchanged'; exit 0 }

  $r = Invoke-WebRequest -Uri "https://raw.githubusercontent.com/$repo/$sha/Data.lua" -UseBasicParsing -TimeoutSec 120
  $bytes = $r.RawContentStream.ToArray()
} catch {
  Write-Log "failed: $($_.Exception.Message)"
  exit 1
}

$head = [Text.Encoding]::UTF8.GetString($bytes, 0, [Math]::Min(40, $bytes.Length))
if (-not $head.StartsWith('MuufoAH_PriceData')) { Write-Log 'failed: the download is not a price file'; exit 1 }

$tmp = "$target.tmp"
[IO.File]::WriteAllBytes($tmp, $bytes)
Move-Item -Path $tmp -Destination $target -Force
Set-Content -Path $shaFile -Value $sha -Encoding ASCII
Write-Log "updated ($($bytes.Length) bytes, $($sha.Substring(0, 8)))"
exit 0
