# Check mix REAPER → telefono — sviluppo 0.4.0

## Stato reale

**Prototipo collegato nei sorgenti; collaudo reale REAPER → Android ancora da fare.**

Dalla 0.4.3 il riquadro **Check mix** conserva in memoria l'ultimo esito:
richiesta HTTPS, prova UDP sul sender, pacchetti inviati/ricevuti e contatore
del player Android. Questi contatori non misurano il livello del segnale.
Per interpretare i risultati: [istruzioni 0.4.3](releases/ISTRUZIONI-v0.4.3.md).

Dalla 0.4.6, i contatori sono raccolti sotto
**Dettagli tecnici**, chiusi per impostazione predefinita. Durante il check
restano visibili stato, eventuale errore e Stop. **Ascolta mix** compare sotto
un PC associato e online solo quando il suo probe HTTPS autenticato conferma
il VST3 presente. La presenza non implica che la sorgente sia abilitata o
pronta; il collegamento verifica ancora tutte le condizioni all'avvio.
Per la visibilità automatica servono le versioni aggiornate su PC e telefono.

La 0.4.2 distingue richiesta di abilitazione e stato confermato del processore.
Clic sulla porta nel VST3: breve corsa, poi posa statica. Omino fuori = OFF;
porta blu e **PRONTO** = sorgente effettivamente disponibile; ambra = motivo da
risolvere. Il polling di metadati della singola istanza passa per IMessage VST3
ogni 500 ms solo con editor aperto; nessuna allocazione o messaggio nel callback audio.
Si controllano stereo, 48 kHz, realtime, proprietà del bridge e avanzamento dei
campioni, non tutte le impostazioni interne del progetto REAPER.

Gli errori `/v1/mix/*` usano codici pubblici limitati: nessuna eccezione nativa,
chiave o input arbitrario viene mostrato via HTTP. La porta Android si apre
completamente solo per il playback nativo confermato, non per la richiesta.
Non sono stati prodotti APK, setup o ZIP distribuibili della 0.4.0.
I pacchetti 0.3.0 in `artifacts/` e `dist/releases/v0.3.0/` restano invariati.

Implementato:

- Core C++ stereo con coda SPSC preallocata e limitata a 16.384 frame.
- Percorso locale del plugin trasparente a 32 e 64 bit; la copia per il
  trasporto è float32. Nessun EQ, compressore o normalizzatore.
- Plugin Windows x64 con SDK VST3 ufficiale 3.8.0/MIT, senza JUCE o VSTGUI.
- Prototipo grafico Win32: omino fermo; abilitando la sorgente, tre pose di corsa
  una sola volta, poi porta chiusa. Nessuna animazione continua.
- Bridge Windows in memoria condivisa, per utente/sessione, singolo publisher.
  Il canale Flutter espone solo metadati (`mixSourceStatus`), mai campioni PCM.
- Policy dei trasferimenti per coppia di peer: prenotazione, conferma player,
  scadenza lease, revoca e fine check; nessun retry automatico alla fine.
- Scena vettoriale statica del ricevitore: porta spalancata, luce blu, omino
  seduto sul WC quasi totalmente coperto dal giornale. Attivata soltanto da
  uno stato di ascolto confermato, non dal semplice rilevamento del plugin.
- Sender nativo Windows: UDP IPv4, AES-256-GCM CNG, chiavi effimere negoziate
  soltanto su HTTPS autenticato con le associazioni esistenti.
- Ricevitore Android: AES-GCM JCE, coda di riordino limitata, buffer iniziale
  di circa 2 secondi dalla 0.4.5, compensazione del clock con sinc a 32 tap / 1024 fasi.
- Player `AudioTrack` PCM float stereo su worker Android, senza passare campioni
  a Flutter. Scelta mirata all'ascolto del mix, non al monitoring live: Oboe non
  è una dipendenza del prototipo corrente.
- Servizio `mediaPlayback`, notifica silenziosa con Stop, audio focus e risorse
  CPU/Wi-Fi mantenute solo durante l'ascolto. Non riparte dopo la morte del processo.
