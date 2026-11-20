# Tunnel 0.4.1 build 6 — installazione e prova

Pre-release sperimentale per test privati. Il check mix richiede Windows x64,
REAPER e Android sulla stessa LAN privata. Partire con volume moderato e una
copia del progetto. Conservare i precedenti pacchetti.

## Windows: app e VST3 dal setup

1. Salvare i progetti e chiudere REAPER e le altre DAW.
2. Da Tunnel vicino all'orologio scegliere **Esci**, non soltanto la X.
3. Avviare `Tunnel-Setup-0.4.1-build6-x64.exe`, senza disinstallare Tunnel.
4. Selezionare **Installa / aggiorna Tunnel Audio VST3 per REAPER**.
   È facoltativo e non è selezionato alla prima installazione.
5. Nella pagina del plugin confermare il percorso standard:

   `%LOCALAPPDATA%\Programs\Common\VST3`

   Oppure scegliere una cartella VST3 già configurata in REAPER. Si sceglie
   la **cartella padre**, non `TunnelAudio.vst3` e non la cartella del programma REAPER.
   Il setup crea/copia l'intero bundle `TunnelAudio.vst3` e include le licenze.
6. Il percorso standard di sistema è `C:\Program Files\Common Files\VST3`:
   se preferito può essere scelto dal selettore, ma servono permessi di scrittura.
   Questo setup per utente non richiede automaticamente elevazione: se non puoi
   scrivere nel percorso di sistema, usa quello standard dell'utente.
7. Riavviare REAPER, aprire **Options → Preferences → Plug-ins → VST** e fare
   una nuova scansione. Le versioni recenti includono il percorso standard
   dell'utente; se manca, aggiungerlo manualmente. Cercare **Tunnel Audio**.

Il setup ricorda opzione e percorso. Nei prossimi aggiornamenti lasciare
selezionata la stessa opzione per aggiornare anche il VST3. Se è bloccato dalla
DAW, chiuderla e riprovare: il setup non forza la chiusura o il riavvio del PC.

Deselezionare l'opzione lascia intatto il plugin già presente. Cambiare cartella
non cancella la copia precedente: evitare duplicati nei percorsi di scansione.
Il setup non modifica impostazioni, plugin di terzi o progetti REAPER.
La disinstallazione rimuove i file del plugin installati dal setup, non file
estranei aggiunti nella stessa cartella; i dati personali di Tunnel restano separati.

### Alternative senza installazione VST3 dal setup

- Lo ZIP `TunnelAudio-0.4.1-build6-vst3-windows-x64.zip` contiene il bundle
  `TunnelAudio.vst3`: copiare l'intera cartella nel percorso VST3 scelto.
  Per affidarne gli aggiornamenti ai setup successivi, selezionare l'opzione
  VST3 nel setup e indicare lo stesso percorso padre.
- Per l'app portatile estrarre tutta la cartella `Release` da
  `Tunnel-0.4.1-build6-windows-x64.zip` e avviare `Release\tunnel.exe`.
  Non avviare contemporaneamente più copie di Tunnel.

## Android

Aprire `Tunnel-0.4.1-build6-android-debug.apk` e confermare l'aggiornamento,
**senza disinstallare**. Firma originale, package `com.example.tunnel`.
Se richiesto autorizzare solo l'origine usata per aprire il file. In caso di
conflitto di firma fermarsi, senza cancellare l'app o disattivare protezioni.
Verificare **0.4.1+6** su Windows e Android; le associazioni esistenti restano valide.

## Prima prova del mix

1. PC e telefono sulla stessa rete, anche senza Internet; niente rete ospiti isolata.
2. Tunnel e REAPER con lo stesso utente Windows, preferibilmente non elevati.
3. Progetto stereo **48.000 Hz**, una sola istanza **Tunnel Audio** su master/bus.
   Disabilitare processing anticipativo sul percorso scelto per la prima prova.
4. Abilitare la sorgente nel VST3 e avviare il playback.
5. Dal telefono associato premere **Ascolta mix** sotto il PC. Scollegare
   cuffie/Bluetooth per provare gli speaker. Accettare la richiesta di notifiche.
6. Verificare L/R, livelli e pacchetti mancanti. Spegnere lo schermo per almeno
   10 minuti; provare ritorno all'app e Stop dalla notifica.
7. Durante il check un nuovo file sulla coppia deve restare in attesa;
   dopo Stop serve **Riprova**. Gli altri peer restano indipendenti.

È un check del mix, non monitoring live: il buffer iniziale è circa 152 ms,
oltre alla latenza DAW/rete/Android. Il DAC/mixer del telefono non è bit-perfect
garantito. Scatti con pacchetti mancanti possono dipendere dalla rete.
Per i file Android tenere l'app aperta; l'audio avviato volontariamente usa
invece un servizio media a schermo spento. Audio focus perso: Stop, niente ripresa automatica.

Firewall Windows: consentire Tunnel sulla sola rete privata, includendo UDP
se si gestiscono regole manuali. Non aprire porte sul router.
Se manca l'ascolto controllare versioni, sorgente, 48 kHz, playback, processing
anticipativo, duplicati VST3 e firewall. Annotare errori e comportamento del telefono.

## Integrità

Confrontare `Get-FileHash .\NOMEFILE -Algorithm SHA256` con
`SHA256SUMS-0.4.1-build6.txt`. Setup non firmato digitalmente e APK debug:
verificare anche la provenienza privata, senza aggirare le protezioni.
Non distribuire chiavi, profili utente, vaschetta o SDK.
VST è un marchio di Steinberg Media Technologies GmbH; licenze incluse.
