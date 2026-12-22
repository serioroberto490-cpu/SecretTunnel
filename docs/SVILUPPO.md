# Sviluppo da un clone pulito

Apri la radice del clone. I manifest, il lockfile e le risorse applicative sono versionati. Il clone non contiene pacchetti, profili utente, chiavi di firma o SDK.

## Prerequisiti

- Windows x64, PowerShell, Git, Flutter **3.50.0** con Dart **3.14.0** (coppia usata per il collaudo), `flutter` e `dart` nel `PATH`.
- Per il runner Windows: Modalità sviluppatore, Visual Studio con sviluppo desktop C++, ATL e Windows SDK.
- Per Android: Android Studio con il suo JDK, SDK Android con piattaforma 36 e Build Tools 36.0.0; installa l'NDK richiesto da `flutter.ndkVersion` se richiesto dalla compilazione. Imposta `JAVA_HOME` sul JDK effettivo per i comandi Gradle e `apksigner` lanciati da PowerShell.
- Per il plugin: CMake, toolchain C++ x64 e VST3 SDK completo dei submodule. Per il setup serve anche Inno Setup 6; vedi [guida installer](installer-windows.md).

## Avvio e test

Da PowerShell, nella radice:

```powershell
flutter doctor -v
.\scripts\verify.ps1
Push-Location apps/tunnel
try { flutter run -d windows } finally { Pop-Location }
```

`verify.ps1` senza opzioni controlla formattazione, analisi e test, senza produrre pacchetti. `-WindowsIntegration` esegue il test Windows della ricezione a finestra nascosta; chiudi prima eventuali istanze con **Esci**.

### Android: rigenerare il wrapper per i comandi Gradle diretti

Le proprietà del wrapper (`gradle-9.5.0-all`) sono versionate. Gli script e il JAR generato sono ignorati. Se mancano, usa un'installazione Gradle **9.5.0** da [gradle.org/releases](https://gradle.org/releases/) dopo averne verificato il checksum ufficiale. Con `gradle` nel `PATH`, da radice:

```powershell
$android = (Resolve-Path apps/tunnel/android).Path
$wrapper = Join-Path ([IO.Path]::GetTempPath()) ("tunnel-wrapper-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $wrapper | Out-Null
Push-Location $wrapper
try {
  Set-Content settings.gradle 'rootProject.name = "tunnel-wrapper"'
  gradle :wrapper --gradle-version 9.5.0 --distribution-type all
  if ($LASTEXITCODE -ne 0) { throw 'Generazione wrapper fallita' }
  Copy-Item gradlew, gradlew.bat $android
  Copy-Item gradle/wrapper/gradle-wrapper.jar (Join-Path $android 'gradle/wrapper')
} finally { Pop-Location }
```

Conserva il `gradle-wrapper.properties` del progetto. Per i test JVM esegui prima `flutter pub get` in `apps/tunnel`. Se manca `apps/tunnel/android/local.properties`, crealo con i percorsi effettivi degli SDK (usa `/` anche su Windows):

```properties
flutter.sdk=C:/percorso/flutter
sdk.dir=C:/percorso/Android/sdk
```

Il file resta locale. Da `apps/tunnel/android` esegui `.\gradlew.bat :app:testDebugUnitTest "-Ptarget=lib/main.dart"`. Il comando compila ed esegue i test JVM senza creare un APK.

### VST3

Ottieni l'[SDK ufficiale](https://github.com/steinbergmedia/vst3sdk) fuori dal clone: tag `v3.8.0_build_66`, commit `9fad9770f2ae8542ab1a548a68c1ad1ac690abe0`, con tutti i submodule. Per i test nativi:

```powershell
.\scripts\test-audio.ps1
.\scripts\test-audio.ps1 -VstSdkRoot C:\percorso\vst3sdk
```

La [guida check mix](audio-mix-check.md#buildtest-di-sviluppo-non-distribuzione) contiene anche i comandi per il VST3 Release.

## Build autorizzate

- `.\scripts\verify.ps1 -BuildWindows` compila il runner Release e aggiorna la portatile in `test-pc/Release/`. Il comando riutilizzabile per una build già disponibile è `.\scripts\update-test-pc.ps1`. Chiudi la portatile prima di sovrascriverla; non conservare dati personali nella sua cartella.
- Per un APK autorizzato esegui `flutter build apk --debug` da `apps/tunnel`. Senza la chiave debug originale puoi eseguire i test e fare prove Android su un dispositivo separato, ma l'APK con firma diversa non può aggiornare quello di Tunnel già installato. Per la distribuzione privata ripristina la chiave originale nel profilo di build da un backup sicuro separato; non copiarla nel clone e non sostituirla con una firma nuova.
- Per setup e archivio completo, vedi [Release](RELEASES.md).
