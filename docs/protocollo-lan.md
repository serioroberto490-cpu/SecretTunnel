# Protocollo LAN v1

Implementazione iniziale in `apps/tunnel/lib/core/tunnel_service.dart`.
Non è un protocollo sottoposto ad audit esterno.

## Identità e associazione

- Certificato TLS RSA 2048 autogenerato al primo avvio; creazione fuori dall'isolate dell'interfaccia.
- Identità del dispositivo: SHA-256 del certificato DER.
- Chiave privata, nome e credenziali delle associazioni nel secure storage del sistema.
- Invito `tunnel://pair?...` con indirizzo IPv4, porta, impronta del certificato e segreto casuale a 256 bit.
- Invito presentato come QR o testo copiabile, valido 5 minuti e consumabile una sola volta.
- Il dispositivo che importa l'invito verifica il certificato indicato prima di trasmettere il segreto.
- Prima di accettare l'associazione, il dispositivo che mostra l'invito verifica anche il certificato del richiedente tramite una connessione TLS inversa.
- L'invito è una credenziale: mostrarlo o incollarlo solo tra dispositivi controllati dall'utente.
- Associazione bidirezionale: token indipendenti per autorizzare ciascuna direzione.
- Revoca locale immediata dell'autorizzazione a ricevere da quel dispositivo.
- Se la risposta di associazione si perde, generare un nuovo invito e ripetere l'associazione.

Non sono richiesti account, certificati pubblici, porte aperte sul router o servizi Internet.

### Associazione “Bussa”

1. Con la visibilità attiva, i dispositivi sconosciuti compaiono nel Corridoio
   e in **Impostazioni → Dispositivi → Cerca nella rete**.
2. Chi bussa apre una richiesta al certificato annunciato. Il destinatario accetta o rifiuta.
3. Solo dopo l'accettazione, il destinatario mostra il PIN monouso a quattro cifre.
   Il codice va digitato sul dispositivo che ha bussato.
4. Chi ha bussato verifica il PIN con SRP-6a di PointyCastle: gruppo RFC 5054 a 3072 bit, SHA-256, sale casuale a 256 bit.
5. Entrambi verificano le prove SRP. La relativa identità di protocollo comprende versione, richiesta casuale e impronte TLS di entrambi i dispositivi, in ordine.
6. Dalla chiave SRP vengono derivati con HMAC-SHA256 due token distinti per le due direzioni. Le impronte diventano fidate solo dopo la verifica.

Il PIN e il verificatore SRP non vengono trasmessi; PIN, verificatore, prove e sessione non vengono salvati su disco.
Le operazioni SRP più pesanti avvengono fuori dall'isolate dell'interfaccia.
Tutte le chiamate sono HTTPS vincolate all'impronta: prima dell'associazione questa è ancora **non fidata**;
la fiducia deriva dal PIN comunicato tra i propri dispositivi e dalla verifica SRP, non dall'annuncio o dal nome.
Non sostituisce un audit crittografico indipendente, che non è stato effettuato.

Limiti: una richiesta attiva per dispositivo, almeno 30 secondi tra nuove richieste ricevute,
massimo tre challenge/prove per bussata, scadenza entro due minuti.
Un'interruzione nella risposta finale consente un nuovo tentativo esplicito della stessa prova entro la scadenza,
finché la sessione non viene chiusa. Un'interruzione dopo che un lato ha già salvato l'associazione può lasciare
un'associazione unilaterale: se non recuperabile, revocarla prima di riprovare o usare QR/invito.
Nessun invio di file viene autorizzato dal semplice consenso alla bussata.

“Rendimi visibile ai nuovi dispositivi” è attivo inizialmente e viene conservato nelle impostazioni.
Disattivarlo annulla le bussate e nasconde il nome nei broadcast, senza interrompere le associazioni già autorizzate.
Non è una modalità invisibile: impronta e porta continuano a essere annunciate per ritrovare i dispositivi associati.

## Trasporto

HTTPS con certificato vincolato all'impronta associata e nessun redirect/proxy.

Porta TCP preferita: **45872**. Se occupata, viene scelta una porta libera, visibile nelle impostazioni e nell'invito.

Endpoint:

- `POST /v1/pair`: associazione tramite invito.
- `POST /v2/knock/{request,status,cancel,challenge,proof}`: consenso e autenticazione SRP della bussata; nessun accesso ai file. Richiede entrambe le app aggiornate.
- `GET /v1/status`: stato/nome del dispositivo; richiede autorizzazione.
- `GET /v1/receipt/{id}`: ricevuta di un invio precedente; richiede autorizzazione.
- `POST /v1/file/{id}`: corpo binario in streaming; richiede autorizzazione.
- `POST /v1/mix/start` e `/v1/mix/stop` (prototipo 0.4.0): controllo audio
  autenticato, chiavi effimere e ID di sessione. Non accettano connessioni anonime.

Header autenticati: `Authorization: Bearer ...` e `X-Tunnel-Device`.
Header file: `X-Tunnel-Name` (UTF-8/base64url), `X-Tunnel-Sha256`, `Content-Length`.

