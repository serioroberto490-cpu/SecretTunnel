param(
  [switch]$BuildWindows,
  [switch]$BuildAndroid,
  [switch]$WindowsIntegration
)

$ErrorActionPreference = 'Stop'
$app = Join-Path $PSScriptRoot '..\apps\tunnel'
$flutter = (Get-Command flutter -ErrorAction Stop).Source
$dart = (Get-Command dart -ErrorAction Stop).Source

Push-Location $app
try {
  & $flutter pub get
  if ($LASTEXITCODE -ne 0) { throw 'Risoluzione dipendenze fallita' }
  & $dart format --output=none --set-exit-if-changed lib test integration_test
  if ($LASTEXITCODE -ne 0) { throw 'Formattazione non conforme: eseguire dart format lib test' }
  & $flutter analyze
  if ($LASTEXITCODE -ne 0) { throw 'Analisi fallita' }
  & $flutter test
  if ($LASTEXITCODE -ne 0) { throw 'Test falliti' }
  if ($WindowsIntegration) {
    & $flutter test integration_test/windows_background_test.dart -d windows
    if ($LASTEXITCODE -ne 0) { throw 'Test ricezione in background fallito' }
  }
  if ($BuildWindows) {
    & $flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Build Windows fallita' }
    & (Join-Path $PSScriptRoot 'update-test-pc.ps1')
    if ($LASTEXITCODE -ne 0) { throw 'Aggiornamento portatile di prova fallito' }
  }
  if ($BuildAndroid) {
    & $flutter build apk --debug
    if ($LASTEXITCODE -ne 0) { throw 'Build Android fallita' }
  }
} finally {
  Pop-Location
}
