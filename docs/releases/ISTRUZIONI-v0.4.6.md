# Provare Tunnel 0.4.6 build 11

1. Chiudi REAPER e scegli **Esci** dall'icona Tunnel di Windows.
2. Esegui `Tunnel-Setup-0.4.6-build11-x64.exe`. Seleziona **Installa / aggiorna
   Tunnel Audio VST3 per REAPER** e conferma il percorso usato in precedenza.
3. Aggiorna Android con `Tunnel-0.4.6-build11-android-debug.apk`, senza
   disinstallare. Controlla la versione `0.4.6+11` nelle app e `0.4.6` nel VST3.
4. Tieni PC e telefono associati sulla stessa Wi-Fi/LAN privata. Carica una
   sola istanza del plugin sul master stereo a **48 kHz**. Sul telefono
   **Ascolta mix** appare alla prossima verifica del PC (in genere entro
   8 secondi); puoi anche premere **Aggiorna** nel Corridoio.
5. Clicca la porta nel VST3, premi **Play** e attendi **PRONTO**. Poi premi
   **Ascolta mix** sul telefono. Circa 2 secondi di prebuffer sono voluti.
6. Per verificare che il pulsante si nasconda, termina il check e rimuovi il
   plugin o chiudi REAPER. Chiudere solo la finestra del VST3 non lo scarica.

Durante il check, usa **Dettagli tecnici** solo se ti servono i contatori.
Se fallisce, invia lo stato del VST3 e l'errore mostrato dall'app.
Prima di installare verifica origine e `SHA256SUMS-0.4.6-build11.txt`.
Lo ZIP VST3 è l'alternativa manuale; lo ZIP Windows è l'app portatile.
