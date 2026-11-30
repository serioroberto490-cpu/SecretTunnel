# Collaudo

## Riconnessione LAN 0.4.8 build 13

- Il test su loopback riapre Tunnel con l'associazione salvata, lascia in
  attesa la verifica del vecchio indirizzo e riceve via UDP un annuncio
  compatibile con le versioni precedenti.
- Il nuovo indirizzo viene verificato e salvato; file trasferiti in entrambe
  le direzioni senza nuova bussata. Un rifiuto autenticato è segnalato senza
  eliminare il peer.
- La prova con il setup su un PC già configurato e l'altro dispositivo
  sulla sua versione precedente resta da fare.

## Interfaccia check mix 0.4.6 build 11

- 40 test Flutter superati, inclusi comparsa/scomparsa di «Ascolta mix»
  con la presenza VST3 rilevata via HTTPS e contatori richiudibili.
- Validator VST3 47/47 e CTest Release 3/3. La grafica nuova resta da
  verificare visivamente in REAPER.

## Buffer e transizioni REAPER 0.4.5 build 10

- Test JVM Android: prebuffer di circa due secondi, limite della coda, perdita
  isolata, ripresa dopo esaurimento e reset del ricampionatore.
- CTest Release: transizione non realtime breve recuperata senza riaprire
  la sessione; stato persistente interrompe il flusso con causa esplicita.
- Validator VST3: 47 controlli superati. Resta la prova REAPER/Android reale.

## Diagnostica check mix 0.4.3 build 8

- Test Dart: richiesta accettata, ricezione di pacchetti prima del playback,
  persistenza di contatori ed errore dopo la chiusura e azzeramento manuale.
- Analisi Flutter senza problemi; validatore VST3 47/47 e CTest Release 3/3.
- I contatori non attestano un segnale udibile. Ripetere la prova su REAPER e
  telefono fisici e confrontare i due pannelli prima di cambiare tecnologia.

## Diagnostica VST3/check mix 0.4.2 build 7

- Analisi Flutter senza problemi e 38 test Dart superati, inclusi errori
  specifici del controllo TLS e transizione grafica Android.
- Validator ufficiale VST3 47/47 e CTest Release 3/3.
- Editor reale caricato nel test: clic sulla porta, richiesta al component handler,
  nessun PRONTO prima della conferma del processore, ON/OFF, 44,1 kHz e prefetch.
- Seconda istanza reale: l'editor segnala bridge non disponibile invece di usare
  lo stato della prima istanza. Test nativo per diagnosi disabled/rate/realtime.
- Non è una diagnosi certa della precedente sessione dell'utente: l'errore HTTP
  generico ne nascondeva la causa. Ripetere con tutte le parti aggiornate.
- Rimangono collaudo grafico in REAPER fisico e prova acustica/Android schermo spento.

## Setup VST3 0.4.1 build 6

- Compilati nuovi APK debug, app Windows Release e plugin 0.4.1.
- Opzione VST3, destinazione personalizzata e dati precedenti testati con harness
  Inno isolato: percorso e selezione ricordati, sostituzione del plugin verificata.
- File bloccato e VST3 reale caricato in memoria rifiutati prima della copia,
  nessuna chiusura automatica della DAW.
- Deselezione non distruttiva e disinstallazione mirata verificate; file estranei
  mantenuti. I due test di pulizia runtime precedenti continuano a passare.
- Validator VST3 47/47 e CTest Release 3/3 superati; analisi Flutter senza
  problemi e 36 test Dart superati.
- Ancora necessario il collaudo GUI su PC utente e la prova acustica REAPER/Android.

## Ambiente

**Sviluppo 0.4.0+5:** prototipo check mix collegato, ancora da provare sul telefono.
Superati **36 test Dart unit/widget**, **4 test JVM Android**, **47 test del
validator VST3 ufficiale** e **3 test nativi CTest** (core, trasporto cifrato,
VST3 reale → bridge → UDP). Compilazione Kotlin e merge manifest riusciti.
Preparati con autorizzazione APK debug, setup Windows, ZIP portatile e VST3
Release nella cartella `dist/releases/v0.4.0/`. Firma Android originale verificata;
VST3 con CRT statico, licenze SDK incluse. Anche i tre CTest in configurazione
Release e la prova VST3 estratto dallo ZIP sono superati. Dettagli e limiti:
[`audio-mix-check.md`](audio-mix-check.md).
Runner Windows compilato; test nativo X/background rieseguito e superato dopo
la chiusura dell'istanza utente, inclusa ricezione TLS a finestra nascosta.
Non è una prova di riproduzione su Android né di caricamento in REAPER.

**Aggiornamento 0.3.0+4:** nuova associazione “Bussa”, con test SRP, consenso,
PIN errato, limite di tre tentativi, rifiuto, annullamento, scadenza, visibilità e recupero della risposta finale persa.
Analisi statica senza problemi e **27 test unit/widget superati**.
Trasferimenti bidirezionali verificati su HTTPS reale in loopback dopo il pairing con codice.
I test non sostituiscono la prova della scoperta broadcast e del pairing tra Android e Windows fisici.
APK Android debug e Windows release compilati dopo conferma dell'utente, con versione
0.3.0+4 e certificato Android originale verificati. Versione visibile anche nell'intestazione.
Pulizia del setup verificata con due installazioni harness isolate, senza registrare
Tunnel o modificare i suoi dati: inventario e fallback legacy, conservazione dei file
estranei e rifiuto di percorsi fuori dalla cartella. Resta da provare l'aggiornamento
completo dell'installazione reale. Il test nativo Windows in background non è stato
rieseguito per questa versione; il risultato precedente resta riferito alla 0.2.0.