- Comandi **Ascolta mix / Interrompi check** e statistiche essenziali.

**Prima di dichiarare la feature pronta per una release:**

1. Collaudo su Android 14 fisico, in particolare autorizzazioni, notifica,
   speaker, schermo spento, audio focus e restrizioni energetiche del produttore.
2. Test dentro REAPER: master, bus, processing anticipativo, stop/play,
   bypass, cambio di sample rate e render offline.
3. Misure della latenza reale, stabilità di lunga durata, CPU e batteria.
4. Prova Wi-Fi senza Internet, congestione, perdita pacchetti, revoca,
   Stop dalla notifica e corretto rilascio dei lock.
5. Eventuali regolazioni del buffer sulla base delle misure: ora è fisso a circa 2 s,
   non è ancora un'impostazione modificabile dall'utente.

La cattura generale dell'audio Windows via WASAPI, più sorgenti e più ricevitori
non sono inclusi in questo prototipo.

I test automatici non fanno suonare un telefono fisico: validano controllo TLS,
componenti nativi, formato cifrato e algoritmi, non tutto il percorso acustico.
Non è stata effettuata una verifica indipendente del nuovo protocollo.

## Obiettivo concordato

Controllare un mix dal telefono, con altoparlanti o cuffie, non suonare con monitoring live.
Una sorgente REAPER e un telefono sulla LAN, anche Wi-Fi e senza Internet.
Qualità e continuità prima della latenza minima; partenza da PCM stereo 48 kHz,
buffer di rete iniziale di circa 150 ms. La latenza totale include anche DAW,
rete, ricampionamento e uscita Android, e deve essere misurata.

Non registrare l'audio, non attivare il microfono, non salvarlo nella vaschetta.
La ricezione di file e l'ascolto audio hanno permessi/stati distinti.

## Invarianti del callback REAPER

- Nessuna attesa, mutex, rete, accesso a file, log o allocazione.
- Coda piena: scarta l'intero blocco per il trasporto, mai bloccare la DAW.
- Audio locale sempre pass-through, anche con copia disattivata, bridge occupato,
  Tunnel assente, frequenza non supportata o receiver scollegato.
- Nessuna cattura di render offline o di processing anticipativo `kPrefetch`.
- Prima prova: solo la copia a 48.000 Hz è abilitabile; non cambiare
  automaticamente il sample rate del progetto.
- Nessuna cattura finché il consumer nativo autorizzato non è collegato e il
  telefono non ha dimostrato il possesso della chiave sul proprio endpoint UDP.

Il controllo sorgente VST è un interruttore a granularità di blocco, non un
effetto di gain sample-accurate. La latenza dichiarata alla DAW è zero perché
il percorso locale non viene ritardato; non è una dichiarazione sulla latenza LAN.

## Trasferimenti durante il check

- Si proteggono solo i due dispositivi coinvolti; gli altri destinatari restano utilizzabili.
- Non avviare un check mentre esiste un trasferimento già partito sulla coppia:
  attendere che finisca, senza interrompere parzialmente il file.
- Da prenotazione a fine/scadenza del check, nuovi file sulla coppia restano in coda.
- Un sender non ancora informato vede `audioBusy` nella risposta autenticata
  delle ricevute prima di spedire il file; una POST diretta riceve HTTP 423.
- Alla fine il file attende il comando esplicito **Riprova**.
- Una sessione defunta non può lasciare un blocco permanente: lease di 15 secondi,
  rinnovabile dal controller dopo conferma del player.
- Le lease non autorizzano il trasporto: sono una policy locale, non credenziali
  sufficienti per aprire audio o trasmettere campioni.

## Sessione e formato TMX1

1. L'utente preme **Ascolta mix** sul telefono associato.
2. Android avvia il servizio in primo piano e prepara un socket UDP.
3. `POST /v1/mix/start` usa token e certificato vincolato del peer, come gli altri
   comandi autenticati. Il PC controlla il gate dei file e la sorgente VST.
