# Preparare una release privata di Tunnel

## Prima della build

1. Controlla il ramo, l'ultimo commit e lo stato Git. Per una nuova release autorizzata, allinea `apps/tunnel/pubspec.yaml`, UI, README e changelog. Allinea i metadati VST3 quando pubblichi anche il plugin. Usa PATCH per correzioni, MINOR per aggiunte compatibili, MAJOR per cambi incompatibili; incrementa sempre il build Android.
2. Prepara `docs/releases/vX.Y.Z.md` e `docs/releases/ISTRUZIONI-vX.Y.Z.md`. Esegui i test pertinenti e indica in nota eventuali verifiche non svolte. Il setup Windows è attualmente non firmato.
3. Segui i [prerequisiti](SVILUPPO.md). Per compilare i pacchetti serve una richiesta esplicita. Usa il [VST3 Release](audio-mix-check.md#buildtest-di-sviluppo-non-distribuzione) e il setup descritto nella [guida Windows](installer-windows.md#build). L'APK debug deve mantenere la firma originale.

## Preparazione locale, da build esistenti

Da PowerShell, nella radice; usa gli stessi percorsi SDK e build usati per il VST3 e il setup. Imposta `JAVA_HOME` come indicato nella guida di sviluppo:

```powershell
.\scripts\stage-mix-release.ps1 -VstSdkRoot C:\percorso\vst3sdk `
  -PluginBuild build\audio-release `
  -AndroidBuildTools "$env:LOCALAPPDATA\Android\sdk\build-tools\36.0.0"
```

Il comando confeziona le build esistenti sotto `dist/releases/vX.Y.Z/`. Controlla la versione di app Windows, setup e VST3, identificativo e versioni dell'APK e la firma Android originale. Genera checksum, report dei permessi dichiarati dall'APK e manifest. Una seconda esecuzione verifica l'archivio e rifiuta input diversi; non sovrascrive i file già validi.

Per una release solo Android, come la [0.4.9](releases/v0.4.9.md), usa `.\scripts\stage-mix-release.ps1 -AndroidOnly`. Confeziona l'APK già compilato; non serve il VST3 SDK. Per rileggere lo stesso archivio usa `-AndroidOnly -VerifyExisting`.

Se hai solo l'archivio della versione corrente, il seguente comando verifica i pacchetti usando il riepilogo checksum originale, controlla setup e APK e completa i metadati mancanti senza ricomprimere gli ZIP:

```powershell
.\scripts\stage-mix-release.ps1 -VerifyExisting
```

Se SDK Android o Build Tools sono altrove, passa `-AndroidBuildTools` anche in questa modalità. La portatile corrente di prova è separata dall'archivio: `.\scripts\update-test-pc.ps1` aggiorna `test-pc/Release/` a partire da una build Windows già pronta e allineata al pubspec.

### Contenuto

| File | Destinazione |
|---|---|
| `Tunnel-Setup-X.Y.Z-buildN-x64.exe` | Setup Windows con VST3 facoltativo |
| `Tunnel-X.Y.Z-buildN-android-debug.apk` | APK debug per aggiornamenti privati |
| `Tunnel-X.Y.Z-buildN-windows-x64.zip` | Windows portatile, facoltativo |
| `TunnelAudio-X.Y.Z-buildN-vst3-windows-x64.zip` | VST3 e licenze |
| `*.sha256` e `SHA256SUMS-X.Y.Z-buildN.txt` | Digest SHA-256 e nome file, separati da due spazi |
| `Tunnel-X.Y.Z-buildN-permissions.txt` | Permessi dichiarati dall'APK effettivo |
| `release.json` | `version`, `build`, `source_commit` (commit dimostrato o `null`); `artifacts` (`name`, `sha256`, `size_bytes` per ogni pacchetto) oppure, per il solo Android, `apk`, `sha256` e `size_bytes` |
| `NOTE-RELEASE-vX.Y.Z.md` e `ISTRUZIONI-vX.Y.Z.md` | Copie delle note e delle istruzioni versionate |

Non cambiare `source_commit` solo perché esiste un tag o è stato effettuato un push dopo la build. Per la **0.4.8 build 13** resta `null`: i pacchetti precedono il commit e non c'è una verifica della corrispondenza. Le [note 0.4.8](releases/v0.4.8.md) riportano gli allegati base di quella pre-release.

## Pubblicazione su GitHub

Prima di un push autorizzato, controlla `git status --short`, `git diff`, `git diff --cached` e `git ls-files`; verifica anche i file essenziali nuovi o ignorati con `git check-ignore -v`. Nella cronologia entrano sorgenti, configurazioni condivise, test e documentazione, non `dist/`, `build/`, `artifacts/`, portatili di prova o chiavi.

Il push non pubblica la release. Solo con autorizzazione separata, su [GitHub Releases](https://github.com/serioroberto490-cpu/SecretTunnel/releases), seleziona il commit previsto, crea o seleziona il tag concordato, incolla le note e allega i pacchetti della versione, il riepilogo e/o i checksum individuali, `release.json`, il report permessi e la guida. Per una pre-release seleziona l'opzione corrispondente; mantieni privato il repository. Verifica gli allegati e i digest dopo l'upload. Non modificare retroattivamente archivi precedenti sotto lo stesso numero di versione.
