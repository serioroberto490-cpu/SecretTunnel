# Tunnel — prima implementazione funzionale

Pre-release: 0.4.8 build 13 per Android, Windows e VST3.
Pacchetti in `dist/releases/v0.4.8/` dalla root; versioni precedenti separate.
Il [check mix](../../docs/audio-mix-check.md) è collegato nei sorgenti, con VST3,
trasporto LAN cifrato e player Android a schermo spento; resta il collaudo fisico.
APK Android debug, setup Windows, ZIP portatile e VST3 Release compilati.
Il setup può installare e aggiornare anche il VST3, ricordando il percorso scelto.
Distribuzione privata: [note della versione](../../docs/releases/v0.4.8.md)
e [istruzioni di prova](../../docs/releases/ISTRUZIONI-v0.4.8.md).
La versione compare nell'intestazione e nelle Impostazioni.

Flutter 3.50+ / Dart 3.14+, Android e Windows.

## Funzionalità implementate nei sorgenti

- Nome del “Bagno” e associazioni persistenti nel secure storage.
- Inviti QR e testo, monouso e validi 5 minuti; scanner QR su Android.
- Scoperta IPv4 dei dispositivi già associati e delle nuove porte “Da associare · Bussa”.
- Ricerca LAN in **Impostazioni → Dispositivi**; gli indirizzi delle associazioni riconosciute si aggiornano automaticamente.
- Bussata con consenso e PIN a quattro cifre mostrato al destinatario, da inserire sul dispositivo che ha bussato; SRP-6a, scadenza entro due minuti e massimo tre tentativi.
- Visibilità ai nuovi dispositivi configurabile; il nome LAN non prova l'identità.
- Prototipo check mix: VST3 Windows → PCM float stereo 48 kHz → Android,
  UDP AES-GCM, buffer di rete, servizio media e Stop silenzioso dalla notifica.
- Invio a destinatari selezionati o a tutti quelli disponibili.
- Trasferimento HTTPS con certificato verificato tramite impronta e autorizzazione.
- Streaming, SHA-256, progressi, coda persistente e nuovo tentativo manuale.
- Vaschetta privata con apertura, esportazione, eliminazione e pulizia locale.
- Limite vaschetta configurabile.
- Menu di condivisione Android e “Salva con nome” tramite selettore di sistema.
- Trascinamento Windows, area di notifica e avvio automatico facoltativo.
- Trascinamento nativo in uscita dalla vaschetta verso Desktop/Esplora file, solo copia.
- Gestione nativa della X: finestra nascosta, ricezione attiva. Uscita reale dal menu dell'icona.
- Istanza singola Windows e icona del gabinetto stilizzato.
- Nessun suono; grafica blu senza animazioni decorative.

Per la 0.4.8 sono stati verificati analisi statica, 42 test Flutter, build Windows Release
e APK Android debug. Lo [stato del progetto](../../docs/STATO-PROGETTO.md) distingue
i controlli automatizzati dalle prove fisiche ancora aperte.

## Sviluppo

Su Windows attivare Modalità sviluppatore per i collegamenti simbolici dei plugin.
Servono inoltre Visual Studio con C++/ATL e Windows SDK; per Android servono SDK e Java.
Vedi [Sviluppo](../../docs/SVILUPPO.md) per prerequisiti e avvio da un clone pulito.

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
5. Abilitare “Rendimi visibile ai nuovi dispositivi”; nel corridoio di un dispositivo selezionare la nuova porta e premere “Bussa”.
6. Sul dispositivo che riceve la bussata premere “Accetta”; inserire il codice
   mostrato lì **sul dispositivo che ha bussato**. Per il nuovo flusso servono
   entrambe le app aggiornate.
7. Selezionare la porta del dispositivo disponibile, aggiungere un piccolo file e inviare.
8. Sul destinatario verificare la vaschetta, salvarne una copia e provare “Pulisci”.

Se il destinatario non è disponibile, non viene selezionato da “Tutti”.
Se scompare durante l'invio, il tentativo termina con avviso; non ci sono nuovi tentativi automatici.
In alternativa usare “Mostra invito” e “Scansiona QR” (Android) o “Incolla invito”.
Se ci sono più indirizzi, scegliere quello della rete condivisa.
Versioni precedenti non offrono “Bussa”: per provarlo aggiornare entrambi i dispositivi.

## Windows

Chiudere la finestra lascia Tunnel in esecuzione: `WM_CLOSE` viene intercettato nel runner nativo prima della distruzione del motore Flutter.
Usare “Esci” nel menu dell'icona per terminarlo.
Se Windows non permette di creare l'icona, la X riduce a icona invece di nascondere una finestra irrecuperabile.
Per esportare un file trascinandolo, afferrare il nome/icona nella vaschetta e trascinarlo sul Desktop o in Esplora file: il file resta nella vaschetta.
Su NTFS la preparazione usa un collegamento fisico interno; dove non disponibile, crea una copia temporanea locale. “Pulisci” rimuove anche questa preparazione, non le copie esportate.
L'avvio automatico è disabilitato finché non viene attivato nelle impostazioni.
È configurabile anche nell'installer per utente.
Se si sposta la cartella della build, disattivare e riattivare l'opzione per aggiornare il percorso.

## Android

Dalla 0.2.1 è implementato nei sorgenti il pulsante “Installa” per gli APK nella vaschetta.
Chiede consenso, verifica l'autorizzazione per Tunnel come origine, apre le impostazioni Android se necessario e ricontrolla il permesso al ritorno.
Un FileProvider dedicato concede all'installer la lettura temporanea della sola copia APK preparata nella cache.
Non vengono avviate installazioni alla ricezione del file né dichiarati successi prima della conferma Android.
Vedere [il flusso e le verifiche](../../docs/installazione-apk.md).

Tenere l'app aperta per ricevere **file**. Il nuovo check mix, avviato volontariamente,
usa invece un servizio media per continuare l'audio a schermo spento; i file
sulla coppia coinvolta restano in attesa. Non si attivano servizi al solo avvio dell'app.
La fotocamera serve soltanto alla scansione esplicita del QR.
Il lettore QR è incluso nell'APK: non richiede download al primo utilizzo.
Il salvataggio esterno viene scelto dall'utente. Il report dei permessi dichiarati
dall'APK è generato con la [procedura release](../../docs/RELEASES.md).

## Rete e sicurezza

Vedere [protocollo LAN](../../docs/protocollo-lan.md).
Non disattivare il firewall e non aprire porte sul router.
La prima versione non supporta Internet né reti IPv6-only.
