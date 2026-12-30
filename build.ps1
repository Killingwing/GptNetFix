<#
Build GptNetFix on Windows.

Requirements:
  - Windows PowerShell 5.1+
  - .NET Framework 4.x C# compiler (csc.exe, comes with Windows)
  - Inno Setup 6 (ISCC.exe; default install path is auto-detected)

Outputs:
  build\app\GptNetFix.exe
  dist\GptNetFix-Setup-<version>.exe
  release\GptNetFix-Setup-<version>.exe
  release\SHA256SUMS.txt
#>
param(
    [string]$InnoSetupPath = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$src = Join-Path $root 'src\GptNetFix.cs'
$ico = Join-Path $root 'assets\GptNetFix.ico'
$appDir = Join-Path $root 'build\app'
$exeOut = Join-Path $appDir 'GptNetFix.exe'
$iss = Join-Path $root 'installer\GptNetFix.iss'

$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc)) {
    $csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
}
if (-not (Test-Path -LiteralPath $csc)) { throw 'csc.exe (.NET Framework 4.x) not found.' }
if (-not (Test-Path -LiteralPath $src)) { throw "Source not found: $src" }
if (-not (Test-Path -LiteralPath $ico)) { throw "Icon not found: $ico" }

$isccCandidates = @()
if ($InnoSetupPath) { $isccCandidates += $InnoSetupPath }
$isccCandidates += (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe')
$isccCandidates += (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
$iscc = $isccCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
if (-not $iscc) { throw 'ISCC.exe (Inno Setup 6) not found. Install Inno Setup 6 or pass -InnoSetupPath.' }

$issText = Get-Content -LiteralPath $iss -Raw -Encoding UTF8
if ($issText -notmatch '#define MyAppVersion "([^"]+)"') { throw 'Cannot read MyAppVersion from installer\GptNetFix.iss.' }
$version = $Matches[1]

New-Item -ItemType Directory -Force -Path $appDir | Out-Null
Remove-Item -LiteralPath $exeOut -Force -ErrorAction SilentlyContinue
Write-Host "Compiling GptNetFix.exe (v$version)..."
$cscArgs = @(
    '/nologo', '/target:winexe', '/optimize+', '/platform:x64',
    "/win32icon:$ico",
    "/resource:$ico,GptNetFix.assets.logo",
    '/r:System.Windows.Forms.dll',
    '/r:System.Drawing.dll',
    '/r:System.Management.dll',
    "/out:$exeOut",
    $src
)
& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "csc.exe failed with exit code $LASTEXITCODE" }

# Launcher for the hidden elevated on-demand UI task.
$launchVbs = @'
Option Explicit
Dim sh
Set sh = CreateObject("WScript.Shell")
sh.Run "schtasks.exe /Run /TN ""GptNetFixUI""", 0, False
'@
[IO.File]::WriteAllText((Join-Path $appDir 'launch.vbs'), $launchVbs, [Text.Encoding]::ASCII)

Write-Host 'Compiling installer with Inno Setup...'
$buildDir = Join-Path $root 'build'
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
& $iscc $iss | Tee-Object -FilePath (Join-Path $buildDir "iscc-$version.log") | Out-Host
if ($LASTEXITCODE -ne 0) { throw "ISCC.exe failed with exit code $LASTEXITCODE" }

$setup = Join-Path $root "dist\GptNetFix-Setup-$version.exe"
if (-not (Test-Path -LiteralPath $setup)) { throw "Installer output missing: $setup" }
$releaseDir = Join-Path $root 'release'
New-Item -ItemType Directory -Force -Path $releaseDir | Out-Null
$releaseExe = Join-Path $releaseDir "GptNetFix-Setup-$version.exe"
Copy-Item -LiteralPath $setup -Destination $releaseExe -Force
$hash = (Get-FileHash -LiteralPath $releaseExe -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  GptNetFix-Setup-$version.exe" | Set-Content -LiteralPath (Join-Path $releaseDir 'SHA256SUMS.txt') -Encoding ASCII
Write-Host "Release installer: $releaseExe"
Write-Host "SHA-256: $hash"

