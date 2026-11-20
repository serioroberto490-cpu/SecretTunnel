# Tunnel 0.4.2 build 7 — prima prova dopo l'aggiornamento

## Aggiornare tutti i componenti

1. Salvare il progetto e chiudere REAPER; uscire da Tunnel dall'icona → **Esci**.
2. Avviare `Tunnel-Setup-0.4.2-build7-x64.exe` sulla stessa installazione.
3. Selezionare **Installa / aggiorna Tunnel Audio VST3 per REAPER** e confermare
   il percorso precedente. Predefinito: `%LOCALAPPDATA%\Programs\Common\VST3`.
   Non scegliere la cartella del programma REAPER né la cartella del bundle:
   il setup aggiunge `TunnelAudio.vst3` al percorso scelto.
4. Installare `Tunnel-0.4.2-build7-android-debug.apk` come aggiornamento, senza
   disinstallare. Firma originale; in caso di conflitto di firma fermarsi.
5. Verificare **0.4.2+7** nelle app e **0.4.2** nell'editor del VST3.
   Se il plugin mostra ancora 0.4.1, controllare copie duplicate e scansione VST.

Setup non firmato e APK debug: verificare origine e checksum senza disattivare
le protezioni. Il setup non forza la chiusura di REAPER.
Lo ZIP VST3 resta disponibile per la copia manuale dell'intero bundle, con licenze.
La versione portatile richiede tutta la cartella `Release`, non solo tunnel.exe.

## Leggere il nuovo stato del plugin

- **DISABILITATO / OFF**: omino fermo fuori dalla porta.
- Clic sulla **porta**: l'omino corre brevemente e la porta si chiude.
  L'animazione conferma la richiesta, non da sola la disponibilità del flusso.
- **PRONTO**, porta blu: REAPER ha applicato l'abilitazione e sta elaborando
  stereo 48 kHz realtime; puoi premere **Ascolta mix** sul telefono.
- **IN ATTESA / VERIFICA / NON PRONTO**, ambra: leggere il motivo sotto la porta.
  Non significa necessariamente che il plugin sia spento.
- Un altro clic sulla porta richiede OFF e riporta l'omino fuori.

Progetto stereo e dispositivo audio a **48.000 Hz**, una sola istanza attiva di
Tunnel Audio sul master/bus. Disabilitare gli FX anticipativi sul percorso scelto,
riattivare plugin in bypass/offline e premere Play.
Se compare “altra istanza”, mettere offline/rimuovere gli altri Tunnel Audio,
anche da altri progetti aperti, e riattivare questa istanza.
Se compare “bridge negato”, avviare REAPER e Tunnel con lo stesso utente Windows,
preferibilmente entrambi non elevati.

Il plugin non cambia frequenza, processing, progetti o impostazioni per conto tuo.
È un check del mix, non un'uscita per suonare live.

## Telefono

1. PC e telefono associati sulla stessa LAN privata, anche senza Internet.
2. Aprire Tunnel su entrambi; dal telefono premere **Ascolta mix** sotto il PC.
3. Durante la preparazione: “Collegamento audio…” e luce sulla fessura.
4. Solo con playback confermato: porta spalancata, bagno blu, omino dietro il
   giornale e “In ascolto”. Un rifiuto HTTP non deve aprire la porta.
5. Se compare un errore, riportare il **testo preciso**: ora distingue le condizioni.
   Per rete/firewall consentire Tunnel sulla rete privata, incluso UDP se le
   regole sono manuali. Non aprire porte sul router.
6. Provare Stop, ripartenza e schermo spento per almeno 10 minuti.
   Perdita audio focus: Stop, nessuna ripresa automatica.

Partire a volume moderato; scollegare Bluetooth/cuffie per la prova speaker.
Le perdite di rete e il mixer/DSP Android possono alterare il risultato:
non si garantisce playback bit-perfect. Verificare il contatore pacchetti mancanti.
Durante il check i nuovi file sulla coppia attendono; dopo Stop serve **Riprova**.

## Integrità e pubblicazione

Confrontare `Get-FileHash .\NOMEFILE -Algorithm SHA256` con
`SHA256SUMS-0.4.2-build7.txt`. Mantenere la distribuzione privata e pre-release.
Non includere dati dell'app, chiavi o SDK. VST è un marchio di Steinberg Media
Technologies GmbH; licenze SDK incluse nel pacchetto.
