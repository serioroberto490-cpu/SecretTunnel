param(
  [Parameter(Mandatory = $true)][string]$VstSdkRoot,
  [string]$PluginBuild = 'build\audio-release'
)
# Package existing, verified builds. No build, install, signing, git or upload.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$pubspec = Get-Content (Join-Path $root 'apps\tunnel\pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$') {
  throw 'Versione pubspec non valida'
}
$version = $Matches[1]
$build = $Matches[2]
$destination = Join-Path $root "dist\releases\v$version"
$stage = Join-Path $root "build\release-stage\v$version-vst3"
if ((Test-Path $destination) -or (Test-Path $stage)) {
  throw 'Destinazione o staging gia esistente: non sovrascrivere pacchetti preparati.'
}
$app = Join-Path $root 'apps\tunnel\build\windows\x64\runner\Release'
$apk = Join-Path $root 'apps\tunnel\build\app\outputs\flutter-apk\app-debug.apk'
$setup = Join-Path $root "artifacts\Tunnel-Setup-$version-build$build-x64.exe"
$plugin = Join-Path $root "$PluginBuild\VST3\Release\TunnelAudio.vst3"
$instructions = Join-Path $root "docs\releases\ISTRUZIONI-v$version.md"
$notes = Join-Path $root "docs\releases\v$version.md"
$required = @(
  (Join-Path $app 'tunnel.exe'), $apk, $setup, $instructions, $notes,
  (Join-Path $plugin 'Contents\x86_64-win\TunnelAudio.vst3')
)
foreach ($part in @('', 'base', 'pluginterfaces', 'public.sdk')) {
  $required += Join-Path (Join-Path $VstSdkRoot $part) 'LICENSE.txt'
}
foreach ($file in $required) {
  if (!(Test-Path $file -PathType Leaf)) { throw "File richiesto assente: $file" }
}
$info = (Get-Item (Join-Path $app 'tunnel.exe')).VersionInfo
if ($info.FileVersion -ne "$version+$build") {
  throw "Versione eseguibile inattesa: $($info.FileVersion)"
}
$setupInfo = (Get-Item $setup).VersionInfo
if ($setupInfo.FileVersion.Trim() -ne "$version.$build") {
  throw "Versione setup inattesa: $($setupInfo.FileVersion)"
}
$moduleInfo = Get-Content (Join-Path $plugin 'Contents\Resources\moduleinfo.json') -Raw
if ($moduleInfo -notmatch '"Version"\s*:\s*"([^"]+)"' -or $Matches[1] -ne $version) {
  throw 'Versione VST3 diversa dalla versione app'
}
New-Item -ItemType Directory -Path $destination, $stage | Out-Null
Copy-Item $apk (Join-Path $destination "Tunnel-$version-build$build-android-debug.apk")
Copy-Item $setup $destination
Copy-Item $instructions $destination
Copy-Item $notes (Join-Path $destination "NOTE-RELEASE-v$version.md")
Copy-Item $plugin (Join-Path $stage 'TunnelAudio.vst3') -Recurse
Copy-Item $instructions $stage
$licenses = New-Item -ItemType Directory -Path (Join-Path $stage 'Licenze')
Copy-Item (Join-Path $VstSdkRoot 'LICENSE.txt') (Join-Path $licenses.FullName 'VST3-SDK-MIT.txt')
foreach ($part in @('base', 'pluginterfaces', 'public.sdk')) {
  Copy-Item (Join-Path $VstSdkRoot "$part\LICENSE.txt") `
    (Join-Path $licenses.FullName "VST3-$part-MIT.txt")
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$pluginZip = Join-Path $destination "TunnelAudio-$version-build$build-vst3-windows-x64.zip"
$portableZip = Join-Path $destination "Tunnel-$version-build$build-windows-x64.zip"
[IO.Compression.ZipFile]::CreateFromDirectory(
  $stage, $pluginZip, [IO.Compression.CompressionLevel]::Optimal, $false)
[IO.Compression.ZipFile]::CreateFromDirectory(
  $app, $portableZip, [IO.Compression.CompressionLevel]::Optimal, $true)
$packages = Get-ChildItem $destination -File | Where-Object Extension -In '.apk', '.exe', '.zip'
$hashes = foreach ($package in $packages | Sort-Object Name) {
  $line = '{0}  {1}' -f (Get-FileHash $package.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $package.Name
  $line | Set-Content "$($package.FullName).sha256" -Encoding ASCII
  $line
}
$hashes | Set-Content (Join-Path $destination "SHA256SUMS-$version-build$build.txt") -Encoding ASCII
Write-Output "Pre-release preparata: $destination"
Write-Output 'Nessuna installazione, firma nuova, modifica della 0.3.0 o pubblicazione.'