4. Il PC genera una chiave casuale a 256 bit e un ID a 128 bit nuovi per questa
   sessione. Li restituisce solo nella risposta TLS, insieme alla porta UDP.
5. Il telefono configura il servizio nativo e invia un heartbeat AES-GCM
   autenticato. Il PC accetta soltanto l'IP della richiesta TLS e la porta
   richiesta, non un indirizzo remoto arbitrario nel JSON.
6. Solo dopo questa prova il consumer abilita la copia dal VST e manda PCM
   cifrato. Heartbeat successivi indicano se il contatore hardware di playback
   sta realmente avanzando; un semplice READY non apre la porta della UI.
7. Stop locale, `POST /v1/mix/stop` autenticata e legata all'ID di sessione,
   revoca o watchdog terminano la sessione. Nessun riavvio automatico.

Ogni datagramma audio contiene 128 frame stereo float32 little-endian:
40 byte di header autenticato, 1024 byte cifrati, tag GCM di 16 byte.
Sono circa 3,3 Mbit/s inclusi IP/UDP, prima dell'overhead Wi-Fi.
L'header include versione, tipo/direzione, ID sessione, sequenza, formato,
sample rate e frame count. Tutti i campi sono autenticati e il formato è fisso.

Nonce GCM: `TMX` + byte del tipo/direzione + contatore uint64 little-endian.
I due sensi hanno domini distinti; **mai riutilizzare la chiave per una nuova
sessione o azzerare i contatori con quella chiave**. Si termina prima del wrap.
Heartbeat riordinati/replay non rinnovano il sender; il ricevitore rifiuta
duplicati, pacchetti già consumati e sequenze oltre la finestra limitata.
Il formato applicativo TMX1 è nostro: non è dichiarato compatibile RTP/SRTP.
Le primitive AES-GCM sono quelle dei sistemi operativi, non implementazioni proprie.

Chiavi, campioni e sessioni non sono salvati su disco o nella vaschetta.
Il solo controllo/metadata attraversa i MethodChannel; nessun pacchetto PCM
dipende dal thread dell'interfaccia.
Sul firewall Windows consentire Tunnel soltanto sulla rete privata, includendo
UDP se si gestiscono le regole manualmente. Non aprire porte sul router.

Watchdog: 5 secondi senza heartbeat valido sul sender, 3 secondi senza nuovi
campioni sorgente/ricevuti, 10 secondi per iniziare realmente la riproduzione.
Le risorse in preparazione Android senza configurazione scadono dopo 10 secondi.
L'assenza di feedback o il blocco della UI non possono autorizzare una nuova sessione.

## Riproduzione e schermo spento

- La riproduzione vive nel servizio Android, non nell'Activity o nei timer Dart.
- In background si sospendono server file, discovery e polling UI; rimangono
  socket audio, playback e heartbeat nativi. Prima di riaprire il server file
  si riconcilia lo stato reale del player.
- Il servizio richiede audio focus e segue l'uscita multimediale scelta da
  Android, anche quando si collegano cuffie durante l'ascolto.
- Si usa il normale percorso `MEDIA/MUSIC`, senza richiedere il fast path
  low-latency: per il check del mix la qualità e la stabilità hanno precedenza
  sull'abbassamento della latenza a ogni costo.
- Perdita dell'audio focus o avviso Android di passaggio a un'uscita che
  potrebbe emettere suono all'esterno (per esempio dopo aver scollegato le
  cuffie): Stop, senza abbassare il livello né riprendere automaticamente.
- Scritture AudioTrack non bloccanti: Stop non lascia un worker appeso a
  un'uscita in pausa. Chiusura socket, AudioTrack, sessione media e lock
  avvengono sulle vie di fine/errore; la morte del processo libera le risorse OS.
- Se Android ricrea l'intero motore Flutter mentre il servizio è sopravvissuto,
  al nuovo bootstrap si chiude la sessione orfana, senza riaprire audio da solo.
  Non è ancora implementata la riassociazione della UI a tale sessione.

