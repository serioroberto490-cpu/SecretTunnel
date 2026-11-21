# Come provare Tunnel 0.4.5 build 10

1. Chiudi REAPER e scegli **Esci** dall'icona Tunnel di Windows.
2. Avvia `Tunnel-Setup-0.4.5-build10-x64.exe` e seleziona **Installa / aggiorna
   Tunnel Audio VST3 per REAPER**. Usa lo stesso percorso della versione
   precedente per evitare due copie del plugin.
3. Installa `Tunnel-0.4.5-build10-android-debug.apk` **senza disinstallare**.
   L'app su PC e telefono deve mostrare **0.4.5+10**; il plugin **0.4.5**.
4. Con una sola istanza Tunnel Audio sul master, progetto stereo a **48 kHz**,
   avvia REAPER e attendi che il VST3 mostri **PRONTO**. Premi **Ascolta mix**
   sul telefono sotto il PC associato.
5. Attendi circa **2 secondi** di prebuffer oltre al tempo di connessione.
   Lascia riprodurre il progetto almeno 20 secondi. La porta del telefono
   si apre quando l'uscita Android avanza, non durante il prebuffer.

Se non parte o si interrompe, invia il testo esatto sotto la porta del VST3
mentre REAPER suona e il riquadro **Check mix** su entrambi i dispositivi.
Una transizione breve può essere assorbita; uno stato non realtime persistente
è ancora incompatibile. Non aprire porte sul router né disabilitare le protezioni.

Gli ZIP VST3 e Windows portatile sono alternative al setup. Controllare i
download con `SHA256SUMS-0.4.5-build10.txt`. Setup non firmato e APK debug,
da scaricare solo da una fonte nota e privata.
