param(
    [Parameter(Mandatory)][string]$Apk,
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [switch]$DesignPreview,
    [ValidateSet('arm64-v8a', 'armeabi-v7a', 'x86_64')][string[]]$Abi
)
$ErrorActionPreference = 'Stop'
if (!$AndroidSdk) { $AndroidSdk = Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
$expectedApplicationId = if ($DesignPreview) { 'com.aonia.aonia.designpreview' } else { 'com.aonia.aonia' }
$tools = Get-ChildItem -Directory -LiteralPath (Join-Path $AndroidSdk 'build-tools') |
    Where-Object Name -match '^\d+\.\d+\.\d+$' | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$tools) { throw 'Android SDK Build Tools required.' }
$package = (Resolve-Path -LiteralPath $Apk).Path
$pubspec = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../pubspec.yaml')
$version = [regex]::Match($pubspec, '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$')
$badging = & (Join-Path $tools.FullName 'aapt.exe') dump badging $package
$identity = $badging | Select-String '^package:'
if ($LASTEXITCODE -or !$version.Success -or !$identity -or !$identity.Line.Contains("name='$expectedApplicationId'") -or !$identity.Line.Contains("versionName='$($version.Groups[1].Value)'") -or !$identity.Line.Contains("versionCode='$($version.Groups[2].Value)'")) { throw 'Incorrect Android package or version.' }
# Check class definitions in the final DEX. A name in the string table can
# survive even when the generated registrant was omitted during packaging.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($package)
$work = Join-Path ([IO.Path]::GetTempPath()) ('aonia-dex-' + [guid]::NewGuid().ToString('N'))
try {
    $engineAbis = @($zip.Entries | Where-Object Name -eq 'libflutter.so' | ForEach-Object {
        if ($_.FullName -notmatch '^lib/([^/]+)/libflutter\.so$') { throw 'Invalid Flutter library path.' }
        $Matches[1]
    })
    if (!$engineAbis) { throw 'APK contains no Flutter engine.' }
    if ($Abi -and (($engineAbis | Sort-Object) -join ',') -ne (($Abi | Sort-Object) -join ',')) {
        throw "Unexpected Flutter ABIs: $($engineAbis -join ', ')"
    }
    foreach ($arch in $engineAbis) {
        foreach ($library in 'libapp.so', 'libflutter.so', 'libdartjni.so', 'libaonia_fx.so') {
            $entry = $zip.GetEntry("lib/$arch/$library")
            if (!$entry -or !$entry.Length) { throw "Missing $arch/$library" }
        }
    }

    [IO.Directory]::CreateDirectory($work) | Out-Null
    $registrant = 'Lio/flutter/plugins/GeneratedPluginRegistrant;'
    $plugins = @('Lcom/github/dart_lang/jni/JniPlugin;', 'Lcom/github/dart_lang/jni_flutter/JniFlutterPlugin;')
    $defined = @{}
    $registered = @{}
    foreach ($dex in $zip.Entries | Where-Object FullName -match '^classes\d*\.dex$') {
        $inputDex = Join-Path $work $dex.Name
        $dump = Join-Path $work 'classes.txt'
        [IO.Compression.ZipFileExtensions]::ExtractToFile($dex, $inputDex)
        & (Join-Path $tools.FullName 'dexdump.exe') -d $inputDex > $dump
        if ($LASTEXITCODE) { throw "Cannot inspect $($dex.Name)" }
        $inRegistrant = $false
        foreach ($line in [IO.File]::ReadLines($dump)) {
            if ($line.StartsWith('  Class descriptor')) {
                $class = $line.Split("'")[1]
                $defined[$class] = $true
                $inRegistrant = $class -eq $registrant
            } elseif ($inRegistrant -and $line.Contains('new-instance ')) {
                foreach ($plugin in $plugins) {
                    if ($line.Contains($plugin)) { $registered[$plugin] = $true }
                }
            }
        }
    }
    if (!$defined[$registrant]) { throw 'Missing Flutter GeneratedPluginRegistrant in APK.' }
    foreach ($plugin in $plugins) {
        if (!$defined[$plugin] -or !$registered[$plugin]) { throw "Missing Android plugin registration: $plugin" }
    }
} finally {
    $zip.Dispose()
    if (Test-Path -LiteralPath $work) {
        Get-ChildItem -LiteralPath $work -File | Remove-Item
        Remove-Item -LiteralPath $work
    }
}
$report = & (Join-Path $tools.FullName 'apksigner.bat') verify --verbose --print-certs $package
if ($LASTEXITCODE) { throw 'APK signature verification failed.' }
foreach ($check in @(@('v1',23), @('v2',24), @('v3',28))) {
    $scheme, $sdk = $check
    $verification = & (Join-Path $tools.FullName 'apksigner.bat') verify --min-sdk-version $sdk --max-sdk-version $sdk --verbose $package
    if ($LASTEXITCODE -or !($verification -match "^Verified using $scheme scheme .*: true$")) { throw "Missing $scheme signature." }
}
$fingerprint = 'b56ea14b4f07b9f31e51f26a2530d7feb84db68266d48d221418b3acd6c49c05'
if ($report -notcontains 'Number of signers: 1' -or $report -notcontains "Signer #1 certificate SHA-256 digest: $fingerprint") { throw 'Not signed with the existing Aonia release key.' }
"Verified Aonia $($version.Groups[1].Value)+$($version.Groups[2].Value): v1/v2/v3, original release certificate."
Get-FileHash -LiteralPath $package -Algorithm SHA256
