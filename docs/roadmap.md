# Roadmap

## Stato attuale

Prima implementazione funzionale delle fasi 2–5 nei sorgenti; 9 test unit/widget e un test nativo Windows superati, build Android/Windows e installer riusciti.
La priorità successiva è la prova tra un telefono Android e un PC Windows fisici.
Scoperta broadcast, firewall, menu di condivisione, scanner QR e comportamento nell'area di notifica richiedono verifica sul dispositivo.
La grafica resta quella blu del prototipo; niente suoni o animazioni decorative.

## 1. Prova minima Flutter

- Tecnologia selezionata: Flutter e Dart per Android e Windows.
- Verificare toolchain e documentazione corrente.
- Provare finestra Windows, area di notifica e pagina Android.
- Misurare memoria, CPU a riposo, avvio e dimensione dei pacchetti.
- Validare il compromesso prestazioni/manutenzione prima di sviluppare tutte le funzionalità.

## 2. Collegamento locale sicuro

- Identità persistente e nome “Bagno”.
- Associazione e revoca.
- Scoperta LAN e stato disponibile/offline.
- Trasferimento autenticato di un singolo file su rete isolata da Internet.

## 3. Vaschetta

- Archiviazione privata e verifica integrità.
- Elenco, apertura, esportazione ed eliminazione.
- Pulizia locale con conferma.
- Gestione file incompleti e spazio insufficiente.

## 4. Invio completo

- Più file e destinatari.
- “Tutti” limitato ai dispositivi disponibili.
- Esito per destinatario, un tentativo e nuovo tentativo solo manuale.
- Nessun duplicato sui destinatari già serviti.

## 5. Integrazione e veste grafica

- Condivisione Android.
- Trascinamento, area di notifica e avvio automatico Windows.
- Corridoio di porte statiche, stati chiari e grafica leggera.
- Nessun suono; animazioni minime.

## Verifiche prima della prima versione

- Android ↔ Windows e Windows ↔ Windows.
- Wi-Fi ↔ Wi-Fi e Wi-Fi ↔ Ethernet sullo stesso router.
- Funzionamento con accesso Internet assente.
- Destinatario offline, disconnessione a metà invio e app Android sospesa.
- File grandi, vuoti, con nomi uguali, caratteri Unicode e nomi non sicuri.
- Un invio a più destinatari con successo parziale.
- “Pulisci” non elimina sorgenti, copie salvate o file su altri dispositivi.
- Un dispositivo non associato o revocato non può depositare file.
- Chiusura e riavvio senza mostrare file incompleti come ricevuti.
- Nessun suono e nessuna attività grafica continua a riposo.
