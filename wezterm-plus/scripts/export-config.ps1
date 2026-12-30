param(
  [string]$Destination = "",
  [switch]$IncludeHistory
)

$ErrorActionPreference = "Stop"
$userData = Join-Path $env:LOCALAPPDATA "WezTermPlus"
if (-not (Test-Path $userData)) {
  throw "No WezTerm Plus user data found at $userData"
}
if (-not $Destination) {
  $Destination = Join-Path (Get-Location) ("wezterm-plus-config-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
}
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
foreach ($name in @("wezterm.lua", "wezterm.lua.example")) {
  $src = Join-Path $userData $name
  if (Test-Path $src) { Copy-Item $src (Join-Path $Destination $name) -Force }
}
$profile = Join-Path $userData "profile"
if (Test-Path $profile) {
  New-Item -ItemType Directory -Force -Path (Join-Path $Destination "profile") | Out-Null
  foreach ($name in @("clink_settings", "inputrc", ".inputrc")) {
    $src = Join-Path $profile $name
    if (Test-Path $src) { Copy-Item $src (Join-Path $Destination "profile\$name") -Force }
  }
  if ($IncludeHistory) {
    Write-Warning "History export may contain secrets or command arguments. Review the files before sharing."
    Get-ChildItem $profile -Filter "*history*" -ErrorAction SilentlyContinue | ForEach-Object {
      Copy-Item $_.FullName (Join-Path $Destination "profile\$($_.Name)") -Force
    }
  }
}
Write-Host "Exported shared configuration to $Destination"
Write-Host "Git identity, SSH keys, and credentials are not exported."
