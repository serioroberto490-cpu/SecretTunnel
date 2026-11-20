# Tunnel 0.4.0 build 5 — installazione e prova mix

Pacchetto sperimentale per test privati. Non ancora collaudato fisicamente in
REAPER e sul telefono; usare una copia del progetto e partire a volume moderato.
Non sostituisce il monitoring della DAW. Conservare i pacchetti della 0.3.0.

## 1. Aggiornare Tunnel

**Windows 10/11 x64**

1. Nell'icona di Tunnel vicino all'orologio scegliere **Esci**: la X nasconde
   soltanto la finestra.
2. Avviare `Tunnel-Setup-0.4.0-build5-x64.exe` sulla stessa installazione,
   senza disinstallare. Il setup è per utente e non è firmato digitalmente:
   controllare provenienza e checksum, senza disattivare le protezioni Windows.
3. In alternativa estrarre tutta la cartella `Release` dello ZIP portatile
   in una nuova cartella e avviare `Release\tunnel.exe`.
4. Verificare **0.4.0+5** nell'app. Non avviare insieme versione installata e portatile.

**Android**

1. Aprire `Tunnel-0.4.0-build5-android-debug.apk` e confermare l'aggiornamento.
   È un APK debug con la firma originale; non è destinato al Play Store.
2. Se richiesto autorizzare solo l'origine usata per aprire l'APK.
   In caso di conflitto di firma fermarsi: non disinstallare o cancellare dati.
3. Aprire Tunnel e verificare **0.4.0+5**. Le associazioni esistenti restano valide.

## 2. Installare il VST3 in REAPER Windows x64

1. Chiudere REAPER. Estrarre `TunnelAudio-0.4.0-build5-vst3-windows-x64.zip`.
2. Copiare **l'intera cartella `TunnelAudio.vst3`**, non solo il file interno,
   in `%LOCALAPPDATA%\Programs\Common\VST3\`.
   Creare la cartella se manca. Conservare istruzioni e licenze dello ZIP.
3. In REAPER, **Options → Preferences → Plug-ins → VST**, aggiungere quel percorso
   se non è già presente, poi eseguire una nuova scansione.
4. Cercare **Tunnel Audio** nella finestra FX. Il setup Tunnel non installa
   automaticamente il plugin. Non lasciare copie duplicate in altri percorsi VST.

## 3. Ascoltare il mix

1. Collegare PC e telefono allo stesso Wi-Fi/LAN privata, anche senza Internet;
   non usare una rete ospiti con isolamento dei dispositivi.
2. Avviare Tunnel Windows e REAPER con lo stesso utente, preferibilmente senza
   elevazione amministrativa. Associare il telefono se non è già associato.
3. Progetto stereo a **48.000 Hz**; inserire una sola istanza di **Tunnel Audio**
   sul master o bus desiderato. Il punto di inserimento determina ciò che si ascolta:
   non è necessariamente dopo il fader o gli effetti hardware.
4. Per la prima prova disabilitare il processing anticipativo sulla traccia/bus
   scelto e verificare anche l'impostazione del master. Il prototipo non cattura
   render offline o processing anticipativo. Abilitare la sorgente nel plugin,
   quindi avviare la riproduzione.
5. Nel Tunnel del telefono, sotto il PC associato, premere **Ascolta mix**.
   Accettare la richiesta di notifiche se proposta. Si richiede l'uscita speaker,
   ma il percorso effettivo dipende da Android: scollegare cuffie/Bluetooth per la prova.
6. Attendere **In ascolto**. Verificare sinistra/destra, livello e pacchetti mancanti.
   Il normale ritardo non è un difetto per questo uso; non usarlo per suonare live.
7. Spegnere lo schermo per almeno 10 minuti. Provare poi ritorno all'app,
   **Interrompi check** e Stop nella notifica.

Il servizio media continua l'audio a schermo spento; per ricevere **file** l'app
Android deve restare aperta. La perdita dell'audio focus interrompe il check
invece di abbassare il volume o riprendere da sola.

## 4. Prove e problemi

- Firewall Windows: consentire Tunnel solo sulla rete privata; se le regole sono
  manuali includere UDP per l'audio oltre a HTTPS/discovery. Non aprire porte sul router.
- Se manca **Ascolta mix**, controllare le versioni su entrambi i dispositivi,
  la sorgente abilitata, 48 kHz e playback REAPER attivo; aggiornare la vista del peer.
- Se si interrompe subito: controllare processing anticipativo, istanze VST duplicate,
  sample rate, rete e firewall. Nessun riavvio automatico: correggere e riprovare.
- Se ci sono scatti o pacchetti mancanti: provare vicino all'access point, senza
  traffico pesante; non attribuire automaticamente il difetto al mix.
- Accodare un file al peer durante il check: deve restare in attesa. Terminare
  l'audio e premere **Riprova**; provare separatamente un terzo dispositivo.
- Provare Stop/play DAW, sorgente disabilitata, cambio rete, audio focus e Stop
  dalla notifica. Annotare telefono/Android, tempo trascorso e messaggio di errore.
- Non disattivare alla cieca protezioni o ottimizzazioni energetiche: registrare
  eventuali interruzioni OEM a schermo spento per il collaudo.

## Integrità e privacy

In PowerShell confrontare `Get-FileHash .\NOMEFILE -Algorithm SHA256` con
`SHA256SUMS-0.4.0-build5.txt`. I checksum non sostituiscono la verifica dell'origine.
Il VST3 non richiede microfono; l'audio non viene registrato nella vaschetta.
Distribuire solo i pacchetti preparati, mai dati dell'app, chiavi o SDK.
VST è un marchio di Steinberg Media Technologies GmbH; licenze SDK nello ZIP.
