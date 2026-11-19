# Installer Windows

## Utilizzo

Distribuire il setup della versione desiderata in `artifacts/Tunnel-Setup-<versione>-build<numero>-x64.exe` agli altri PC Windows x64.

- Installazione per utente in `%LOCALAPPDATA%\Programs\Tunnel`.
- Nessun SDK, Flutter, Visual Studio o download di runtime richiesto sul destinatario.
- Runtime Microsoft CRT inclusi app-local, accanto all'eseguibile.
- Collegamento nel menu Start; collegamento Desktop e avvio con Windows facoltativi.
- Al termine si può avviare Tunnel.
- Firewall: autorizzare esplicitamente soltanto la rete privata, se richiesto da Windows.
- Associazione: mostrare/importare un invito tra dispositivi attendibili. Non è automatica.

L'installer è **non firmato**: SmartScreen/antivirus possono segnalare un autore non verificato.
Per una futura release pubblica occorre predisporre una firma digitale e provarlo su Windows pulito.
Il pacchetto Android resta una build di test con firma debug.

## Aggiornamenti e rimozione

Prima di aggiornare, usare “Esci” dal menu dell'icona vicino all'orologio.
La X non termina il programma: lo lascia pronto a ricevere.
Il programma di installazione controlla l'istanza attiva prima di sostituire i file.

Dalla 0.3.0 il setup mantiene un inventario `.tunnel-runtime-files.txt` nella cartella
del programma: sovrascrive i componenti presenti nella nuova versione e rimuove quelli
elencati dal vecchio inventario che non servono più, solo dopo la copia riuscita.
Per aggiornamenti dalla 0.2.0 usa l'inventario noto di quella release.
La pulizia è limitata all'eseguibile, alle DLL, a `native_assets.json` e ai file runtime sotto `data\`;
non usa cancellazioni ricorsive e non elimina file estranei all'inventario o cartelle non vuote.
File obsoleti ancora bloccati vengono segnalati nel log, non forzati.

Identità, associazioni e vaschetta sono nell'Application Support Directory, non nella cartella del programma.
Installer e disinstaller non cancellano questi dati.
I metadati legacy CompanyName/ProductName del runner vengono mantenuti per non cambiare involontariamente la posizione dei dati esistenti.

La disinstallazione è disponibile dalle Impostazioni Windows.
Non vengono aggiunte regole firewall automatiche né aperte porte sul router.
Non è implementato un aggiornamento automatico da Internet.

## Build

Unica fonte della versione: `apps/tunnel/pubspec.yaml`.

```powershell
.\scripts\generate-icons.ps1
.\scripts\verify.ps1 -BuildWindows -BuildAndroid -WindowsIntegration
.\scripts\build-installer.ps1 -SkipBuild
.\scripts\test-installer-cleanup.ps1
.\scripts\package.ps1
.\scripts\update-test-pc.ps1
```

Il compilatore Inno Setup è necessario solo sul PC di sviluppo.
La versione installata del compilatore indica uso non commerciale: prima di un utilizzo commerciale verificare i termini e la licenza Inno Setup.
L'installer legge versione e build dal pubspec attraverso lo script di build.
Il suo AppId rimane stabile tra aggiornamenti.

La pulizia è stata verificata con un setup isolato che usa lo stesso codice di
produzione, senza installare Tunnel né creare voci di registro/disinstallazione:
componenti obsoleti rimossi, file estranei conservati e percorsi di traversal rifiutati,
sia con inventario sia con fallback legacy. La prova non sostituisce un aggiornamento
completo su un PC fisico già configurato.

## Controlli su un PC pulito ancora necessari

- Installazione con account standard, senza tool di sviluppo.
- Primo avvio con runtime app-local.
- Scelta e revoca dell'avvio automatico.
- Aggiornamento sopra una versione installata mantenendo associazioni e ricevuti.
- Verifica rimozione di un componente obsoleto inventariato e conservazione di un file estraneo.
- Disinstallazione e successiva reinstallazione.
- Drag & drop verso Desktop/Esplora file con nomi Unicode, duplicati e file grandi.
