# Interfaccia: il corridoio

## Direzione visiva

Illustrazione statica scura e industriale: cemento, piastrelle crepate, tubature e metallo usurato.
Palette predominante blu notte, acciaio e azzurro freddo: fondo `#0c1422`, accento `#78bfff`.
Le porte disponibili lasciano intravedere luce azzurra; le porte offline restano blu scuro e spente.
Pareti a mattonelle scure con fughe profonde, crepe ramificate e tubature ai bordi.
Le porte hanno cardini ossidati, graffi e crepe. Tutto è disegnato staticamente in vettoriale, senza risorse online.
Icona: gabinetto stilizzato, riconoscibile anche nell'area di notifica.
Ogni dispositivo è una porta di bagno di una stazione di servizio malandata.

Usare poche risorse grafiche riutilizzabili e leggere. Evitare scene 3D, video, particelle, neon animati e rendering continuo.
Nessun suono, inclusi invio, ricezione ed errori.

## Schermate

### 1. Corridoio / Invio

- Stato della connessione locale.
- Porte dei dispositivi associati, con targhetta del “Bagno”.
- Stato testuale “Disponibile” o “Offline”.
- Porte offline visibili ma non selezionabili.
- Selezione singola o multipla e comando separato “Tutti”.
- Zona di aggiunta file; trascinamento su Windows.
- Elenco file pronti e dimensione totale.
- Pulsante sciacquone per inviare, disabilitato senza file o destinatari.
- Avanzamento essenziale, senza animazione decorativa obbligatoria.

### 2. Vaschetta

- Elenco dei file completati, con mittente, dimensione e data.
- Occupazione totale della vaschetta.
- Azioni “Apri”, “Salva” ed “Elimina”.
- Pulsante “Pulisci” con conferma e indicazione dello spazio liberabile.
- Eventuali trasferimenti in corso separati dagli elementi ricevuti.

### 3. Attività

- Invii e ricezioni con stato per destinatario.
- Errori comprensibili e azioni “Riprova” / “Annulla”.
- Nessun tentativo automatico ripetuto.

### 4. Impostazioni

- Nome del dispositivo: “Nome del Bagno”.
- Associa nuovo dispositivo e mostra le associazioni esistenti.
- Revoca un dispositivo.
- Avvio automatico su Windows.
- Informazioni sulla vaschetta e connessione locale.

## Accessibilità e prestazioni

- Firma testuale esatta “RS ecosystem”, centrata a fondo schermata, piccola e nel colore secondario del tema.
- La firma occupa spazio proprio nel layout, con margini e area sicura; non sovrapposta a contenuti o navigazione.
- Presente anche nelle schermate di avvio/errore e scansione QR. Nessun link o risorsa online.

- Non usare solo colore o illuminazione per indicare gli stati.
- Testi leggibili sul fondo scuro, focus visibile e comandi utilizzabili da tastiera su Windows.
- Supportare dimensioni testo del sistema e descrizioni accessibili dei pulsanti.
- Disposizione adattabile al telefono e alla finestra desktop.
- Nessuna richiesta di rete causata da un'animazione.
- Una schermata inattiva non deve continuare a ridisegnarsi.