Nuovi permessi normali: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`,
`WAKE_LOCK`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_STATE`. Su Android 13+ si richiede
`POST_NOTIFICATIONS` all'avvio volontario dell'ascolto. Un diniego non viene
aggirato: è Android a decidere la visibilità della notifica media del servizio.
Il servizio non è esportato e non richiede microfono, accesso alla posizione o
esenzioni forzate dalle protezioni energetiche.

La compensazione dei clock usa un ricampionamento adattivo di qualità, entro
±1000 ppm. Perciò non si promette playback bit-perfect sul DAC Android.
Non ci sono EQ, AGC o normalizzazione aggiunti; DSP/mixer del telefono possono
comunque modificare il suono.

I pacchetti persi generano brevi blocchi di silenzio, contati nella UI. Fino alla
0.4.4, oltre 32 blocchi mancanti di fila interrompono subito il check con
“Wi-Fi instabile”: il messaggio non distingue perdita di rete e sorgente ferma.
Dalla 0.4.5, dopo quel limite il player mette in pausa,
scarta l'audio già accodato nell'uscita e accumula circa **2 secondi** di campioni
(750 pacchetti) sia al primo avvio sia alla ripresa. Un breve tratto iniziale
contiguo è richiesto; perdite isolate successive non impediscono il prebuffer.
La coda non supera 4 secondi, il tentativo di ricarica non supera 4 secondi e
l'assenza di nuovi pacchetti per 3 secondi chiude la sessione. Se la ricarica
riesce, il player riprende nella stessa sessione;
se non la riceve, termina mostrando l'errore. Nessun nuovo tentativo di sessione
e nessun riavvio automatico dopo Stop.
Non c'è ancora FEC. In presenza di perdite, eventuali scatti non vanno attribuiti
automaticamente al mix originale.

## Build/test di sviluppo, non distribuzione

Il core non richiede librerie esterne:

```powershell
.\scripts\test-audio.ps1
```

Per il plugin, procurarsi separatamente l'SDK ufficiale completo di submodule:
tag `v3.8.0_build_66`, commit `9fad9770f2ae8542ab1a548a68c1ad1ac690abe0`.
Lo script non scarica dipendenze e non installa/sovrascrive plugin in REAPER.

```powershell
.\scripts\test-audio.ps1 -VstSdkRoot C:\percorso\vst3sdk
```

Output solo di sviluppo sotto `build/audio-prototype/`, escluso da Git.
Il nome del bundle è `TunnelAudio.vst3`, il nome mostrato dall'host è **Tunnel Audio**.
Non distribuire questo prototipo come plugin già collaudato sui dispositivi.
Il pacchetto di prova include il VST3 Release con CRT statico e licenze MIT
dei componenti SDK utilizzati; nessun VSTGUI/JUCE. Istruzioni di installazione:
[`releases/ISTRUZIONI-v0.4.2.md`](releases/ISTRUZIONI-v0.4.2.md).
Dal setup 0.4.1 si può installare/aggiornare il plugin nel percorso standard
dell'utente o in una cartella scelta; il percorso viene ricordato. Nessuna
modifica automatica a REAPER o rimozione di copie da altre cartelle.

Build separata per il VST3 distribuibile di prova:

```powershell
cmake -S plugins/tunnel_audio_vst3 -B build/audio-release `
  -DVST3_SDK_ROOT=C:/percorso/vst3sdk -DSMTG_USE_STATIC_CRT=ON `
  '-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded$<$<CONFIG:Debug>:Debug>' -DBUILD_TESTING=ON
cmake --build build/audio-release --config Release --target TunnelAudio tunnel_vst_bridge_test tunnel_audio_core_test tunnel_audio_transport_test
ctest --test-dir build/audio-release -C Release --output-on-failure
```

