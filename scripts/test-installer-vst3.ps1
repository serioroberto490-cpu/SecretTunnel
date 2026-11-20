# Real Inno Setup installs with production [Code], but a unique test AppId,
# harmless fake plugin and destinations confined to a fresh temporary folder.
# Never touches the actual Tunnel installation, REAPER settings or VST folders.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$compiler = @(
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$compiler) { throw 'Inno Setup 6 non trovato' }
$id = [Guid]::NewGuid().ToString('N')
$work = Join-Path "$env:LOCALAPPDATA\Temp\opencode" "tunnel-vst3-setup-test-$id"
New-Item -ItemType Directory -Path $work | Out-Null
$production = Get-Content (Join-Path $root 'installer\tunnel.iss') -Raw
$marker = $production.IndexOf('[Code]', [StringComparison]::Ordinal)
if ($marker -lt 0) { throw 'Codice installer assente' }
$code = $production.Substring($marker)
Set-Content (Join-Path $work 'plugin-payload.txt') 'verified-new-plugin' -Encoding ASCII
Set-Content (Join-Path $work 'new-manifest.txt') '' -Encoding ASCII
$legacy = Join-Path $root 'installer\legacy-runtime-0.2.0.txt'
$app = Join-Path $work 'app'
$custom = Join-Path $work 'custom VST3'
$script = @"
[Setup]
AppId=Tunnel.Vst3.Isolated.$id
AppName=Tunnel isolated VST3 installer test
AppVersion=0.0.0
DefaultDirName=$app
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
UsePreviousTasks=yes
CloseApplications=no
RestartApplications=no
OutputDir=$work
OutputBaseFilename=vst3-test
[Tasks]
Name: "vst3"; Description: "VST3 test"; Flags: unchecked
[Files]
Source: "$work\plugin-payload.txt"; DestDir: "{code:GetVstDir}\TunnelAudio.vst3\Contents\x86_64-win"; DestName: "TunnelAudio.vst3"; Tasks: vst3; Flags: ignoreversion
Source: "$work\new-manifest.txt"; DestDir: "{app}"; DestName: ".tunnel-runtime-files.txt"; Flags: ignoreversion
Source: "$legacy"; Flags: dontcopy
$code
"@
$script | Set-Content (Join-Path $work 'vst3-test.iss') -Encoding UTF8
& $compiler (Join-Path $work 'vst3-test.iss')
if ($LASTEXITCODE -ne 0) { throw 'Compilazione harness VST3 fallita' }
function Invoke-TestSetup([string]$Case, [string[]]$Options, [int]$Expected = 0) {
  $process = Start-Process (Join-Path $work 'vst3-test.exe') -Wait -PassThru -ArgumentList (
    @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=`"$work\$Case.log`"") + $Options)
  if ($process.ExitCode -ne $Expected) {
    throw "Test $Case : exit $($process.ExitCode), atteso $Expected. Log: $work\$Case.log"
  }
}
$binary = Join-Path $custom 'TunnelAudio.vst3\Contents\x86_64-win\TunnelAudio.vst3'
try {
  Invoke-TestSetup 'optional-off' @('/TASKS=')
  if (Test-Path $binary) { throw 'Installazione VST3 non richiesta' }
  Write-Output 'OK: plugin facoltativo'

  Invoke-TestSetup 'custom-install' @('/TASKS=vst3', "/VST3DIR=`"$custom`"")
  if ((Get-Content $binary -Raw).Trim() -ne 'verified-new-plugin') { throw 'Plugin non installato' }
  Write-Output 'OK: installazione cartella personalizzata'

  $personal = Join-Path $custom 'TunnelAudio.vst3\personal-keep.txt'
  Set-Content $personal 'user file'
  Set-Content $binary 'older-plugin'
  Invoke-TestSetup 'remembered-update' @()
  if ((Get-Content $binary -Raw).Trim() -ne 'verified-new-plugin') { throw 'Percorso/task non ricordato' }
  if (!(Test-Path $personal)) { throw 'File estraneo perso in aggiornamento' }
  Write-Output 'OK: aggiornamento con percorso e selezione ricordati, file estranei conservati'

  $lock = [IO.File]::Open($binary, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
  try { Invoke-TestSetup 'locked-plugin' @() 7 } finally { $lock.Dispose() }
  Write-Output 'OK: file bloccato rifiutato prima di installare, nessuna chiusura DAW'

  $realPlugin = Join-Path $root 'build\audio-release\VST3\Release\TunnelAudio.vst3\Contents\x86_64-win\TunnelAudio.vst3'
  if (!(Test-Path $realPlugin)) { throw 'Compilare il VST3 Release prima del test di DLL caricata' }
  Copy-Item $realPlugin $binary -Force
  Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class TunnelInstallerDllTest {
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  public static extern IntPtr LoadLibraryW(string name);
  [DllImport("kernel32.dll")]
  public static extern bool FreeLibrary(IntPtr module);
}
'@
  $module = [TunnelInstallerDllTest]::LoadLibraryW($binary)
  if ($module -eq [IntPtr]::Zero) { throw 'Caricamento DLL reale del test fallito' }
  try { Invoke-TestSetup 'mapped-plugin' @() 7 } finally {
    [void][TunnelInstallerDllTest]::FreeLibrary($module)
  }
  Write-Output 'OK: VST3 reale caricato in memoria non sovrascritto'

  Invoke-TestSetup 'invalid-path' @('/TASKS=vst3', "/VST3DIR=`"$custom\TunnelAudio.vst3`"") 7
  Write-Output 'OK: destinazione bundle anziche cartella padre rifiutata'

  Set-Content $binary 'keep-when-deselected'
  Invoke-TestSetup 'deselected-update' @('/TASKS=')
  if ((Get-Content $binary -Raw).Trim() -ne 'keep-when-deselected') { throw 'Plugin modificato senza task selezionato' }
  Write-Output 'OK: deselezione non rimuove e non aggiorna il plugin esistente'
} finally {
  $uninstaller = Join-Path $app 'unins000.exe'
  if (Test-Path $uninstaller) {
    $result = Start-Process $uninstaller -Wait -PassThru -ArgumentList @(
      '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=`"$work\uninstall.log`"")
    if ($result.ExitCode -ne 0) { throw "Disinstallazione harness fallita: $work" }
  }
}
if (Test-Path $binary) { throw 'Plugin del test non disinstallato' }
if (!(Test-Path $personal)) { throw 'File estraneo eliminato in disinstallazione' }
Write-Output 'OK: disinstallazione mirata, file utente conservato'
Write-Output "Fixture e log isolati: $work"
