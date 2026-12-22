# Installer Windows

## Utilizzo

Distribuire il setup della versione desiderata in `artifacts/Tunnel-Setup-<versione>-build<numero>-x64.exe` agli altri PC Windows x64.

- Installazione per utente in `%LOCALAPPDATA%\Programs\Tunnel`.
- Nessun SDK, Flutter, Visual Studio o download di runtime richiesto sul destinatario.
- Runtime Microsoft CRT inclusi app-local, accanto all'eseguibile.
- Collegamento nel menu Start; collegamento Desktop e avvio con Windows facoltativi.
- Al termine si può avviare Tunnel.
- Dalla 0.4.1 opzione facoltativa **Installa / aggiorna Tunnel Audio VST3 per REAPER**,
  con selezione della cartella e licenze SDK incluse.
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

### VST3 e setup successivi

Il percorso proposto è `%LOCALAPPDATA%\Programs\Common\VST3`, standard VST3
per l'utente Windows, senza necessità di elevazione. È possibile scegliere
un'altra cartella configurata in REAPER, compreso il percorso comune di sistema
`C:\Program Files\Common Files\VST3` se si hanno già permessi di scrittura.
Non vengono modificati `reaper.ini`, la scansione VST o progetti della DAW.

Il setup aggiunge `TunnelAudio.vst3` al percorso scelto e conserva cartella e
selezione tramite i dati precedenti di Inno Setup. Nei setup futuri lasciare
selezionata l'opzione per sostituire i file del bundle. La build del setup
richiede un VST3 Release della stessa versione dell'app: non si confeziona
silenziosamente un plugin vecchio.

Chiudere prima REAPER e ogni altra DAW. Il controllo prima dell'installazione
apre il solo binario esistente senza troncarlo, chiedendo accesso esclusivo in
scrittura: un file bloccato o una DLL caricata impediscono l'aggiornamento.
`CloseApplications=no` impedisce chiusure automatiche anche nei setup silenziosi.
Non si forza la DAW, non si ignora il blocco e non si rinvia la copia al riavvio.

Deselezionare il task lascia il plugin esistente intatto; cambiare percorso non
elimina automaticamente altre copie. La disinstallazione traccia solo i file
copiati dal setup, senza cancellazioni ricorsive di cartelle VST3 o file estranei.
Non intervenire sui plugin manuali fuori dal percorso selezionato.

Automazione esplicita: `/TASKS=vst3 /VST3DIR="C:\percorso\VST3"`.
Omettendo questi argomenti nei setup successivi si riusano selezione e cartella
precedenti; non è un aggiornamento o un download automatico.

## Build

Unica fonte della versione: `apps/tunnel/pubspec.yaml`.

```powershell
.\scripts\generate-icons.ps1
.\scripts\verify.ps1 -BuildWindows -BuildAndroid -WindowsIntegration
# Prima compilare/verificare il VST3 Release: docs/audio-mix-check.md
.\scripts\build-installer.ps1 -SkipBuild -VstSdkRoot C:\percorso\vst3sdk
.\scripts\test-installer-cleanup.ps1
.\scripts\test-installer-vst3.ps1
```

`verify.ps1 -BuildWindows` aggiorna anche `test-pc/Release/`. Per l'archivio
distribuibile e i checksum segui la [procedura release](RELEASES.md).

Il compilatore Inno Setup è necessario solo sul PC di sviluppo.
La versione installata del compilatore indica uso non commerciale: prima di un utilizzo commerciale verificare i termini e la licenza Inno Setup.
L'installer legge versione e build dal pubspec attraverso lo script di build.
Il suo AppId rimane stabile tra aggiornamenti.

La pulizia è stata verificata con un setup isolato che usa lo stesso codice di
produzione, senza installare Tunnel né creare voci di registro/disinstallazione:
componenti obsoleti rimossi, file estranei conservati e percorsi di traversal rifiutati,
sia con inventario sia con fallback legacy. La prova non sostituisce un aggiornamento
completo su un PC fisico già configurato.

Il secondo harness VST3 usa lo stesso `[Code]`, un AppId temporaneo distinto
e percorsi confinati in una cartella di test. Verifica opzione disattivata,
installazione personalizzata, cartella/selezione ricordate, sostituzione in
aggiornamento, file bloccato e DLL VST3 realmente caricata in memoria, destinazione
non valida, deselezione e disinstallazione mirata. Non modifica l'installazione
Tunnel reale o le impostazioni di REAPER; rimuove la propria registrazione di test.

## Controlli su un PC pulito ancora necessari

- Installazione con account standard, senza tool di sviluppo.
- Primo avvio con runtime app-local.
- Scelta e revoca dell'avvio automatico.
- Aggiornamento sopra una versione installata mantenendo associazioni e ricevuti.
- Verifica rimozione di un componente obsoleto inventariato e conservazione di un file estraneo.
- Disinstallazione e successiva reinstallazione.
- Drag & drop verso Desktop/Esplora file con nomi Unicode, duplicati e file grandi.
