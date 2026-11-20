param([string]$VstSdkRoot)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$cmake = (Get-Command cmake -ErrorAction Stop).Source
$ctest = (Get-Command ctest -ErrorAction Stop).Source
if ($VstSdkRoot) {
  $VstSdkRoot = (Resolve-Path $VstSdkRoot).Path.Replace('\', '/')
  # Deliberately explicit/offline-capable. Never download dependencies, install
  # plugins in the user's DAW folders or replace the release packages here.
  $sdkCommit = & git -C $VstSdkRoot rev-parse HEAD
  if ($LASTEXITCODE -ne 0 -or $sdkCommit -ne '9fad9770f2ae8542ab1a548a68c1ad1ac690abe0') {
    throw 'Usare VST SDK ufficiale v3.8.0_build_66, con submodule coerenti.'
  }
  $build = Join-Path $root 'build\audio-prototype'
  & $cmake -S (Join-Path $root 'plugins\tunnel_audio_vst3') -B $build `
    -G 'Visual Studio 17 2022' -A x64 "-DVST3_SDK_ROOT=$VstSdkRoot" -DBUILD_TESTING=ON
  if ($LASTEXITCODE -ne 0) { throw 'Configurazione VST3 fallita' }
  & $cmake --build $build --config Debug --target tunnel_vst_bridge_test tunnel_audio_core_test tunnel_audio_transport_test --parallel 4
  if ($LASTEXITCODE -ne 0) { throw 'Build/validator del prototipo VST3 falliti' }
  $tests = $build
} else {
  $tests = Join-Path $root 'build\audio-core'
  & $cmake -S (Join-Path $root 'packages\tunnel_audio') -B $tests `
    -G 'Visual Studio 17 2022' -A x64 -DBUILD_TESTING=ON
  if ($LASTEXITCODE -ne 0) { throw 'Configurazione test audio fallita' }
  & $cmake --build $tests --config Debug --target tunnel_audio_core_test tunnel_audio_transport_test --parallel 4
  if ($LASTEXITCODE -ne 0) { throw 'Build test audio fallita' }
}
& $ctest --test-dir $tests -C Debug --output-on-failure
if ($LASTEXITCODE -ne 0) { throw 'Test del motore audio falliti' }
Write-Output 'Test audio completati. Nessun APK, setup o plugin installato nel sistema.'
