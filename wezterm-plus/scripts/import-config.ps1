param(
  [Parameter(Mandatory = $true)][string]$Source
)

$ErrorActionPreference = "Stop"
if (-not (Test-Path $Source)) { throw "Import source not found: $Source" }
$userData = Join-Path $env:LOCALAPPDATA "WezTermPlus"
$profile = Join-Path $userData "profile"
New-Item -ItemType Directory -Force -Path $userData, $profile | Out-Null

$lua = Join-Path $Source "wezterm.lua"
if (Test-Path $lua) {
  Copy-Item $lua (Join-Path $userData "wezterm.lua") -Force
}
foreach ($name in @("clink_settings", "inputrc", ".inputrc")) {
  $src = Join-Path $Source "profile\$name"
  if (Test-Path $src) {
    Copy-Item $src (Join-Path $profile $name) -Force
  }
}
$inputrc = Join-Path $profile "inputrc"
$dotInputrc = Join-Path $profile ".inputrc"
if ((Test-Path $inputrc) -and -not (Test-Path $dotInputrc)) {
  Copy-Item $inputrc $dotInputrc -Force
}
Write-Host "Imported configuration into $userData"
Write-Host "Existing command history was left unchanged unless you copied history files yourself."
