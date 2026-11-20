# Tunnel 0.4.3 build 8 — prova della diagnostica mix

1. Chiudi REAPER ed esci da Tunnel Windows dall'icona vicino all'orologio.
2. Avvia `Tunnel-Setup-0.4.3-build8-x64.exe` e seleziona il VST3 nello stesso
   percorso già usato. Installa l'APK sul telefono **senza disinstallare**.
3. PC e telefono associati, sulla stessa rete privata. In REAPER riproduci
   un progetto stereo a **48 kHz** con una sola istanza Tunnel Audio sul master.
   Clicca sulla porta del VST3 e controlla **PRONTO**.
4. In Tunnel per Windows puoi premere **Verifica sorgente REAPER**. Sul telefono
   premi **Ascolta mix** sotto il nome del PC associato.

## Se non senti il mix

Il riquadro **Check mix** conserva nome del dispositivo, stato, contatori e
ultimo errore finché non inizi un nuovo check, lo chiudi o riavvii l'app.

| Cosa vedi | Cosa controllare |
| --- | --- |
| HTTPS non confermato | Leggi l'errore. Verifica VST3, associazione e Tunnel aperto sul PC. |
| HTTPS accettato, UDP non confermato sul PC | Il PC non ha ricevuto la conferma audio del telefono. Verifica Wi-Fi e firewall Windows sulla rete privata, senza aprire porte sul router. |
| UDP confermato, zero pacchetti inviati | Il telefono è stato identificato, ma il plugin non sta fornendo campioni al trasporto. Controlla Play, master e stato VST3. |
| Pacchetti inviati sul PC, zero ricevuti sul telefono | Controlla il percorso UDP verso il telefono e che i dispositivi non siano isolati dal Wi-Fi. |
| Pacchetti ricevuti, zero frame riprodotti | Leggi l'errore Android: il flusso è arrivato, ma il player o il buffer non è partito. |
| Frame in aumento ma nessun suono | Verifica volume multimediale, cuffie/Bluetooth e segnale effettivo sul master/bus. Il contatore non misura il volume. |

Se la prova fallisce, invia uno screenshot del riquadro **su PC e telefono**,
insieme allo stato del VST3. Non serve cambiare scheda audio o usare WASAPI
loopback per questa diagnosi. Non disattivare le protezioni di Windows.
