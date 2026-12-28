# Pubblicare manualmente Tunnel v0.3.0 su GitHub

> **Versione successiva:** per l'APK **0.4.9+14** vedere le [note Android](releases/v0.4.9.md).
> Per setup Windows e VST3 restano validi i [pacchetti 0.4.8+13](releases/v0.4.8.md).
> Per la procedura corrente di preparazione e pubblicazione, vedere [Release](RELEASES.md).
> Questa pagina riguarda esclusivamente gli allegati precedenti **0.3.0**.
> Se devi ancora pubblicare gli allegati 0.3.0, usa il commit **V0.3.0**
> `f2d9f5b83f8f1a147ecad79c7318a96ab9e2a753`, non `main` dopo le modifiche audio.
> I pacchetti sotto `dist/releases/v0.3.0/` non sono stati ricompilati o sostituiti.

- **Repository:** <https://github.com/serioroberto490-cpu/SecretTunnel>
- **Versione:** `0.3.0+4` — tag da creare manualmente: **`v0.3.0`**
- **Titolo:** **Tunnel v0.3.0 — build 4 (test privati)**
- **Note da copiare:** [`docs/releases/v0.3.0.md`](releases/v0.3.0.md)
- **Allegati:** `C:\OpenCode\tunnel\dist\releases\v0.3.0\`

I pacchetti sono già compilati e verificati. **Non ricompilare, rifirmare o cambiare
versione** per pubblicarli. Questa preparazione non esegue commit, push, tag,
upload, GitHub Actions o modifiche alla visibilità.

## 1. Controlla la privacy

1. Accedi a GitHub con l'account autorizzato e apri il repository.
2. Verifica il badge **Private**. Se manca, fermati prima di caricare allegati.
3. Non rendere pubblico il repository per facilitare i download: usa account/collaboratori autorizzati.

Una release eredita la visibilità del repository: non ha un interruttore “privata”
separato. Un 404 anonimo non dimostra la privacy; serve la verifica con il tuo account.

## 2. Commit e push: li fai tu

Apri `C:\OpenCode\tunnel` nel tuo client Git.

1. Controlla e includi le modifiche di documentazione, comprese le nuove note
   `docs/releases/v0.3.0.md`. I sorgenti devono indicare `version: 0.3.0+4`.
2. **Non includere** `artifacts/`, `dist/`, `test-pc/`, build, chiavi,
   credenziali, file ricevuti o directory di dati dell'app. Sono esclusi da Git;
   non usare “force add” per i binari.
3. Crea il commit, ad esempio **`Prepara release v0.3.0 build 4`**.
4. Esegui tu il push su `main` e annota l'hash del commit che compare su GitHub.

### Attenzione al nome del commit precedente

All'inizio di questa preparazione il commit locale era
`e51bc21ad09bca6f631a713eb9193727223f39b4`, con messaggio **`V0.2.1`**,
ma conteneva già `pubspec.yaml` **0.3.0+4**, “Bussa” e gli aggiornamenti del setup/UI.
Il titolo del commit non determina la versione dell'app.

Il nuovo commit di sola documentazione può essere il target della release,
purché contenga quegli stessi sorgenti applicativi e di build.
Non selezionare il vecchio commit 0.2.0 e non affidarti al solo nome “V0.2.1”.
Se modifichi Dart, Android, Windows, dipendenze, asset o script del setup dopo le build,
fermati: gli allegati attuali non devono essere presentati come compilati da quei nuovi sorgenti.

## 3. Crea la release dal sito

1. Apri <https://github.com/serioroberto490-cpu/SecretTunnel/releases/new>.
2. In **Choose a tag**, scrivi **`v0.3.0`** e scegli la creazione del nuovo tag.
3. In **Target**, seleziona il commit appena pushato. Se usi `main`, controlla
   che punti proprio a quel commit e non a successive modifiche applicative.
4. Titolo: **Tunnel v0.3.0 — build 4 (test privati)**.
5. Copia nel campo delle note il contenuto di `docs/releases/v0.3.0.md`.
6. Seleziona **This is a pre-release**: APK debug e collaudo fisico non completato.

Se tag o release `v0.3.0` esistono già, **non sovrascriverli**: fermati e verifica.
La creazione del tag sul sito è una tua operazione manuale, non è stata già eseguita.

## 4. Allega i pacchetti, non i sorgenti o i dati dell'app

Da `C:\OpenCode\tunnel\dist\releases\v0.3.0\` carica:

```text
Tunnel-0.3.0-build4-android-debug.apk
Tunnel-0.3.0-build4-android-debug.apk.sha256
Tunnel-Setup-0.3.0-build4-x64.exe
Tunnel-Setup-0.3.0-build4-x64.exe.sha256
SHA256SUMS-0.3.0-build4.txt
```

Facoltativi, se vuoi offrire anche Windows portatile e i report:

```text
Tunnel-0.3.0-build4-windows-x64.zip
Tunnel-0.3.0-build4-windows-x64.zip.sha256
Tunnel-0.3.0-build4-android-debug.permissions.txt
verifica-v0.3.0.txt
```

Il file SHA256SUMS elenca tutti e tre i pacchetti, anche se scegli di non allegare lo ZIP.
La copia `NOTE-RELEASE-v0.3.0.md` nella cartella è una comodità per il copia/incolla:
non è necessario allegarla. Non caricare l'intera cartella progetto,
keystore, certificati privati, profili utente o contenuti della vaschetta.

## 5. Ultimo controllo e pubblicazione manuale

- Badge **Private**, versione **0.3.0**, build **4**, tag **v0.3.0** e target corretti.
- Upload completati; nomi e checksum uguali a quelli nelle note.
- **Pre-release** attivo. Setup Windows non firmato e APK debug dichiarati.
- Puoi scegliere **Save draft** e verificare prima di premere **Publish release**.

Il link sarà disponibile **solo dopo la tua pubblicazione**:

<https://github.com/serioroberto490-cpu/SecretTunnel/releases/tag/v0.3.0>

## 6. Download e aggiornamento sui dispositivi

Accedi alla release da un account autorizzato anche sul telefono.
Scarica l'APK o il setup dagli **Assets**, non **Source code (zip)**.

- **Android:** installa l'APK come aggiornamento, senza disinstallare.
  La firma originale è mantenuta. In caso di conflitto di firma o blocco Android,
  fermati: non aggirare le protezioni e non cancellare l'app alla cieca.
- **Windows:** chiudi Tunnel con **icona → Esci** e avvia il setup sulla stessa
  installazione. La X da sola lascia Tunnel in background.
- Controlla **0.3.0+4** sotto TUNNEL o nelle Impostazioni.
- Per “Bussa” servono entrambi i dispositivi aggiornati e sulla stessa LAN.
  Le associazioni esistenti restano valide; non è necessario rifarle.

Procedura di prova e limiti sono nelle [note di versione](releases/v0.3.0.md).

## Controllare un download senza ricompilare

In PowerShell, nella cartella dei download:

```powershell
Get-FileHash .\Tunnel-0.3.0-build4-android-debug.apk -Algorithm SHA256
Get-Content .\Tunnel-0.3.0-build4-android-debug.apk.sha256
Get-FileHash .\Tunnel-Setup-0.3.0-build4-x64.exe -Algorithm SHA256
Get-Content .\Tunnel-Setup-0.3.0-build4-x64.exe.sha256
```

Confronta l'hash completo; ripeti anche sullo ZIP se lo scarichi.
Il checksum controlla l'integrità, non certifica da solo l'origine.

## Versioni precedenti

`dist/releases/v0.2.0/` e [le note 0.2.0](releases/v0.2.0.md) restano separate.
Non sostituire i loro allegati con quelli 0.3.0 e non riutilizzare il tag `v0.2.0`.
