# Architettura proposta

Questo documento distingue i vincoli concordati dalle scelte tecniche ancora da validare.
Non descrive funzionalità già implementate.

**Aggiornamento implementazione:** la prima versione funzionale è ora nei sorgenti.
Per le decisioni effettive e i limiti correnti vedere [protocollo-lan.md](protocollo-lan.md):
broadcast UDP IPv4 (non mDNS), TLS con impronta vincolata all'invito, token bidirezionali e vaschetta persistente.
Le sezioni seguenti conservano il ragionamento progettuale iniziale.

## Vincoli

- Comunicazione diretta in LAN senza servizi Internet.
- Ogni app gestisce internamente ascolto e invio: nessun server separato.
- Supporto Android e Windows.
- Trasferimenti cifrati e limitati ai dispositivi associati.
- Memoria e CPU ridotte, soprattutto a riposo.
- Nessun caricamento integrale di file grandi in RAM.

## Componenti logici

1. **Identità e fiducia:** identità locale, associazioni, revoca e nomi visibili.
2. **Scoperta locale:** elenco dei dispositivi e aggiornamento della raggiungibilità.
3. **Trasporto:** autenticazione, streaming dei file, avanzamento ed esiti.
4. **Vaschetta:** file privati, metadati, esportazione e pulizia.
5. **Interfaccia:** destinatari, invio, ricevuti e impostazioni.
6. **Integrazioni native:** condivisione Android, selettori, area di notifica e avvio Windows.

## Scoperta e associazione

Proposta da verificare: scoperta tramite mDNS/DNS-SD, con associazione esplicita tramite QR code.
La scoperta segnala candidati: non autorizza trasferimenti.

Il QR dovrà legare il dispositivo a un'identità verificabile, con un segreto temporaneo o una conferma equivalente.
Non considerare sicuro un dispositivo soltanto perché possiede un dato nome o indirizzo IP.
Non progettare protocolli crittografici proprietari.

Prevedere una procedura manuale locale quando la scoperta multicast è bloccata.
L'interfaccia deve spiegare possibili blocchi dovuti a firewall e isolamento Wi-Fi.

## Trasporto e affidabilità

Proposta da verificare: canale TLS con autenticazione legata alle identità associate.
Librerie e protocollo applicativo verranno scelti dopo una prova sulle due piattaforme.

- Trasferire i dati a blocchi con memoria limitata.
- Distinguere stato per invio, file e destinatario.
- Usare identificativi degli invii per evitare duplicazioni nei tentativi manuali.
- Scrivere i file incompleti in un'area temporanea.
- Pubblicare nella vaschetta soltanto dopo verifica di dimensione e integrità.
- Confermare la ricezione soltanto dopo il completamento locale.
- Gestire timeout, spazio esaurito, revoca, disconnessione e annullamento.
- Non ritentare automaticamente dopo un errore.

## Archiviazione e sicurezza

- Identità e segreti nel meccanismo sicuro offerto dal sistema operativo.
- Vaschetta in una directory privata dell'app, fuori dal repository.
- Usare identificativi locali come nomi di archiviazione; trattare i nomi ricevuti come dati non attendibili.
- Bloccare path traversal e sovrascritture arbitrarie.
- Validare dimensioni e metadati; limitare trasferimenti simultanei e controllare lo spazio libero.
- Non eseguire né aprire automaticamente i file ricevuti.
- Esportazione e apertura tramite strumenti e permessi della piattaforma.
- Nessuna telemetria o dipendenza da servizi esterni prevista.

## Tecnologia scelta: Flutter e Dart

Un solo progetto in `apps/tunnel/` con target Android e Windows.

Motivazioni:

- interfaccia e logica condivise, senza mantenere due applicazioni indipendenti;
- supporto ufficiale per Android e Windows desktop;
- grafica personalizzata adatta alle porte illustrate, senza scene 3D;
- applicazione compilata senza incorporare un browser;
- possibilità di integrare funzionalità native tramite plugin o platform channel.

Il compromesso è il costo del motore Flutter: non è necessariamente l'opzione con meno memoria o il pacchetto più piccolo rispetto a due app native essenziali.
L'obiettivo è un buon equilibrio tra consumi, manutenzione e identità grafica, non dichiarare prestazioni non misurate.

### Impostazione iniziale

- Dart per modelli, stati, gestione della vaschetta e orchestrazione dei trasferimenti.
- Flutter per schermate e grafica statica riutilizzabile.
- Integrazioni native mirate per condivisione, accesso ai file, identità sicure, area di notifica e avvio automatico.
- Poche dipendenze selezionate dopo verifica di manutenzione e supporto di entrambe le piattaforme.
- Nessun backend remoto e nessun motore web.
- Nessuna scelta anticipata di librerie crittografiche o di scoperta prima della relativa verifica.

### Verifica di leggerezza

Misurare memoria, CPU a riposo, tempi di avvio e dimensione dei pacchetti con un prototipo.
Valutare i consumi su build release; usare la modalità profile per indagare problemi di prestazioni.
Evitare timer frequenti, lettura completa dei file in RAM e ridisegni continui.
Verificare separatamente finestra aperta e app Windows nell'area di notifica.

Riferimenti ufficiali consultati:

- https://docs.flutter.dev/platform-integration/desktop
- https://docs.flutter.dev/architectural-overview
