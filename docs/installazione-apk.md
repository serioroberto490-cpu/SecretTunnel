# Installazione APK dalla vaschetta Android

## Stato

Introdotta nell'APK Android debug **0.2.1+3** e inclusa nella versione corrente **0.3.0+4**.
Le build e gli allegati della 0.2.0 restano invariati e non includono questa funzione.
File corrente: `dist/releases/v0.3.0/Tunnel-0.3.0-build4-android-debug.apk`, con checksum `.apk.sha256`.
Firma v2 verificata con lo stesso certificato della 0.2.0 e permesso REQUEST_INSTALL_PACKAGES presente nel manifest compilato.
Nessuna chiave sostituita e nessuna release precedente sovrascritta.
Per passare dalla 0.2.0, installare questo primo aggiornamento dal gestore file senza disinstallare Tunnel; poi provare “Installa” sugli APK ricevuti nella vaschetta.

## Flusso

1. Un APK ricevuto compare nella vaschetta senza avviare nulla.
2. Su Android il file ha l'azione **Installa**, al posto del generico Apri; **Salva** resta disponibile.
3. Un dialogo invita a proseguire soltanto con file attendibili.
4. Da Android 8/API 26, Tunnel controlla `canRequestPackageInstalls()`.
5. Se manca il consenso, spiega la richiesta e apre la pagina di sistema **Installa app sconosciute → Tunnel** soltanto dopo conferma.
6. Al ritorno viene interrogato nuovamente il permesso: il codice di ritorno delle impostazioni non basta.
7. Se autorizzato, prepara una copia interna e apre l'installer Android. L'utente deve ancora confermare l'installazione nel sistema.
8. Il file ricevuto resta nella vaschetta; non serve esportarlo in Download.

Su Android 7/API 24–25, l'installer gestisce l'impostazione globale disponibile in quelle versioni.
I nomi delle schermate possono variare secondo il produttore del telefono.

## Protezioni

- Nuovo permesso dichiarato: `android.permission.REQUEST_INSTALL_PACKAGES`.
- Nessun permesso per installare silenziosamente.
- Nessun tentativo di aggirare Play Protect, blocchi aziendali o restrizioni del produttore.
- Il controllo nativo accetta solo un file nella directory privata della vaschetta.
- La copia avviene a blocchi su un worker, non caricando tutto il file in memoria.
- Il nome remoto non viene usato come percorso: la copia è `apk-install/<id-casuale>/pacchetto.apk` nella cache.
- FileProvider dedicato, non esportato, con solo `cache-path` della cartella APK; nessun `root-path`.
- L'intent fornisce MIME APK, `content://` e autorizzazione temporanea di lettura.
- “Elimina” e “Pulisci” sono disabilitati durante consenso/preparazione per non rimuovere la sorgente.
- Le copie di cache più vecchie di sette giorni vengono ripulite all'avvio. Non si pulisce al ritorno dall'installer.
- Due tocchi non creano due richieste concorrenti.

## Annullamenti e interruzioni

- Consenso iniziale annullato: nessuna chiamata all'installer o alle impostazioni.
- Permesso negato: nessuna installazione, messaggio e possibilità di riprovare o salvare il file.
- Permesso revocato nel frattempo: nuovo controllo nativo prima dell'intent.
- Se Android ricrea l'attività durante le impostazioni, non si conserva una richiesta capace di installare in seguito automaticamente: tornare alla vaschetta e premere di nuovo Installa.
- Una risposta “installer aperto” non prova che l'app sia stata installata. Rifiuti successivi per firma, compatibilità, downgrade o sicurezza sono gestiti dal sistema.

## Verifiche

I test Dart simulano il canale Android per consenso, rifiuto, nuova verifica dei permessi, errori e richieste concorrenti.
Sulla 0.2.1: analisi statica senza problemi e **17 test unit/widget superati**, di cui 8 dedicati al flusso di installazione.
Sulla 0.3.0: **27 test unit/widget superati** complessivi; gli 8 test del flusso APK restano inclusi.
La successiva compilazione APK ha verificato anche il codice Kotlin e le risorse Android; i test con canale simulato non sostituiscono la prova sul telefono.

Da verificare sul telefono:

- Permission prompt su Android 8+ con origine inizialmente non autorizzata.
- Ritorno con permesso concesso, negato e revocato.
- Apertura dell'installer tramite URI privata e lettura effettiva della copia APK.
- Annullamento da parte dell'utente e blocchi del sistema, senza falso messaggio di successo.
- Ricreazione dell'attività, spazio insufficiente e file eliminato/mancante.
- Conferma che l'APK rimanga nella vaschetta e che Salva continui a funzionare.

Per un'eventuale distribuzione sul Play Store, verificare separatamente le policy sul permesso REQUEST_INSTALL_PACKAGES.
