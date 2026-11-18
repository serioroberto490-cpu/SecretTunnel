param(
  [switch]$BuildWindows,
  [switch]$BuildAndroid
)

$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot '..\apps\tunnel'
$flutter = (Get-Command flutter -ErrorAction Stop).Source
$dart = (Get-Command dart -ErrorAction Stop).Source

Push-Location $app
try {
  & $flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'Risoluzione dipendenze fallita' }
  & $dart format --output=none --set-exit-if-changed lib test
  if ($LASTEXITCODE -ne 0) { throw 'Formattazione non conforme: eseguire dart format lib test' }
  & $flutter analyze
  if ($LASTEXITCODE -ne 0) { throw 'Analisi fallita' }
  & $flutter test
  if ($LASTEXITCODE -ne 0) { throw 'Test falliti' }
  if ($BuildWindows) {
    & $flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Build Windows fallita' }
  }
  if ($BuildAndroid) {
    & $flutter build apk --debug
    if ($LASTEXITCODE -ne 0) { throw 'Build Android fallita' }
  }
} finally {
  Pop-Location
}
