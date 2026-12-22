# Stato di Tunnel

**Base verificata:** 0.4.8 build 13, commit locale `36ea5e8` con tag `v0.4.8`. I pacchetti locali esistono sotto `dist/releases/v0.4.8/`; per la loro provenienza `source_commit` è `null`. Il tag locale non certifica la pubblicazione degli allegati.

## Decisioni da preservare

- **Aggiornamenti e associazioni.** Se il vecchio indirizzo non risponde, un annuncio LAN può avviare subito la verifica del nuovo. Certificato e credenziali salvate devono coincidere; un nome uguale non legittima la sostituzione. L'app distingue il semplice offline dalle credenziali rifiutate. I punti di ingresso sono `apps/tunnel/lib/core/tunnel_service.dart` e la sezione Dispositivi in `apps/tunnel/lib/app.dart`.
- **Trasferimenti.** Coda e vaschetta persistenti, nuovo tentativo esplicito, originali e copie esportate intatti. Sono disponibili **Bussa**, QR e inviti di testo.
- **Check mix.** Plugin VST3 e audio nativo su Wi-Fi locale, stereo a 48 kHz. La coppia impegnata rinvia i nuovi trasferimenti, senza interrompere quelli attivi né ritentarli in automatico. Vedi `plugins/tunnel_audio_vst3/` e [la guida audio](audio-mix-check.md).
- **Setup.** Installazione Windows per utente, VST3 facoltativo con destinazione ricordata, nessuna chiusura forzata di REAPER. Usare **Esci** nell'area di notifica prima di aggiornare Tunnel.

## Verifiche e prossimo passo

- La base `36ea5e8` supera formattazione, analisi, **42 test Flutter** e **6 test JVM Android** in un clone locale separato. Nel clone è stato rigenerato il wrapper Gradle 9.5.0. La prova non ricostruisce APK, setup o plugin.
- Sui pacchetti esistenti sono verificati i quattro checksum, la versione Android e la firma originale. Il report dei permessi viene letto dall'APK effettivo.
- Rimane la prova su un PC già associato: aggiornare solo Windows senza disinstallare, lasciare l'altro dispositivo alla versione precedente, forzare un cambio di indirizzo sulla LAN e verificare sia la riconnessione sia un invio per direzione. Seguire le [istruzioni 0.4.8](releases/ISTRUZIONI-v0.4.8.md). Per il check mix manca ancora un collaudo prolungato su Android a schermo spento.
- Per ripartire su un altro PC, seguire [Sviluppo](SVILUPPO.md) e ripetere `.\scripts\verify.ps1`. Per una distribuzione autorizzata occorrono SDK VST3 completo, Inno Setup e il backup sicuro della chiave Android originale; nessuno è incluso nel repository.