Il destinatario scrive prima un file `.part`, verifica dimensione e SHA-256, rinomina il file e persiste i metadati prima di confermare.
Nomi remoti non sono mai usati come percorsi interni. Non si eseguono file automaticamente.

## Scoperta

La prima versione usa **broadcast UDP IPv4 sulla porta 45871**, non mDNS.
Ogni 8 secondi annuncia protocollo, impronta e porta; con visibilità attiva aggiunge nome e supporto “Bussa”.
Un annuncio non autorizza né autentica: per aggiornare l'indirizzo di un dispositivo già associato occorre una verifica TLS autenticata.
La ricerca invia subito una richiesta di presenza sulla stessa LAN. Il nuovo
indirizzo, una volta autenticato, viene salvato senza cambiare associazione.
Due dispositivi con lo stesso nome ma impronte diverse restano distinti.
Un indirizzo appena annunciato può essere verificato anche mentre è in corso
la verifica dell'indirizzo salvato. Una risposta tardiva del vecchio indirizzo
non modifica lo stato di quello nuovo. Un rifiuto delle credenziali dopo TLS
verificato è mostrato separatamente dallo stato offline nelle Impostazioni.
I dispositivi sconosciuti sono elencati separatamente, senza token né permessi; massimo 64 candidati, rimossi dopo circa 24 secondi senza annunci.
Versioni precedenti continuano a usare QR/inviti e non compaiono come nuove porte “Bussa”.

Anche gli ultimi indirizzi noti vengono verificati periodicamente. Lo stato offline scatta dopo circa 24 secondi senza una verifica riuscita.
Le verifiche di presenza non reinviano file.

Se il router blocca i broadcast, l'invito con indirizzo consente comunque l'associazione diretta.
Dopo un cambio di IP, se anche il broadcast è bloccato, può essere necessario associare nuovamente tramite un nuovo invito.

IPv6, Wi-Fi ospiti isolati e trasferimenti via Internet non sono coperti da questa versione.

## Audio live sperimentale (0.4.0)

Il controllo riusa HTTPS con pinning e token dei dispositivi associati.
Il PCM non usa gli endpoint file: viaggia su socket UDP IPv4 nativi con porte
effimere, AES-256-GCM e chiavi nuove per ogni sessione.
Avvio esplicito dal ricevitore e sorgente VST abilitata; nessun ascolto alla sola
scoperta o associazione. Nessun audio viene registrato nella vaschetta.

Durante un check i nuovi file sulla stessa coppia sono rinviati; alla fine
serve **Riprova**. La risposta autenticata delle ricevute può includere
`audioBusy: true`; una POST file diretta sulla coppia protetta riceve HTTP 423.
I peer precedenti ignorano il campo nuovo ma non possono superare il gate della POST.

Dettagli, limiti e test: [audio-mix-check.md](audio-mix-check.md).
Si tratta di un protocollo applicativo sperimentale non sottoposto ad audit;
il collaudo REAPER/Android fisico deve ancora essere effettuato.

## Archiviazione

Directory privata sotto l'application support directory della piattaforma:

```text
tunnel-v1/
  instance.lock       Protegge da avvii simultanei sullo stesso profilo
  state.json          Metadati vaschetta, coda e ricevute
  inbox/              File ricevuti, nominati con identificativi interni
  outbox/             Copie dei file in attesa di consegna
  drafts/             Copie temporanee dei file non ancora inviati
  opened/             Copie con estensione per apertura esplicita
```

Non copiare questa directory sugli altri PC: ciascuna installazione deve avere la propria identità.
Per distribuire Windows copiare solo la cartella della build `Release`.

## Coda e pulizia

- Un tentativo per file/destinatario ad ogni comando esplicito di invio o nuovo tentativo.
- Nuovi invii non ritentano quelli vecchi in errore.
- “Riprova” salta i destinatari già confermati.
- Prima di ritrasmettere, si consulta la ricevuta remota: una conferma persa non crea duplicati.
- Le ricevute sopravvivono alla pulizia: un retry non ripristina file che il destinatario ha già eliminato.
- Un nuovo invio intenzionale dello stesso file ha un identificativo diverso e può essere ricevuto.
- Originali e copie esportate non vengono eliminati da Tunnel.
- Le copie in uscita vengono rimosse dopo la consegna a tutti o la rimozione esplicita dell'invio.
- File in preparazione non ancora inviati non sopravvivono al riavvio.

## Limiti di protezione iniziali

- Massimo 10 GiB per file.
- Vaschetta predefinita 10 GiB, modificabile nelle impostazioni.
- Massimo due ricezioni contemporanee e invii seriali.
- Timeout di connessione, inattività e trasferimento.
- File letti/scritti a blocchi; nessun caricamento integrale di file grandi in RAM.
- La quota non riserva spazio fisico sul disco: uno spazio insufficiente fa fallire il trasferimento e non produce un elemento ricevuto completo.
- Non si effettua scansione antivirus: aprire soltanto file attendibili.
- Il secure storage protegge chiavi e token, non cifra ulteriormente il contenuto della vaschetta sul disco.
