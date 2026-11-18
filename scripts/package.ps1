# Package existing builds only. Run verify.ps1 with build options first.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$release = Join-Path $root 'apps\tunnel\build\windows\x64\runner\Release'
$apk = Join-Path $root 'apps\tunnel\build\app\outputs\flutter-apk\app-debug.apk'
$artifacts = Join-Path $root 'artifacts'

if (!(Test-Path (Join-Path $release 'tunnel.exe'))) {
  throw 'Build Windows non trovata'
}
if (!(Test-Path $apk)) {
  throw 'Build Android non trovata'
}
New-Item -ItemType Directory -Path $artifacts -Force | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$zip = Join-Path $artifacts "tunnel-windows-x64-$stamp.zip"
$android = Join-Path $artifacts "tunnel-android-debug-$stamp.apk"
Compress-Archive -Path $release -DestinationPath $zip
Copy-Item $apk $android
$hashes = @($zip, $android) | ForEach-Object {
  $hash = Get-FileHash $_ -Algorithm SHA256
  '{0}  {1}' -f $hash.Hash.ToLowerInvariant(), (Split-Path $_ -Leaf)
}
$hashes | Set-Content (Join-Path $artifacts "SHA256SUMS-$stamp.txt") -Encoding ASCII
Write-Output "Pacchetti creati in $artifacts"
