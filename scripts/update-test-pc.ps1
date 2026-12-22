$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'apps\tunnel\build\windows\x64\runner\Release'
$target = Join-Path $root 'test-pc\Release'
$exe = Join-Path $target 'tunnel.exe'
$sourceExe = Join-Path $source 'tunnel.exe'
if (!(Test-Path -LiteralPath $sourceExe -PathType Leaf)) { throw 'Build Windows assente' }
$pubspec = Get-Content (Join-Path $root 'apps\tunnel\pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+\+\d+)\s*$') {
  throw 'Versione pubspec non valida'
}
$version = $Matches[1]
if ((Get-Item -LiteralPath $sourceExe).VersionInfo.FileVersion -ne $version) {
  throw "Build Windows non allineata ai sorgenti ($version)"
}
$running = Get-CimInstance Win32_Process -Filter "Name='tunnel.exe'" |
  Where-Object { $_.ExecutablePath -eq $exe }
if ($running) {
  throw 'Chiudere Tunnel tramite Esci nell’area di notifica prima di aggiornare test-pc.'
}
# Only the disposable, Git-ignored runtime copy is mirrored. Application Support
# (identities, pairings, inbox) is outside this folder and is never modified.
robocopy $source $target /MIR /IS /IT /XJ /R:0 /W:0 /NFL /NDL /NP
if ($LASTEXITCODE -ge 8) { throw 'Aggiornamento test-pc incompleto' }
Write-Output "Avvia Tunnel $version dalla copia di prova: $exe"
exit 0
