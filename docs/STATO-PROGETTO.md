# Stato di Tunnel

**Sorgenti correnti:** 0.4.9 build 14, pre-release Android. Il player segue l'uscita multimediale di Android per consentire il check mix in cuffia. Windows e VST3 da installare restano alla 0.4.8 build 13.

## Decisioni da preservare

- **Aggiornamenti e associazioni.** Se il vecchio indirizzo non risponde, un annuncio LAN può avviare subito la verifica del nuovo. Certificato e credenziali salvate devono coincidere; un nome uguale non legittima la sostituzione. L'app distingue il semplice offline dalle credenziali rifiutate. I punti di ingresso sono `apps/tunnel/lib/core/tunnel_service.dart` e la sezione Dispositivi in `apps/tunnel/lib/app.dart`.
- **Trasferimenti.** Coda e vaschetta persistenti, nuovo tentativo esplicito, originali e copie esportate intatti. Sono disponibili **Bussa**, QR e inviti di testo.
- **Check mix.** Plugin VST3 e audio nativo su Wi-Fi locale, stereo a 48 kHz. La coppia impegnata rinvia i nuovi trasferimenti, senza interrompere quelli attivi né ritentarli in automatico. Vedi `plugins/tunnel_audio_vst3/` e [la guida audio](audio-mix-check.md).
- **Setup.** Installazione Windows per utente, VST3 facoltativo con destinazione ricordata, nessuna chiusura forzata di REAPER. Usare **Esci** nell'area di notifica prima di aggiornare Tunnel.

## Verifiche e prossimo passo

- La 0.4.9 supera formattazione, analisi, **42 test Flutter** e **6 test JVM Android**. L'APK è pronto in `dist/releases/v0.4.9/`: `versionName` 0.4.9, `versionCode` 14, firma originale e SHA-256 verificati, con report dei permessi e manifest. `source_commit` è `null`: la build precede il commit. Aggiornata anche la portatile di prova `test-pc/Release/` a 0.4.9+14, separata dalla distribuzione Android.
- La base `36ea5e8` supera formattazione, analisi, **42 test Flutter** e **6 test JVM Android** in un clone locale separato. Nel clone è stato rigenerato il wrapper Gradle 9.5.0. La prova non ricostruisce APK, setup o plugin.
- Per la 0.4.9, la prossima prova fisica è collegare cuffie cablate o USB-C prima e durante l'ascolto, poi verificare Bluetooth e schermo spento. Vedi [istruzioni 0.4.9](releases/ISTRUZIONI-v0.4.9.md).
- Rimane la prova su un PC già associato: aggiornare solo Windows senza disinstallare, lasciare l'altro dispositivo alla versione precedente, forzare un cambio di indirizzo sulla LAN e verificare sia la riconnessione sia un invio per direzione. Seguire le [istruzioni 0.4.8](releases/ISTRUZIONI-v0.4.8.md). Per il check mix manca ancora un collaudo prolungato su Android a schermo spento.
- Per ripartire su un altro PC, seguire [Sviluppo](SVILUPPO.md) e ripetere `.\scripts\verify.ps1`. Per distribuire l'APK occorre la chiave Android originale da backup sicuro. Per la release completa servono anche SDK VST3 e Inno Setup.
