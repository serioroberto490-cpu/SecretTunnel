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

## Trasporto

HTTPS con certificato vincolato all'impronta associata e nessun redirect/proxy.

Porta TCP preferita: **45872**. Se occupata, viene scelta una porta libera, visibile nelle impostazioni e nell'invito.

Endpoint:

- `POST /v1/pair`: associazione tramite invito.
- `GET /v1/status`: stato/nome del dispositivo; richiede autorizzazione.
- `GET /v1/receipt/{id}`: ricevuta di un invio precedente; richiede autorizzazione.
- `POST /v1/file/{id}`: corpo binario in streaming; richiede autorizzazione.

Header autenticati: `Authorization: Bearer ...` e `X-Tunnel-Device`.
Header file: `X-Tunnel-Name` (UTF-8/base64url), `X-Tunnel-Sha256`, `Content-Length`.

Il destinatario scrive prima un file `.part`, verifica dimensione e SHA-256, rinomina il file e persiste i metadati prima di confermare.
Nomi remoti non sono mai usati come percorsi interni. Non si eseguono file automaticamente.

## Scoperta

La prima versione usa **broadcast UDP IPv4 sulla porta 45871**, non mDNS.
Ogni 8 secondi annuncia soltanto protocollo, impronta e porta.
Un annuncio non autorizza né autentica: per aggiornare l'indirizzo di un dispositivo già associato occorre una verifica TLS autenticata.

Anche gli ultimi indirizzi noti vengono verificati periodicamente. Lo stato offline scatta dopo circa 24 secondi senza una verifica riuscita.
Le verifiche di presenza non reinviano file.

Se il router blocca i broadcast, l'invito con indirizzo consente comunque l'associazione diretta.
Dopo un cambio di IP, se anche il broadcast è bloccato, può essere necessario associare nuovamente tramite un nuovo invito.

IPv6, Wi-Fi ospiti isolati e trasferimenti via Internet non sono coperti da questa versione.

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
