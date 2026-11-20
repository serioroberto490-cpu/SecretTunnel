# Pubblicare manualmente v0.4.2 build 7

1. Controllare e committare i sorgenti **0.4.2+7**, inclusi i nuovi file non
   tracciati. Messaggio suggerito: `V0.4.2 — stato VST3 e diagnostica check mix`.
2. Non forzare l'aggiunta di `dist/`, `artifacts/`, build, SDK, chiavi o dati
   personali. Eseguire personalmente il push e annotare il nuovo hash.
3. Repository **Private**, nuova release **v0.4.2** sul nuovo commit, con
   **This is a pre-release** selezionato. Non sovrascrivere tag/release esistenti.
4. Titolo: **Tunnel v0.4.2 — build 7 (stato VST3 e check mix)**.
   Note: [`releases/v0.4.2.md`](releases/v0.4.2.md).
5. Allegare da `dist/releases/v0.4.2/`:

```text
Tunnel-Setup-0.4.2-build7-x64.exe
Tunnel-0.4.2-build7-android-debug.apk
TunnelAudio-0.4.2-build7-vst3-windows-x64.zip
Tunnel-0.4.2-build7-windows-x64.zip
```

Includere i rispettivi `.sha256`, `SHA256SUMS-0.4.2-build7.txt`,
`ISTRUZIONI-v0.4.2.md` e il report `verifica-v0.4.2.txt`.
Il setup include il VST3 facoltativo; lo ZIP VST3 è l'alternativa manuale.
Il push non carica questi allegati e non pubblica automaticamente la release.
Aggiornare tutte le parti insieme; le versioni precedenti rimangono separate.
