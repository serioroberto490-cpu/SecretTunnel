# Provare Tunnel 0.4.7 build 12

1. Chiudi Tunnel Windows con **Esci** dall'icona vicino all'orologio.
   Se aggiorni anche il VST3, chiudi REAPER prima di eseguire il setup e
   seleziona **Installa / aggiorna Tunnel Audio VST3 per REAPER**.
2. Installa `Tunnel-Setup-0.4.7-build12-x64.exe` e aggiorna il telefono con
   `Tunnel-0.4.7-build12-android-debug.apk` **senza disinstallare**.
   Controlla che entrambe le app mostrino **0.4.7+12**.
3. Sulla stessa LAN, apri **Impostazioni → Dispositivi → Cerca nella rete**.
   I dispositivi già associati si riconnettono dopo la verifica della loro
   identità; non serve revocarli.
4. Per associare un dispositivo nuovo, attiva la visibilità ai nuovi dispositivi
   su entrambe le app e premi **Bussa**. Sul dispositivo che riceve premi
   **Accetta**; digita il PIN di quattro cifre sull'app da cui hai bussato.
5. Se la ricerca non trova il dispositivo, usa un invito QR o testuale.

Controlla i file con `SHA256SUMS-0.4.7-build12.txt`. Lo ZIP VST3 consente la
copia manuale del bundle; lo ZIP Windows contiene l'app portatile.
