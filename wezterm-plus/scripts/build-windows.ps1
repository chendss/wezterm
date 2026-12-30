param(
  [switch]$Offline,
  [switch]$SkipInstaller,
  [switch]$RequireInstaller,
  [string]$OutDir = "",
  [switch]$Version
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

if ($Version) {
  Get-Content (Join-Path $Root "version.json")
  exit 0
}

function Find-Python {
  foreach ($name in @("python", "python3")) {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
  }
  throw "Python 3 is required to build WezTerm Plus."
}

function Find-ISCC {
  $candidates = @(
    "${env:ProgramFiles}\Inno Setup 7\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe",
    "${env:ProgramFiles}\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    (Join-Path $Root "cache\tools\InnoSetup\ISCC.exe")
  )
  foreach ($c in $candidates) {
    if ($c -and (Test-Path $c)) { return $c }
  }
  return $null
}

$python = Find-Python
$distVersion = (Get-Content (Join-Path $Root "version.json") -Raw | ConvertFrom-Json).version
if (-not $OutDir) { $OutDir = Join-Path $Root "dist" }
$build = Join-Path $Root "build\windows"
$stageInstall = Join-Path $build "stage"
$stagePortable = Join-Path $build "portable"
New-Item -ItemType Directory -Force -Path $OutDir, $build | Out-Null

$resolveArgs = @((Join-Path $Root "scripts\resolve-dependencies.py"), "--os", "windows", "--arch", "x86_64")
if ($Offline) { $resolveArgs += "--offline" }
& $python @resolveArgs
if ($LASTEXITCODE -ne 0) { throw "dependency resolve failed: $LASTEXITCODE" }

& $python (Join-Path $Root "scripts\assemble-windows.py") --stage $stageInstall
if ($LASTEXITCODE -ne 0) { throw "install staging failed: $LASTEXITCODE" }
& $python (Join-Path $Root "scripts\assemble-windows.py") --stage $stagePortable --portable
if ($LASTEXITCODE -ne 0) { throw "portable staging failed: $LASTEXITCODE" }

& $python (Join-Path $Root "scripts\verify-artifacts.py") --windows-dir $stageInstall
if ($LASTEXITCODE -ne 0) { throw "install stage verification failed" }
& $python (Join-Path $Root "scripts\verify-artifacts.py") --windows-dir $stagePortable
if ($LASTEXITCODE -ne 0) { throw "portable stage verification failed" }

$zipName = "WezTermPlus-v$distVersion-windows-x64-portable.zip"
$zipPath = Join-Path $OutDir $zipName
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($stagePortable, $zipPath)
Write-Host "created $zipPath"

$setupPath = $null
if (-not $SkipInstaller) {
  $iscc = Find-ISCC
  if (-not $iscc) {
    if ($RequireInstaller) { throw "Inno Setup compiler (ISCC.exe) was not found." }
    Write-Warning "Inno Setup compiler (ISCC.exe) was not found. Portable ZIP was built; setup EXE was skipped."
  } else {
    $env:WEZTERM_PLUS_VERSION = $distVersion
    $env:WEZTERM_PLUS_STAGING = $stageInstall
    $env:WEZTERM_PLUS_DIST = $OutDir
    & $iscc (Join-Path $Root "installer\windows.iss")
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup compile failed" }
    $setupPath = Join-Path $OutDir "WezTermPlus-v$distVersion-windows-x64-setup.exe"
  }
}

$hashFiles = @()
if (Test-Path $zipPath) { $hashFiles += Get-Item $zipPath }
if ($setupPath -and (Test-Path $setupPath)) { $hashFiles += Get-Item $setupPath }
$sums = Join-Path $OutDir "SHA256SUMS-windows-x64.txt"
$hashFiles | ForEach-Object {
  $h = Get-FileHash $_.FullName -Algorithm SHA256
  "{0}  {1}" -f $h.Hash.ToLower(), $_.Name
} | Set-Content -Encoding ascii $sums
Copy-Item (Join-Path $stageInstall "manifest.json") (Join-Path $OutDir "manifest-windows-x64.json") -Force
Write-Host "Windows build complete. Artifacts in $OutDir"
