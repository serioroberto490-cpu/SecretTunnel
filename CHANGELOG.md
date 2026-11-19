# Changelog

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
