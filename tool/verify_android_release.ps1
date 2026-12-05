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
if ($Abi) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($package)
    try {
        foreach ($library in @('libapp.so', 'libflutter.so')) {
            $actual = @($zip.Entries | Where-Object Name -eq $library | ForEach-Object {
                if ($_.FullName -notmatch '^lib/([^/]+)/[^/]+$') { throw "Unexpected APK library path: $($_.FullName)" }
                $Matches[1]
            })
            if ((($actual | Sort-Object) -join ',') -ne (($Abi | Sort-Object) -join ',')) {
                throw "Unexpected APK ABIs for ${library}: $($actual -join ', ')"
            }
        }
    } finally { $zip.Dispose() }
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