**Aggiornamento 0.2.1+3:** analisi statica senza problemi e 17 test unit/widget superati, inclusi 8 test con canale Android simulato per l'installazione APK.
APK debug compilato dopo conferma dell'utente; firma v2 originale, versione/build e permesso REQUEST_INSTALL_PACKAGES verificati. Flusso delle autorizzazioni e lettura dell'URI ancora da provare sul telefono.
Gli esiti di build e test nativo Windows riportati sotto si riferiscono alla 0.2.0.

- Windows 11 x64, Flutter 3.50.0, Dart 3.14.0.
- Visual Studio 2022 con C++/ATL e Windows SDK.
- Android SDK 36, NDK 28.2.13676358, Java incluso in Android Studio.

## Verifiche automatiche

Per la versione **0.2.0**: **9 test unit/widget e un test nativo Windows superati**, analisi senza problemi,
build Windows release, APK Android debug e installer per utente riusciti.
Pacchetti e checksum creati in `artifacts/` (esclusa da Git).

### Verifiche della versione 0.2.0

Analisi senza problemi e **9 test unit/widget superati**.
Test aggiuntivo Windows nativo superato: invio di `WM_CLOSE` (lo stesso evento della X),
conferma finestra nascosta e icona presente, associazione TLS e trasferimento reale su loopback
mentre la finestra resta nascosta.
Il test usa identità/directory temporanee e non modifica le associazioni dell'utente.
Non sostituisce la prova fisica tra due PC.
La cartella `test-pc/Release` è aggiornata alla versione 0.2.0+2 ed esclusa da Git.

La suite usa connessioni HTTPS reali su loopback e directory temporanee isolate.
Non si tratta di prove tra due dispositivi fisici.

Copertura:

- selezione “Tutti” senza i dispositivi offline;
- pulizia disabilitata su una vaschetta vuota;
- normalizzazione dei nomi e rifiuto di inviti malformati;
- associazione monouso, trasferimento e contenuto ricevuto;
- token distinti per le due direzioni;
- conferme perse, deduplica e ricevute conservate dopo “Pulisci”;
- persistenza di identità, nome e vaschetta dopo riavvio;
- revoca dell'associazione;
- rifiuto di un certificato diverso dall'impronta dell'invito;
- token errato e hash non corrispondente;
- quota piena, tentativo fallito, aumento quota e nuovo tentativo manuale;
- nomi file uguali in invii intenzionalmente distinti;
- coda persistente, file vuoto e indipendenza dall'originale dopo accodamento.
- firma “RS ecosystem” presente e centrata nelle quattro sezioni, sopra la navigazione su schermo telefonico.

Eseguire:

```powershell
.\scripts\verify.ps1 -BuildWindows -BuildAndroid
.\scripts\package.ps1
```

## Smoke test Windows effettuato

- Avvio dell'eseguibile release: finestra “Tunnel — scambio locale”.
- Inizializzazione reale del secure storage e dell'identità locale.
- Servizio HTTPS attivo.
- Richiesta senza credenziali: HTTP 401, “Dispositivo non autorizzato”.
- Chiusura finestra: il processo resta in esecuzione grazie all'area di notifica.
- Circa 116 MB di working set e 157 MB di memoria privata in una singola rilevazione a finestra aperta.

La rilevazione di memoria non è un benchmark; CPU a riposo, consumo Android e comportamento minimizzato prolungato non sono ancora misurati.
L'istanza aperta dallo smoke test è stata chiusa per aggiornare la build.

## Da verificare sui dispositivi dell'utente

1. Consenso firewall su una rete privata Windows.
2. Scansione del QR Android → Windows, poi associazione Windows → Windows tramite invito testuale.
3. Scoperta automatica, chiusura/riapertura e cambi di indirizzo IP.
4. Invio di PDF, foto e file grande in entrambe le direzioni.
5. Condivisione da galleria e gestore file Android verso Tunnel.
6. Apertura e salvataggio su app esterna/selettore documenti Android.
7. Trascinamento di file su Windows.
8. Invio multiplo con un destinatario che si disconnette.
9. Pulizia locale: copie esportate e originali devono restare intatti.
10. Avvio automatico Windows, disattivazione e uscita dal menu nell'area di notifica.
11. Due dispositivi aggiornati: porte sconosciute, Bussa, Accetta, codice mostrato a chi bussa e inserito dal destinatario.
12. Visibilità disattivata, rifiuto, scadenza, tre codici errati e rete ospiti isolata; QR/inviti restano disponibili.

## Limiti noti

- Plugin `desktop_drop` sulla serie 0.8 per compatibilità con `file_selector`: la build Android segnala la futura migrazione al Kotlin integrato.
- Identificativo Android ancora provvisorio e firma debug: non è un rilascio pubblico.
- Nessuna notifica di sistema configurata; ricezione visibile nella vaschetta e avviso nell'app, senza suoni.
- Nessun audit di sicurezza indipendente.
- Installer, aggiornamento/disinstallazione e trascinamento verso Esplora file richiedono anche collaudo manuale su PC pulito; vedere `installer-windows.md`.
