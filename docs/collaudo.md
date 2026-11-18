# Collaudo

## Ambiente

- Windows 11 x64, Flutter 3.50.0, Dart 3.14.0.
- Visual Studio 2022 con C++/ATL e Windows SDK.
- Android SDK 36, NDK 28.2.13676358, Java incluso in Android Studio.

## Verifiche automatiche

Ultima esecuzione completata: **9 test unit/widget e un test nativo Windows superati**, analisi senza problemi,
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

## Limiti noti

- Plugin `desktop_drop` sulla serie 0.8 per compatibilità con `file_selector`: la build Android segnala la futura migrazione al Kotlin integrato.
- Identificativo Android ancora provvisorio e firma debug: non è un rilascio pubblico.
- Nessuna notifica di sistema configurata; ricezione visibile nella vaschetta e avviso nell'app, senza suoni.
- Nessun audit di sicurezza indipendente.
- Installer, aggiornamento/disinstallazione e trascinamento verso Esplora file richiedono anche collaudo manuale su PC pulito; vedere `installer-windows.md`.