APK e app Windows si compilano con `flutter build apk --debug` e
`flutter build windows --release` da `apps/tunnel`; il setup con
`scripts/build-installer.ps1 -SkipBuild -VstSdkRoot C:\percorso\vst3sdk`
dalla root. Solo dopo la verifica di
versioni, firma APK e test, `scripts/stage-mix-release.ps1 -VstSdkRoot C:\percorso\vst3sdk`
prepara gli archivi e checksum, senza sovrascrivere una release già presente.
Vedi [Release](RELEASES.md) per prerequisiti, manifest e verifica di un archivio esistente.

Test iniziali: ring wrap/overflow, stereo, trasparenza locale 64 bit,
guardie di cattura, eliminazione della coda precedente, 200.000 frame concorrenti,
bridge Windows e rifiuto di un secondo publisher.
Il validator ufficiale ha superato 47 test del plugin; segnala l'assenza del
parametro bypass dedicato (il percorso è sempre trasparente, è presente il
toggle della sola sorgente). Non è una prova acustica o di compatibilità REAPER reale.
La suite Dart include ora **38 test unit/widget**, con controllo TLS della
sessione e backend audio simulati. I test nativi verificano core, VST3 reale,
trasporto UDP cifrato, manomissioni e prova dell'endpoint. Quattro test JVM
verificano compatibilità CNG/JCE, replay/riordino, starvation e ricampionamento.
Il servizio/AudioTrack e la notifica richiedono ancora un dispositivo Android.
Il test Windows di chiusura con X e ricezione TLS in background è stato
rieseguito e superato dopo che l'utente ha chiuso l'istanza già aperta.

## Prima prova fisica, dopo una build autorizzata

1. Aggiornare Windows e Android senza disinstallare; la 0.3.0 già confezionata
   non contiene questi sorgenti. Non basta aggiornare soltanto il plugin.
   Dal setup 0.4.1 selezionare l'opzione VST3; per una copia manuale già installata
   indicare la stessa cartella padre, evitando duplicati.
2. Avviare REAPER e Tunnel come lo stesso utente Windows, preferibilmente
   entrambi non elevati. Per la prima prova usare una sola istanza VST3.
3. Progetto stereo a 48 kHz; inserire **Tunnel Audio** nel punto desiderato
   del master/bus. Il tap è nel punto della catena, non necessariamente dopo
   fader e correzioni dell'uscita hardware.
4. Evitare processing anticipativo sulla traccia scelta; abilitare la sorgente
   e avviare la riproduzione. Rimuovere/mettere offline altre istanze del
   prototipo, che supporta un solo publisher per utente/sessione Windows.
5. Sul telefono associato premere **Ascolta mix** sotto la porta del PC.
   I Bagni già associati possono richiedere il mix quando la sorgente VST è abilitata.
6. Verificare L/R, livello, assenza di scatti e contatore dei pacchetti mancanti.
   L'uscita Android e il volume del telefono non sono una catena bit-perfect garantita.
7. Spegnere lo schermo per almeno 10 minuti; provare ritorno all'app, Stop dalla
   notifica e interruzione per audio focus. Verificare il rilascio dei lock.
8. Accodare un file sulla coppia durante il check: deve restare in attesa.
   Terminare l'audio e premere **Riprova**; verificare anche un terzo dispositivo.
9. Provare Wi-Fi senza Internet, congestione, Stop/play REAPER, sorgente off,
   cambio di rete e revoca. Errori e cambi di rete non devono riavviare audio da soli.

Verifica Kotlin e test JVM senza produrre un APK:

```powershell
# Da apps/tunnel/android, con JAVA_HOME impostato al JDK di Android Studio
.\gradlew.bat :app:testDebugUnitTest "-Ptarget=lib/main.dart"
```

## Riferimenti

- VST3 SDK: https://github.com/steinbergmedia/vst3sdk
- Licenza SDK: https://steinbergmedia.github.io/vst3_dev_portal/pages/VST+3+Licensing/VST3+License.html
- Oboe: https://github.com/google/oboe
- Audio Android: https://developer.android.com/games/sdk/oboe/low-latency-audio
