param(
  [string]$BundlePath,
  [string]$RedistPath,
  [switch]$Replace,
  [ValidateSet('x64', 'arm64')][string]$Architecture = 'x64'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot

# Ensure the verified Windows ZIP exists (stages VC++ CRT DLLs & checks arch/integrity).
$zipArgs = @{ Architecture = $Architecture }
if ($BundlePath) { $zipArgs.BundlePath = $BundlePath }
if ($RedistPath) { $zipArgs.RedistPath = $RedistPath }
if ($Replace) { $zipArgs.Replace = $true }
$archive = & (Join-Path $PSScriptRoot 'package_windows.ps1') @zipArgs

$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*(\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?)(?:\+[A-Za-z0-9.-]+)?\s*$' | Select-Object -First 1
if (-not $versionLine) { throw 'Missing app version in pubspec.yaml' }
$version = $versionLine.Matches[0].Groups[1].Value

$iscc = Get-Command iscc.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
if (-not $iscc) {
  foreach ($candidate in @(
    'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
    'C:\Program Files\Inno Setup 6\ISCC.exe',
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
  )) {
    if ($candidate -and (Test-Path -LiteralPath $candidate)) {
      $iscc = $candidate
      break
    }
  }
}
if (-not $iscc) {
  throw 'Inno Setup 6 (ISCC.exe) not found. Install Inno Setup 6 or add ISCC.exe to PATH.'
}

$outputDirectory = Join-Path $projectRoot "build/releases/$version"
$baseName = "Aonia-Windows-$Architecture-Setup"
$installer = Join-Path $outputDirectory "$baseName.exe"
if ((Test-Path -LiteralPath $installer) -and !$Replace) {
  throw "Installer already exists: $installer. Use -Replace to rebuild."
}

$innoDir = Split-Path -Parent $iscc
$chineseIsl = $null
foreach ($langCandidate in @(
  (Join-Path $innoDir 'Languages\ChineseSimplified.isl'),
  (Join-Path $innoDir 'Languages\ChineseSimp.isl')
)) {
  if (Test-Path -LiteralPath $langCandidate) {
    $chineseIsl = $langCandidate
    break
  }
}

$stageDir = Join-Path ([IO.Path]::GetTempPath()) ("aonia-inno-" + [guid]::NewGuid().ToString('N'))
try {
  [IO.Directory]::CreateDirectory($stageDir) | Out-Null
  Expand-Archive -LiteralPath $archive.FullName -DestinationPath $stageDir -Force

  $issScript = Join-Path $projectRoot 'windows/installer/aonia.iss'
  $iconPath = Join-Path $projectRoot 'windows/runner/resources/app_icon.ico'
  $licensePath = Join-Path $projectRoot 'LICENSE'

  $args = @(
    "/DAppVersion=$version",
    "/DAppArch=$Architecture",
    "/DStageDir=$stageDir",
    "/DIconPath=$iconPath",
    "/DLicensePath=$licensePath",
    "/DOutDir=$outputDirectory",
    "/DOutBaseName=$baseName"
  )
  if ($chineseIsl) {
    $args += "/DChineseIsl=$chineseIsl"
  }
  $args += $issScript

  & $iscc @args
  if ($LASTEXITCODE -ne 0) {
    throw "ISCC failed with exit code $LASTEXITCODE"
  }
  Get-Item -LiteralPath $installer
} finally {
  if (Test-Path -LiteralPath $stageDir) {
    Remove-Item -LiteralPath $stageDir -Recurse -Force
  }
}
