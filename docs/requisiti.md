# Requisiti

## Ambito

- Android e PC Windows sulla stessa rete locale Wi-Fi o Ethernet.
- Funzionamento anche senza accesso a Internet.
- Nessun servizio centrale da installare, account o archivio cloud.
- File e foto selezionati manualmente; nessuna sincronizzazione di cartelle.
- Reti ospiti con isolamento client e firewall possono impedire la comunicazione.

## Identità e associazione

- Ogni installazione ha un'identità tecnica stabile distinta dal nome visibile.
- Nelle impostazioni si può modificare il nome del dispositivo, denominato “Bagno”.
- Dispositivi con lo stesso nome non devono essere confusi.
- Associazione iniziale esplicita, preferibilmente tramite QR code.
- Solo dispositivi autorizzati possono inviare nella vaschetta.
- Deve essere possibile revocare un'associazione.

## Invio

1. L'utente aggiunge file o foto.
2. Sceglie uno o più destinatari disponibili, oppure “Tutti”.
3. Aziona il comando di invio, rappresentato dallo sciacquone.
4. L'app mostra avanzamento ed esito per ciascun destinatario.

“Tutti” seleziona i dispositivi disponibili al momento dell'invio, escluso il mittente.

Viene eseguito un solo tentativo per destinatario. Se il destinatario non è raggiungibile o il trasferimento fallisce:

- mostrare un avviso;
- mantenere l'elemento in stato di attesa/errore;
- non riprovare automaticamente;
- offrire “Riprova” e “Annulla”.

Un nuovo tentativo non deve reinviare ai destinatari che hanno già ricevuto lo stesso invio.
Se il file sorgente non è più accessibile, chiedere di selezionarlo di nuovo.

## Ricezione e vaschetta

- Ricezione automatica dai dispositivi già autorizzati, mentre l'app è disponibile.
- I file completi vengono conservati nell'area privata dell'app, non esportati automaticamente.
- Ogni elemento mostra almeno nome, dimensione, mittente e stato.
- È possibile aprire un file con un'app esterna, salvarne una copia altrove o eliminarlo.
- “Salva” esporta una copia; la copia temporanea resta nella vaschetta fino alla pulizia.
- “Pulisci” richiede conferma ed elimina tutti gli elementi completati presenti nella vaschetta locale.
- Nessuna cancellazione sul mittente, sugli altri dispositivi o delle copie già esportate.
- I trasferimenti in corso vanno annullati esplicitamente: non vengono eliminati silenziosamente da “Pulisci”.
- La vaschetta occupa spazio reale sul dispositivo; mostrarne l'occupazione.

## Comportamento per piattaforma

### Android

- Per la prima versione è sufficiente aprire l'app per ricevere.
- Nessuna promessa di ricezione ad app chiusa o schermo spento.
- Invio dal menu di condivisione di Android e dal selettore file.
- Se l'app viene sospesa durante un trasferimento, gestire l'interruzione senza mostrare file incompleti come ricevuti.

### Windows

- Permanenza nell'area di notifica, pronta a ricevere.
- Avvio automatico previsto, con interruttore nelle impostazioni e consenso trasparente.
- Chiudere la finestra può lasciare attiva l'app nell'area di notifica; “Esci” la termina.
- Consumi ridotti quando inattiva; nessun rendering animato continuo.

## Interfaccia

- Tema tubature, scarichi e corridoio di bagni di una stazione di servizio malandata.
- Offline: porta chiusa, scura, più inquietante e non selezionabile.
- Disponibile: porta semiaperta, luce fioca, meno inquietante e selezionabile.
- Selezionata: indicatore evidente, non basato soltanto sul colore.
- Nomi e stati testuali sempre leggibili.
- Nessun suono.
- Animazioni pochissime, brevi e non indispensabili; rispettare la riduzione movimento del sistema.

## Fuori dalla prima versione

- Trasferimenti via Internet, relay e cloud.
- Sincronizzazione automatica.
- Ricezione Android sempre attiva in background.
- Cancellazione remota.
- Ripresa automatica dei trasferimenti interrotti.
