param([switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$app = Join-Path $root 'apps\tunnel'
$pubspec = Get-Content (Join-Path $app 'pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$') {
  throw 'Versione pubspec non valida: usare MAJOR.MINOR.PATCH+BUILD'
}
$version = $Matches[1]
$build = $Matches[2]
$compiler = @(
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$compiler) {
  $command = Get-Command ISCC.exe -ErrorAction SilentlyContinue
  if ($command) { $compiler = $command.Source }
}
if (!$compiler) { throw 'Installare Inno Setup 6 prima di creare il setup.' }
if (!$SkipBuild) {
  Push-Location $app
  try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'Build Windows fallita' }
  } finally { Pop-Location }
}
$release = Join-Path $app 'build\windows\x64\runner\Release'
if (!(Test-Path (Join-Path $release 'tunnel.exe'))) { throw 'Build Windows assente' }
# App-local Microsoft CRT: no separate elevated redistributable installer.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$vs) { throw 'Visual Studio C++ non trovato per i runtime distribuibili' }
$crt = Get-ChildItem (Join-Path $vs 'VC\Redist\MSVC') -Directory |
  Sort-Object Name -Descending |
  ForEach-Object { Join-Path $_.FullName 'x64\Microsoft.VC143.CRT' } |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if (!$crt) { throw 'Runtime Microsoft VC143 non trovato' }
Copy-Item (Join-Path $crt '*.dll') $release -Force
$manifest = Join-Path $root 'artifacts\Tunnel-runtime-files.txt'
New-Item -ItemType Directory -Path (Split-Path $manifest -Parent) -Force | Out-Null
Get-ChildItem $release -File -Recurse | ForEach-Object {
  $_.FullName.Substring($release.Length + 1)
} | Sort-Object | Set-Content $manifest -Encoding UTF8
& $compiler "/DAppVersion=$version" "/DBuildNumber=$build" (Join-Path $root 'installer\tunnel.iss')
if ($LASTEXITCODE -ne 0) { throw 'Compilazione installer fallita' }
$setup = Join-Path $root "artifacts\Tunnel-Setup-$version-build$build-x64.exe"
$hash = Get-FileHash $setup -Algorithm SHA256
'{0}  {1}' -f $hash.Hash.ToLowerInvariant(), (Split-Path $setup -Leaf) |
  Set-Content "$setup.sha256" -Encoding ASCII
Write-Output "Installer pronto: $setup"
