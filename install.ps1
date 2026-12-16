# Muufo AH installer. Run in PowerShell:
#   irm https://raw.githubusercontent.com/avtobavachka/Muufo-AH/main/install.ps1 | iex
# It finds WoW Forever, puts the addon in Interface\AddOns\MuufoAH, downloads the prices and sets up the
# price updates every 2 minutes. Run it again to update the addon.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Find-Forever {
  $candidates = @()
  foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft',
                   'HKLM:\SOFTWARE\Blizzard Entertainment\World of Warcraft') {
    try {
      $p = (Get-ItemProperty -Path $key -ErrorAction Stop).InstallPath
      if ($p) { $candidates += (Join-Path (Split-Path ($p.TrimEnd('\')) -Parent) '_forever_') ; $candidates += (Join-Path $p '_forever_') }
    } catch {}
  }
  foreach ($drive in (Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Root })) {
    $candidates += Join-Path $drive 'World of Warcraft\_forever_'
    $candidates += Join-Path $drive 'Games\World of Warcraft\_forever_'
    $candidates += Join-Path $drive 'Program Files (x86)\World of Warcraft\_forever_'
    $candidates += Join-Path $drive 'Program Files\World of Warcraft\_forever_'
    $candidates += Join-Path $drive 'Blizzard\World of Warcraft\_forever_'
  }
  foreach ($c in $candidates) { if (Test-Path (Join-Path $c 'Interface')) { return $c } }
  foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
  return $null
}

Write-Host ''
Write-Host 'Muufo AH: installing...' -ForegroundColor Yellow
$forever = Find-Forever
if (-not $forever) {
  Write-Host 'WoW Forever was not found in the usual places.'
  $forever = Read-Host 'Paste the path of your _forever_ folder (for example C:\Games\World of Warcraft\_forever_)'
  $forever = $forever.Trim('"', ' ')
  if (-not (Test-Path $forever)) { Write-Host 'That folder does not exist. Nothing was changed.' -ForegroundColor Red; return }
}
$addons = Join-Path $forever 'Interface\AddOns'
New-Item -ItemType Directory -Force -Path $addons | Out-Null
Write-Host "Found WoW Forever: $forever"

$tmp = Join-Path $env:TEMP ('muufoah-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
  $zip = Join-Path $tmp 'MuufoAH.zip'
  Write-Host 'Downloading the addon...'
  Invoke-WebRequest -Uri 'https://github.com/avtobavachka/Muufo-AH/releases/download/latest/MuufoAH.zip' -OutFile $zip -UseBasicParsing
  Expand-Archive -Path $zip -DestinationPath $tmp -Force
  $target = Join-Path $addons 'MuufoAH'
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  Copy-Item -Path (Join-Path $tmp 'MuufoAH\*') -Destination $target -Recurse -Force
  Get-ChildItem -Path $target -Recurse | Unblock-File -ErrorAction SilentlyContinue
} finally {
  Remove-Item -Path $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

$tools = Join-Path $target 'Tools'
Write-Host 'Setting up the price updates (every 2 minutes)...'
$action = "wscript.exe `"$tools\run-hidden.vbs`""
& schtasks.exe /Create /F /SC MINUTE /MO 2 /TN 'Muufo AH prices' /TR $action | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Host 'Could not create the update task. Run PowerShell as administrator and try again.' -ForegroundColor Red; return }

Write-Host 'Downloading the prices...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tools 'Update-Prices.ps1')
if ($LASTEXITCODE -ne 0) { Write-Host 'The prices could not be downloaded now; they will come with the next update.' -ForegroundColor Yellow }

Write-Host ''
Write-Host 'Done. Muufo AH is installed in:' -ForegroundColor Green
Write-Host "  $target"
Write-Host 'Start the game (or exit it fully and start it again), and tick Muufo AH under AddOns on the character screen.'
Write-Host 'In the game: /muuopt for the options, /muucraft for Best crafts.'
