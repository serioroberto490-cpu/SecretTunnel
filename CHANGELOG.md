# Changelog

## 0.4.9 — build 14 (pre-release Android)

- Check mix: Android sceglie l'uscita multimediale anche se le cuffie vengono
  collegate durante l'ascolto. La rimozione delle cuffie continua a fermare
  l'ascolto se Android segnala il passaggio agli altoparlanti.

## 0.4.8 — build 13 (pre-release)

- Ripristino dei collegamenti esistenti: gli annunci con un nuovo indirizzo
  vengono verificati anche se il vecchio indirizzo non risponde. Nelle
  Impostazioni, un rifiuto dell'associazione è distinto dallo stato offline.

## 0.4.7 — build 12 (pre-release)

- Impostazioni → Dispositivi → Cerca nella rete. Gli indirizzi cambiati vengono salvati dopo verifica dell'identità, mantenendo le associazioni.
- Bussa: il destinatario mostra quattro cifre dopo Accetta; chi ha bussato le inserisce. Restano PIN monouso, due minuti, tre tentativi e QR/inviti.

## 0.4.6 — build 11 (pre-release sperimentale)

- Check mix: stato essenziale durante l'ascolto; contatori e rete nei dettagli richiudibili. «Ascolta mix» compare soltanto se il PC associato rileva il VST3.
- VST3: omino col giornale sul pavimento della porta; fumo statico a porta chiusa.

## 0.4.5 — build 10 (pre-release sperimentale)

- Buffer check mix Android di circa due secondi, sia per l'avvio sia per la ripresa, con limite di memoria e compensazione della deriva aggiornata.

- Check mix: uno stato non realtime momentaneo di REAPER sospende l'invio, invece di chiudere immediatamente il check. I blocchi anticipativi e offline restano esclusi.

- Check mix: dopo un breve esaurimento del buffer, Android attende nuovi pacchetti contigui e riprende solo se il flusso torna stabile. Diagnostica di ricarica separata dal playback e dall'interruzione definitiva.
- Il watchdog di avvio Windows non si riattiva dopo che il telefono ha già confermato la prima riproduzione.

## 0.4.4 — build 9 (aggiornamento Android)

- Android: connessione UDP aperta sul thread di rete dopo l'accettazione HTTPS, non sul thread dell'interfaccia. Errore esplicito se il socket non si collega al PC.

## 0.4.3 — build 8 (pre-release sperimentale)

- Diagnostica persistente sul PC e sul telefono per individuare lo stadio in cui si ferma il check mix.
- Conferma UDP, pacchetti inviati/ricevuti e frame riprodotti visibili nell'app.
- Errore esplicito se non arrivano pacchetti o l'uscita Android non avanza.

## 0.4.2 — build 7 (pre-release sperimentale)

- VST3: porta cliccabile, corsa breve, pose ON/OFF distinte e stato confermato dal processore della singola istanza.
- Verifica stereo/48 kHz/realtime/bridge/progresso prima di dichiarare PRONTO; motivo esplicito quando non disponibile.
- Diagnostica audio TLS/HTTP specifica, senza attribuire ogni errore a un plugin spento.
- Porta Android legata direttamente al playback nativo confermato; preparazione distinta e reset dopo Stop/errore.
- Nuovi setup con VST3 e APK, senza sostituire i pacchetti precedenti.

## 0.4.1 — build 6 (pre-release sperimentale)

- Setup: opzione facoltativa per installare/aggiornare Tunnel Audio VST3 nel percorso standard dell'utente o in una cartella scelta.
- Percorso e selezione ricordati dai setup successivi; bundle Release completo e licenze inclusi.
- Controllo del plugin in uso prima dell'installazione, senza chiudere REAPER automaticamente.
- Deselezionare il plugin non lo rimuove; disinstallazione mirata senza eliminare file estranei.
- Nuovi pacchetti separati dalla 0.4.0; firma Android originale conservata.

## 0.4.0 — build 5 (pre-release sperimentale)

- Prima tranche del check mix: core PCM stereo, bridge Windows e plugin VST3 sperimentale.
- Percorso locale REAPER trasparente; nessuna operazione bloccante nel callback audio.
- Priorità ai file per coppia di dispositivi, senza interrompere invii già partiti o ritentarli automaticamente.
- Disegni iniziali della scena ricevitore e sequenza breve nel plugin.
- Collegati trasporto UDP AES-256-GCM, controllo di sessione su TLS autenticato e chiavi effimere.
- Player Android PCM 48 kHz stereo con jitter buffer, ricampionamento adattivo e servizio media a schermo spento.
- Comandi Ascolta/Stop, notifica silenziosa, gestione audio focus e risorse CPU/Wi-Fi solo durante l'ascolto.
- Pacchetti di prova: APK debug con firma originale, setup Windows, ZIP portatile e VST3 Release con licenze SDK.
- Prototipo ancora da collaudare su REAPER/Android fisici; nessuna pubblicazione automatica.

## 0.3.0 — build 4

- Scoperta dei Bagni non associati sulla LAN e porte “Da associare · Bussa”.
- Consenso del destinatario, codice a sei cifre mostrato a chi bussa e inserito dall'altro dispositivo.
- Autenticazione SRP-6a con PointyCastle, scadenza entro due minuti e massimo tre tentativi.
- Interruttore di visibilità, rifiuto/annullamento e limite alle richieste, senza suoni.
- QR/inviti, associazioni esistenti e file conservati.
- Versione discreta sotto il titolo, visibile in tutte le schermate.
- Setup Windows: inventario dei componenti installati e rimozione mirata dei runtime obsoleti durante gli aggiornamenti, senza cancellare i dati utente.
- APK Android debug e Windows release compilati con autorizzazione; firma Android originale mantenuta. Nessuna pubblicazione.

## 0.2.1 — build 3 (APK Android debug compilato)

- Android: azione “Installa” sugli APK ricevuti, con consenso esplicito.
- Richiesta dell'autorizzazione “Consenti da questa origine” per Tunnel e nuova verifica al ritorno dalle impostazioni.
- FileProvider dedicato non esportato, con URI temporanea di sola lettura per l'installer di sistema.
- Messaggi per permesso negato, blocchi, file mancanti e preparazione interrotta.
- Nessuna installazione automatica e nessuna modifica alle chiavi o ai pacchetti 0.2.0 già preparati.

## 0.2.0 — build 2

- X e Alt+F4 nascondono la finestra Windows senza arrestare la ricezione.
- Area di notifica nativa Windows: Apri Tunnel / Esci, ripristino dopo riavvio di Explorer.
- Istanza singola Windows; aprire nuovamente l'eseguibile riporta in primo piano l'istanza esistente.
- Trascinamento in ingresso evidenziato sotto le porte.
- Trascinamento in uscita dalla vaschetta tramite OLE Windows, consentendo solo la copia.
- Installer per utente con runtime inclusi e opzioni Desktop/avvio automatico.
- Gabinetto stilizzato come icona Windows/Android.
- Pareti a mattonelle, crepe, porte usurate e palette blu più tetra, senza animazioni continue.
- Versione mostrata nelle impostazioni dai metadati compilati.
- Firma RS ecosystem mantenuta.

## 0.1.0 — build 1

- Prima implementazione LAN Android/Windows, associazione QR e inviti testuali.
- Trasferimenti TLS, coda persistente e nuovi tentativi manuali.
- Vaschetta privata con salvataggio, apertura, eliminazione e pulizia locale.
