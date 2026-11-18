$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'apps\tunnel\build\windows\x64\runner\Release'
$target = Join-Path $root 'test-pc\Release'
$exe = Join-Path $target 'tunnel.exe'
if (!(Test-Path (Join-Path $source 'tunnel.exe'))) { throw 'Build Windows assente' }
$running = Get-CimInstance Win32_Process -Filter "Name='tunnel.exe'" |
  Where-Object { $_.ExecutablePath -eq $exe }
if ($running) {
  throw 'Chiudere Tunnel tramite Esci nell’area di notifica prima di aggiornare test-pc.'
}
# Only the disposable, Git-ignored runtime copy is mirrored. Application Support
# (identities, pairings, inbox) is outside this folder and is never modified.
robocopy $source $target /MIR /XJ /R:0 /W:0 /NFL /NDL /NP
if ($LASTEXITCODE -ge 8) { throw 'Aggiornamento test-pc incompleto' }
Write-Output "Avvia l'app aggiornata: $exe"
exit 0
