# Exercises the production cleanup code in a disposable, non-registering setup.
# Does not install Tunnel, touch its registry entries or launch the application.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$compiler = @(
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$compiler) { throw 'Inno Setup 6 non trovato' }
$tempRoot = Join-Path $env:LOCALAPPDATA 'Temp\opencode'
$work = Join-Path $tempRoot ('tunnel-cleanup-test-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work -Force | Out-Null
$production = Get-Content (Join-Path $root 'installer\tunnel.iss') -Raw
$marker = $production.IndexOf('[Code]', [StringComparison]::Ordinal)
if ($marker -lt 0) { throw 'Codice di pulizia non trovato' }
$code = $production.Substring($marker)
$legacy = Join-Path $root 'installer\legacy-runtime-0.2.0.txt'
Set-Content (Join-Path $work 'payload.txt') 'runtime nuovo' -Encoding UTF8
@('data\current.bin') | Set-Content (Join-Path $work 'new-manifest.txt') -Encoding UTF8
$harness = @"
[Setup]
AppId=Tunnel.Cleanup.Test
AppName=Tunnel cleanup isolated test
AppVersion=0.0.0
DefaultDirName=$work\unused
UsePreviousAppDir=no
UsePreviousTasks=no
Uninstallable=no
CreateUninstallRegKey=no
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
CloseApplications=no
OutputDir=$work
OutputBaseFilename=cleanup-test
[Files]
Source: "$work\payload.txt"; DestDir: "{app}\data"; DestName: "current.bin"; Flags: ignoreversion
Source: "$work\new-manifest.txt"; DestDir: "{app}"; DestName: ".tunnel-runtime-files.txt"; Flags: ignoreversion
Source: "$legacy"; Flags: dontcopy
$code
"@
$script = Join-Path $work 'cleanup-test.iss'
Set-Content $script $harness -Encoding UTF8
& $compiler $script
if ($LASTEXITCODE -ne 0) { throw 'Compilazione harness pulizia fallita' }

function Write-FixtureFile([string]$Path) {
  New-Item -ItemType Directory -Path (Split-Path $Path -Parent) -Force | Out-Null
  Set-Content $Path 'da conservare o eliminare secondo inventario' -Encoding UTF8
}

foreach ($case in @('manifest', 'legacy')) {
  $target = Join-Path $work $case
  New-Item -ItemType Directory -Path $target -Force | Out-Null
  $obsolete = if ($case -eq 'manifest') { 'data\obsolete\old.bin' } else {
    'data\flutter_assets\shaders\ink_sparkle.frag'
  }
  Write-FixtureFile (Join-Path $target $obsolete)
  Write-FixtureFile (Join-Path $target 'old_plugin.dll')
  Write-FixtureFile (Join-Path $target 'personal.txt')
  Write-FixtureFile (Join-Path $target 'data\personal-keep.txt')
  Write-FixtureFile (Join-Path $work 'outside.txt')
  if ($case -eq 'manifest') {
    @($obsolete, 'old_plugin.dll', 'personal.txt', '..\outside.txt',
      'C:\not-allowed.txt', 'data\..\personal.txt') |
      Set-Content (Join-Path $target '.tunnel-runtime-files.txt') -Encoding UTF8
  }
  $result = Start-Process (Join-Path $work 'cleanup-test.exe') -Wait -PassThru -ArgumentList @(
    '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART',
    "/DIR=`"$target`"", "/LOG=`"$work\$case.log`""
  )
  if ($result.ExitCode -ne 0) { throw "Harness $case fallito: $($result.ExitCode)" }
  if (Test-Path (Join-Path $target $obsolete)) { throw "File obsoleto rimasto: $case" }
  if ($case -eq 'manifest' -and (Test-Path (Join-Path $target 'old_plugin.dll'))) {
    throw 'DLL obsoleta non rimossa'
  }
  foreach ($kept in @('personal.txt', 'data\personal-keep.txt', 'data\current.bin',
      '.tunnel-runtime-files.txt')) {
    if (!(Test-Path (Join-Path $target $kept))) { throw "File perso: $kept" }
  }
  if (!(Test-Path (Join-Path $work 'outside.txt'))) { throw 'File esterno perso' }
  Write-Output "OK: pulizia $case, dati estranei conservati, traversal rifiutato"
}
Write-Output "Test isolati completati; fixture e log: $work"
