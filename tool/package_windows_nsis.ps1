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

$makensis = Get-Command makensis.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
if (-not $makensis) {
  foreach ($candidate in @(
    'C:\Program Files (x86)\NSIS\makensis.exe',
    'C:\Program Files\NSIS\makensis.exe'
  )) {
    if (Test-Path -LiteralPath $candidate) {
      $makensis = $candidate
      break
    }
  }
}
if (-not $makensis) {
  throw 'NSIS (makensis.exe) not found. Install NSIS or add makensis.exe to PATH.'
}

$outputDirectory = Join-Path $projectRoot "build/releases/$version"
$installer = Join-Path $outputDirectory "Aonia-Windows-$Architecture-Setup.exe"
if ((Test-Path -LiteralPath $installer) -and !$Replace) {
  throw "Installer already exists: $installer. Use -Replace to rebuild."
}

$stageDir = Join-Path ([IO.Path]::GetTempPath()) ("aonia-nsis-" + [guid]::NewGuid().ToString('N'))
try {
  [IO.Directory]::CreateDirectory($stageDir) | Out-Null
  Expand-Archive -LiteralPath $archive.FullName -DestinationPath $stageDir -Force

  $nsiScript = Join-Path $projectRoot 'windows/installer/aonia.nsi'
  $iconPath = Join-Path $projectRoot 'windows/runner/resources/app_icon.ico'
  $licensePath = Join-Path $projectRoot 'LICENSE'

  & $makensis `
    /INPUTCHARSET UTF8 `
    "/DAPP_VERSION=$version" `
    "/DAPP_ARCH=$Architecture" `
    "/DSTAGE_DIR=$stageDir" `
    "/DICON_PATH=$iconPath" `
    "/DLICENSE_PATH=$licensePath" `
    "/DOUT_FILE=$installer" `
    $nsiScript
  if ($LASTEXITCODE -ne 0) {
    throw "makensis failed with exit code $LASTEXITCODE"
  }
  Get-Item -LiteralPath $installer
} finally {
  if (Test-Path -LiteralPath $stageDir) {
    Remove-Item -LiteralPath $stageDir -Recurse -Force
  }
}
