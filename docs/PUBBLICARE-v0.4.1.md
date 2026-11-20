# Pubblicare Tunnel v0.4.1 — build 6

**Pacchetti già compilati: non serve ricompilare.**
Commit, push, tag e pubblicazione rimangono manuali.

## 1. Commit e push dei sorgenti

Nel client Git aprire `C:\OpenCode\tunnel`, controllare e includere tutte le
modifiche della 0.4.1, **anche i nuovi file non ancora tracciati**:

- `apps/tunnel/`: Dart, Android, Windows, test e versione `0.4.1+6`;
- `packages/tunnel_audio/` e `plugins/tunnel_audio_vst3/`;
- `installer/`, `scripts/`, `docs/`, `README.md` e `CHANGELOG.md`.

Non includere binari, `dist/`, `artifacts/`, `build/`, `test-pc/`, SDK,
chiavi, certificati privati o dati dell'app; non forzare l'aggiunta dei file ignorati.
Messaggio suggerito: **`V0.4.1 — check mix e setup con aggiornamento VST3`**.
Eseguire personalmente il push e annotare l'hash del nuovo commit.
Non modificare poi i sorgenti applicativi senza ricompilare i relativi pacchetti.

## 2. Creare la pre-release sul sito

1. Aprire <https://github.com/serioroberto490-cpu/SecretTunnel/releases/new>.
2. Verificare che il repository sia ancora **Private**.
3. Nuovo tag **`v0.4.1`**, target **il nuovo commit appena pushato**.
   Non usare il precedente V0.3.0 né un branch che nel frattempo è avanzato.
4. Titolo: **Tunnel v0.4.1 — build 6 (setup con VST3)**.
5. Copiare nelle note [`releases/v0.4.1.md`](releases/v0.4.1.md),
   disponibile anche come `NOTE-RELEASE-v0.4.1.md` tra i pacchetti.
6. Selezionare **This is a pre-release**. Non dichiarare stabile o già collaudato
   sul telefono il nuovo audio.
7. Se il tag o la release esistono già, fermarsi: non sovrascriverli.

## 3. Allegati

Dalla cartella **`C:\OpenCode\tunnel\dist\releases\v0.4.1\`** caricare:

```text
Tunnel-Setup-0.4.1-build6-x64.exe
Tunnel-Setup-0.4.1-build6-x64.exe.sha256
Tunnel-0.4.1-build6-android-debug.apk
Tunnel-0.4.1-build6-android-debug.apk.sha256
TunnelAudio-0.4.1-build6-vst3-windows-x64.zip
TunnelAudio-0.4.1-build6-vst3-windows-x64.zip.sha256
Tunnel-0.4.1-build6-windows-x64.zip
Tunnel-0.4.1-build6-windows-x64.zip.sha256
SHA256SUMS-0.4.1-build6.txt
ISTRUZIONI-v0.4.1.md
verifica-v0.4.1.txt
```

Il setup contiene app e VST3 facoltativo; lo ZIP VST3 è l'alternativa manuale.
Lo ZIP Windows è facoltativo se non si desidera distribuire anche l'app portatile.
La copia delle note e questa guida servono per il copia/incolla, non come pacchetti.
Non caricare l'intera cartella progetto o gli archivi SDK.

## 4. Controllo finale

- Upload completati, nomi/checksum corrispondenti, pre-release selezionata.
- APK debug con firma originale; setup non firmato, entrambi dichiarati nelle note.
- Versioni 0.3.0 e 0.4.0 non modificate e allegati non mescolati.
- Si può salvare una bozza prima di premere **Publish release**.

Il push **non carica gli allegati e non pubblica automaticamente la release**.
Gli utenti autorizzati scaricheranno i pacchetti dagli **Assets**, non da
**Source code (zip)**. Aggiornare senza disinstallare; per il VST3 chiudere REAPER.
