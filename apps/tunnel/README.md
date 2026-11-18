# Tunnel — prima implementazione funzionale

Flutter 3.50+ / Dart 3.14+, Android e Windows.

## Funzionalità implementate nei sorgenti

- Nome del “Bagno” e associazioni persistenti nel secure storage.
- Inviti QR e testo, monouso e validi 5 minuti; scanner QR su Android.
- Scoperta IPv4 dei dispositivi già associati e verifica di disponibilità.
- Invio a destinatari selezionati o a tutti quelli disponibili.
- Trasferimento HTTPS con certificato verificato tramite impronta e autorizzazione.
- Streaming, SHA-256, progressi, coda persistente e nuovo tentativo manuale.
- Vaschetta privata con apertura, esportazione, eliminazione e pulizia locale.
- Limite vaschetta configurabile.
- Menu di condivisione Android e “Salva con nome” tramite selettore di sistema.
- Trascinamento Windows, area di notifica e avvio automatico facoltativo.
- Nessun suono; grafica blu senza animazioni decorative.

Verificati 8 test automatici, analisi statica, build Windows release e APK Android debug.
Resta da effettuare la prova tra dispositivi fisici. Non confondere vecchie build dimostrative con questa implementazione.

## Sviluppo

Su Windows attivare Modalità sviluppatore per i collegamenti simbolici dei plugin.
Servono inoltre Visual Studio con C++/ATL e Windows SDK; per Android servono SDK e Java.

```powershell
flutter doctor -v
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build windows --release
flutter build apk --debug
```

Output:

- Windows: `build/windows/x64/runner/Release/` (copiare tutta la cartella).
- Android: `build/app/outputs/flutter-apk/app-debug.apk`.

L'identificativo Android è ancora quello di sviluppo `com.example.tunnel`.
Il pacchetto APK debug non è una release firmata per distribuzione pubblica.

## Prima prova

1. Collegare i dispositivi alla stessa rete locale.
2. Su Windows autorizzare Tunnel nel firewall soltanto per la rete privata.
3. Aprire Tunnel su entrambi i dispositivi.
4. Impostazioni → nome del “Bagno”.
5. Su un dispositivo: “Mostra invito”; scegliere l'indirizzo della rete condivisa se ce ne sono più di uno.
6. Sull'altro: “Scansiona QR” (Android) oppure “Incolla invito”.
7. Selezionare la porta del dispositivo disponibile, aggiungere un piccolo file e inviare.
8. Sul destinatario verificare la vaschetta, salvarne una copia e provare “Pulisci”.

Se il destinatario non è disponibile, non viene selezionato da “Tutti”.
Se scompare durante l'invio, il tentativo termina con avviso; non ci sono nuovi tentativi automatici.

## Windows

Con il supporto all'area di notifica attivo, chiudere la finestra lascia Tunnel in esecuzione.
Usare “Esci” nel menu dell'icona per terminarlo.
L'avvio automatico è disabilitato finché non viene attivato nelle impostazioni.
Se si sposta la cartella della build, disattivare e riattivare l'opzione per aggiornare il percorso.

## Android

Tenere l'app aperta per ricevere; non è previsto un servizio permanente in background.
La fotocamera serve soltanto alla scansione esplicita del QR.
Il lettore QR è incluso nell'APK: non richiede download al primo utilizzo.
Il salvataggio esterno viene scelto dall'utente; non sono richiesti permessi generali di accesso ai file.

## Rete e sicurezza

Vedere [protocollo LAN](../../docs/protocollo-lan.md).
Non disattivare il firewall e non aprire porte sul router.
La prima versione non supporta Internet né reti IPv6-only.
