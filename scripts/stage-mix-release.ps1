param(
  [string]$VstSdkRoot,
  [string]$PluginBuild = 'build\audio-release',
  [string]$AndroidBuildTools = "$env:LOCALAPPDATA\Android\sdk\build-tools\36.0.0",
  [switch]$VerifyExisting,
  [switch]$AndroidOnly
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
$releaseRoot = Join-Path $root 'dist\releases'
$destination = Join-Path $releaseRoot "v$version"
$apkName = "Tunnel-$version-build$build-android-debug.apk"
$setupName = "Tunnel-Setup-$version-build$build-x64.exe"
$pluginName = "TunnelAudio-$version-build$build-vst3-windows-x64.zip"
$portableName = "Tunnel-$version-build$build-windows-x64.zip"
$packageNames = @($apkName)
if (!$AndroidOnly) {
  $packageNames = @($apkName, $portableName, $pluginName, $setupName) | Sort-Object
}
$summaryName = "SHA256SUMS-$version-build$build.txt"
$reportName = "Tunnel-$version-build$build-permissions.txt"
$notesName = "NOTE-RELEASE-v$version.md"
$instructionsName = "ISTRUZIONI-v$version.md"

function Get-Digest($path) {
  (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-ZipDigests($path) {
  $zip = [IO.Compression.ZipFile]::OpenRead($path)
  try {
    foreach ($entry in $zip.Entries | Where-Object Name | Sort-Object FullName) {
      $stream = $entry.Open()
      try {
        '{0}  {1}' -f (Get-FileHash -InputStream $stream).Hash, $entry.FullName.Replace('\', '/')
      } finally {
        $stream.Dispose()
      }
    }
  } finally {
    $zip.Dispose()
  }
}

function Write-ReleaseMetadata($directory, [bool]$existing) {
  $apk = Join-Path $directory $apkName
  $aapt = Join-Path $AndroidBuildTools 'aapt.exe'
  $apksigner = Join-Path $AndroidBuildTools 'apksigner.bat'
  $badging = & $aapt dump badging $apk
  if ($LASTEXITCODE -ne 0 -or !($badging -like "package: name='com.example.tunnel' versionCode='$build' versionName='$version' *")) {
    throw 'Identificativo o versione APK inattesi.'
  }
  $signature = & $apksigner verify --print-certs $apk
  $originalCert = '346f6a8e3903e71e5eb6c6615ea274834e9f6bc4161a4b9ab5f97c8772a1c312'
  $certificates = @($signature -match '^Signer #\d+ certificate SHA-256 digest:')
  if ($LASTEXITCODE -ne 0 -or $certificates.Count -ne 1 -or
      $certificates[0] -ne "Signer #1 certificate SHA-256 digest: $originalCert") {
    throw 'Firma APK non valida o diversa da quella originale di Tunnel.'
  }
  $permissions = & $aapt dump permissions $apk
  if ($LASTEXITCODE -ne 0 -or !$permissions) { throw 'Lettura permessi APK fallita.' }
  if (!$AndroidOnly) {
    $setupInfo = (Get-Item (Join-Path $directory $setupName)).VersionInfo
    if ($setupInfo.FileVersion.Trim() -ne "$version.$build") {
      throw "Versione setup inattesa: $($setupInfo.FileVersion)"
    }
  }

  $artifacts = @(foreach ($name in $packageNames) {
    $file = Get-Item -LiteralPath (Join-Path $directory $name)
    [ordered]@{ name = $name; sha256 = Get-Digest $file.FullName; size_bytes = $file.Length }
  })
  $metadata = [ordered]@{}
  $metadata[$summaryName] = foreach ($artifact in $artifacts) {
    $line = '{0}  {1}' -f $artifact.sha256, $artifact.name
    $metadata["$($artifact.name).sha256"] = $line
    $line
  }
  $metadata[$reportName] = $permissions
  $manifestPath = Join-Path $directory 'release.json'
  $manifest = [ordered]@{
    version = $version
    build = [int]$build
    source_commit = $null
  }
  if ($AndroidOnly) {
    $manifest.apk = $apkName
    $manifest.sha256 = $artifacts[0].sha256
    $manifest.size_bytes = $artifacts[0].size_bytes
  } else {
    $manifest.artifacts = $artifacts
  }
  if (Test-Path -LiteralPath $manifestPath) {
    $saved = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($saved.PSObject.Properties.Name -notcontains 'source_commit' -or
        ($null -ne $saved.source_commit -and $saved.source_commit -cnotmatch '^[0-9a-f]{40}$') -or
        $saved.version -cne $version -or $saved.build -ne [int]$build) {
      throw 'release.json esistente non coerente.'
    }
    if ($AndroidOnly) {
      if ($saved.apk -cne $manifest.apk -or $saved.sha256 -ne $manifest.sha256 -or
          $saved.size_bytes -ne $manifest.size_bytes -or $null -ne $saved.artifacts) {
        throw "release.json non corrisponde a $apkName."
      }
    } else {
      if ($saved.artifacts.Count -ne $artifacts.Count) {
        throw 'Numero di pacchetti inatteso in release.json.'
      }
      foreach ($artifact in $artifacts) {
        $entry = @($saved.artifacts | Where-Object { $_.name -ceq $artifact.name })
        if ($entry.Count -ne 1 -or $entry[0].sha256 -ne $artifact.sha256 -or
            $entry[0].size_bytes -ne $artifact.size_bytes) {
          throw "release.json non corrisponde a $($artifact.name)."
        }
      }
    }
  } else {
    $metadata['release.json'] = $manifest | ConvertTo-Json -Depth 4
  }

  if ($existing -and !(Test-Path -LiteralPath (Join-Path $directory $summaryName) -PathType Leaf)) {
    throw 'Archivio esistente senza checksum di riferimento; ripristinare il riepilogo originale.'
  }
  # Verifica tutti i conflitti prima di scrivere qualunque metadato.
  foreach ($name in $metadata.Keys) {
    $file = Join-Path $directory $name
    if ((Test-Path -LiteralPath $file) -and
        ((Get-Content -LiteralPath $file) -join "`n") -ne ($metadata[$name] -join "`n")) {
      throw "Metadati esistenti diversi: $name."
    }
  }
  foreach ($name in $metadata.Keys) {
    $file = Join-Path $directory $name
    if (!(Test-Path -LiteralPath $file)) {
      $null = New-Item -Path $file -ItemType File -Value (($metadata[$name] -join "`r`n") + "`r`n")
    }
  }
}

if ($VerifyExisting) {
  if (!(Test-Path -LiteralPath $destination -PathType Container)) {
    throw "Archivio non trovato: $destination"
  }
  Write-ReleaseMetadata $destination $true
  Write-Output "Archivio verificato: $destination"
  return
}
$apk = Join-Path $root 'apps\tunnel\build\app\outputs\flutter-apk\app-debug.apk'
$instructions = Join-Path $root "docs\releases\$instructionsName"
$notes = Join-Path $root "docs\releases\v$version.md"
foreach ($file in @($apk, $instructions, $notes)) {
  if (!(Test-Path $file -PathType Leaf)) { throw "File richiesto assente: $file" }
}

function Copy-DesktopPackages($candidate, $stage) {
  if (!$VstSdkRoot) { throw 'Per la release completa indicare -VstSdkRoot.' }
  $app = Join-Path $root 'apps\tunnel\build\windows\x64\runner\Release'
  $setup = Join-Path $root "artifacts\$setupName"
  $plugin = Join-Path $root "$PluginBuild\VST3\Release\TunnelAudio.vst3"
  $required = @((Join-Path $app 'tunnel.exe'), $setup,
    (Join-Path $plugin 'Contents\x86_64-win\TunnelAudio.vst3'))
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
  $moduleInfo = Get-Content (Join-Path $plugin 'Contents\Resources\moduleinfo.json') -Raw
  if ($moduleInfo -notmatch '"Version"\s*:\s*"([^"]+)"' -or $Matches[1] -ne $version) {
    throw 'Versione VST3 diversa dalla versione app'
  }

  Add-Type -AssemblyName System.IO.Compression.FileSystem
  New-Item -ItemType Directory -Path $stage | Out-Null
  Copy-Item $setup $candidate
  Copy-Item $plugin (Join-Path $stage 'TunnelAudio.vst3') -Recurse
  Copy-Item $instructions $stage
  $licenses = New-Item -ItemType Directory -Path (Join-Path $stage 'Licenze')
  Copy-Item (Join-Path $VstSdkRoot 'LICENSE.txt') (Join-Path $licenses.FullName 'VST3-SDK-MIT.txt')
  foreach ($part in @('base', 'pluginterfaces', 'public.sdk')) {
    Copy-Item (Join-Path $VstSdkRoot "$part\LICENSE.txt") `
      (Join-Path $licenses.FullName "VST3-$part-MIT.txt")
  }
  [IO.Compression.ZipFile]::CreateFromDirectory(
    $stage, (Join-Path $candidate $pluginName), [IO.Compression.CompressionLevel]::Optimal, $false)
  [IO.Compression.ZipFile]::CreateFromDirectory(
    $app, (Join-Path $candidate $portableName), [IO.Compression.CompressionLevel]::Optimal, $true)
}

$workspace = Join-Path $releaseRoot ('.stage-' + [guid]::NewGuid().ToString('N'))
$candidate = Join-Path $workspace 'release'
New-Item -ItemType Directory -Path $candidate | Out-Null
try {
  Copy-Item $apk (Join-Path $candidate $apkName)
  Copy-Item $instructions $candidate
  Copy-Item $notes (Join-Path $candidate $notesName)
  if (!$AndroidOnly) {
    Copy-DesktopPackages $candidate (Join-Path $workspace 'plugin')
  }
  if (Test-Path -LiteralPath $destination) {
    foreach ($name in $packageNames + @($instructionsName, $notesName)) {
      $prepared = Join-Path $candidate $name
      $archived = Join-Path $destination $name
      if ((Get-Digest $prepared) -eq (Get-Digest $archived)) { continue }
      if ($name.EndsWith('.zip') -and
          ((Get-ZipDigests $prepared) -join "`n") -ceq ((Get-ZipDigests $archived) -join "`n")) { continue }
      throw "Archivio gia esistente con contenuto diverso: $name. Usare una nuova versione."
    }
    Write-ReleaseMetadata $destination $true
    Write-Output "Archivio gia presente, verificato: $destination"
  } else {
    Write-ReleaseMetadata $candidate $false
    [IO.Directory]::Move($candidate, $destination)
    Write-Output "Pre-release preparata: $destination"
  }
} finally {
  Remove-Item -LiteralPath $workspace -Recurse -Force
}
