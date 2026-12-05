param(
  [string]$BundlePath,
  [string]$RedistPath,
  [switch]$Replace,
  [ValidateSet('x64', 'arm64')][string]$Architecture = 'x64'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $BundlePath) {
  $BundlePath = Join-Path $projectRoot "build/windows/$Architecture/runner/Release"
}
$bundle = (Resolve-Path -LiteralPath $BundlePath).Path
$compatibleRoots = @('aonia.exe', 'aonia_updater.exe', 'audioplayers_windows_plugin.dll', 'file_selector_windows_plugin.dll', 'flutter_windows.dll', 'LICENSE', 'THIRD_PARTY_NOTICES.md', 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll', 'native_assets.json')
$linkerExtensions = @('.exp', '.lib', '.pdb')
foreach ($item in Get-ChildItem -LiteralPath $bundle -Force) {
  if (!$item.PSIsContainer -and $item.Extension -in $linkerExtensions) { continue }
  if (($item.PSIsContainer -and $item.Name -ne 'data') -or (!$item.PSIsContainer -and $item.Name -notin $compatibleRoots)) {
    throw "Incompatible with installed Aonia updaters: $($item.Name). Use a clean staging directory and place supporting files under data/."
  }
}
if (-not $RedistPath -and $env:VCToolsRedistDir) {
  $RedistPath = Join-Path $env:VCToolsRedistDir "$Architecture\Microsoft.VC143.CRT"
}
if (-not $RedistPath -and $env:ProgramFiles) {
  $locator = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  if (Test-Path -LiteralPath $locator) {
    $component = if ($Architecture -eq 'arm64') { 'ARM64' } else { 'x86.x64' }
    $found = & $locator -latest -products '*' -requires "Microsoft.VisualStudio.Component.VC.Tools.$component" -find "VC\Redist\MSVC\*\$Architecture\Microsoft.VC143.CRT\vcruntime140.dll" | Select-Object -Last 1
    if ($found) { $RedistPath = Split-Path -Parent $found }
  }
}
$runtime = @('msvcp140.dll', 'vcruntime140.dll')
if ($Architecture -eq 'x64' -or ($RedistPath -and (Test-Path -LiteralPath (Join-Path $RedistPath 'vcruntime140_1.dll')))) {
  $runtime += 'vcruntime140_1.dll'
}
foreach ($dll in $runtime) {
  if (-not (Test-Path -LiteralPath (Join-Path $bundle $dll))) {
    if (-not $RedistPath) { throw "Missing $dll. Specify -RedistPath with the Visual C++ $Architecture CRT redistributable directory." }
    Copy-Item -LiteralPath (Join-Path $RedistPath $dll) -Destination $bundle
  }
}
foreach ($required in @('aonia.exe', 'aonia_updater.exe', 'flutter_windows.dll', 'data/app.so', 'data/flutter_assets', 'data/licenses/WebView2/LICENSE.txt', 'data/licenses/WebView2/NOTICE.txt')) {
  if (-not (Test-Path -LiteralPath (Join-Path $bundle $required))) {
    throw "Windows build is missing $required in $bundle"
  }
}
$machine = if ($Architecture -eq 'arm64') { 0xaa64 } else { 0x8664 }
foreach ($binary in Get-ChildItem -LiteralPath $bundle -File | Where-Object Extension -in '.dll', '.exe') {
  $reader = [IO.BinaryReader]::new($binary.OpenRead())
  try {
    if ($reader.ReadUInt16() -ne 0x5a4d) { throw "Invalid executable: $($binary.Name)" }
    $reader.BaseStream.Position = 0x3c
    $reader.BaseStream.Position = $reader.ReadUInt32()
    if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne $machine) {
      throw "Incorrect executable architecture (expected $Architecture): $($binary.Name)"
    }
  } finally { $reader.Dispose() }
}

$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*(\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?)(?:\+[A-Za-z0-9.-]+)?\s*$' | Select-Object -First 1
if (-not $versionLine) { throw 'Missing app version in pubspec.yaml' }
$version = $versionLine.Matches[0].Groups[1].Value
$outputDirectory = Join-Path $projectRoot "build/releases/$version"
$archive = Join-Path $outputDirectory "Aonia-Windows-$Architecture.zip"
[IO.Directory]::CreateDirectory($outputDirectory) | Out-Null
if ((Test-Path -LiteralPath $archive) -and !$Replace) { throw "Archive already exists: $archive. Use -Replace to rebuild this local package." }

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$temporaryArchive = Join-Path $outputDirectory ([guid]::NewGuid().ToString('N') + '.tmp')
try {
  $zip = [IO.Compression.ZipFile]::Open($temporaryArchive, [IO.Compression.ZipArchiveMode]::Create)
  try {
    $bundlePrefix = $bundle.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $entryNames = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $bundle -Recurse -File) {
      if ($file.DirectoryName -eq $bundle -and $file.Extension -in $linkerExtensions) { continue }
      $entryName = $file.FullName.Substring($bundlePrefix.Length).Replace('\', '/')
      [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.FullName, $entryName) | Out-Null
      $entryNames.Add($entryName) | Out-Null
    }
    foreach ($notice in @('LICENSE', 'THIRD_PARTY_NOTICES.md')) {
      if (-not $entryNames.Contains($notice)) {
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $projectRoot $notice), $notice) | Out-Null
      }
    }
  } finally {
    $zip.Dispose()
  }
  if ($Replace -and (Test-Path -LiteralPath $archive)) {
    [IO.File]::Replace($temporaryArchive, $archive, [NullString]::Value)
  } else {
    [IO.File]::Move($temporaryArchive, $archive)
  }
  Get-Item -LiteralPath $archive
} finally {
  if (Test-Path -LiteralPath $temporaryArchive) { Remove-Item -LiteralPath $temporaryArchive }
}
