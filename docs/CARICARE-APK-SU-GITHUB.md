# Caricare manualmente APK e setup Windows su GitHub

> **Aggiornamento sorgenti:** il codice locale ora è **0.2.1+3**, con APK debug compilato e verificato in `artifacts/Tunnel-0.2.1-build3-android-debug.apk`.
> Gli allegati già verificati sotto `dist/releases/v0.2.0/` restano **0.2.0+2**.
> Per pubblicare questi ultimi, selezionare il commit della 0.2.0
> `22df800ccb1b075f8ccd30315fa3dcd7fa2417d4`, non un commit con le nuove modifiche 0.2.1.
> Per pubblicare la 0.2.1 occorre preparare nuovi allegati/note dedicati e scegliere il relativo commit, senza sostituire la 0.2.0. Non è stata eseguita alcuna pubblicazione.

**Progetto:** [SecretTunnel](https://github.com/serioroberto490-cpu/SecretTunnel)  
**Versione pronta:** `0.2.0`, build `2` — tag suggerito `v0.2.0`  
**Cartella progetto:** `C:\OpenCode\tunnel`

Non servono GitHub Actions. Le compilazioni restano sul tuo PC.
Per questa versione APK e installer esistono già: **non ricompilarli e non rifirmarli**.
Se cambi i sorgenti applicativi, fermati: serviranno una nuova build locale e una nuova verifica prima della pubblicazione.

## 1. Controlla che la repo sia privata

1. Accedi a GitHub e apri <https://github.com/serioroberto490-cpu/SecretTunnel>.
2. Controlla che accanto al nome compaia **Private**.
3. Se non compare, fermati prima di caricare i file. Non cambiare la visibilità per facilitare i download.

La verifica anonima fatta durante la preparazione restituisce 404; senza accesso autenticato non è possibile confermare qui la visibilità.
Una release non ha un'opzione “privata” separata: eredita l'accesso della repo.

## 2. Aggiorna tu i sorgenti su GitHub

Il commit `22df800ccb1b075f8ccd30315fa3dcd7fa2417d4` contiene i sorgenti 0.2.0.
Le eventuali modifiche successive 0.2.1 non devono essere usate come target della release 0.2.0.
I passaggi di commit/push qui sotto sono indicazioni manuali per la versione che decidi di pubblicare, non un invito a mescolare versioni.

Con **GitHub Desktop**, se lo utilizzi:

1. Apri la repository locale `C:\OpenCode\tunnel`.
2. In **Changes**, controlla sorgenti e documentazione, incluse le nuove cartelle `installer` e `docs/releases`.
3. Controlla che **non** siano selezionati APK, setup, checksum, chiavi, password, `.env`, dati ricevuti, `dist`, `artifacts` o `test-pc`.
4. Quando decidi di procedere, crea tu il commit, ad esempio `Prepara Tunnel 0.2.0 build 2`.
5. Premi **Push origin** e controlla sul sito che il commit sia presente su `main`.

Puoi usare il tuo normale client Git al posto di GitHub Desktop.
Non creare GitHub Actions. Questa procedura non ha eseguito commit, push o tag.
I binari si allegano alla release, **non si aggiungono al repository**.

## 3. Apri la nuova release dal sito

1. Vai a <https://github.com/serioroberto490-cpu/SecretTunnel/releases>.
2. Premi **Draft a new release**, oppure apri:
   <https://github.com/serioroberto490-cpu/SecretTunnel/releases/new>.
3. In **Choose a tag**, scrivi **`v0.2.0`** e scegli di creare il nuovo tag.
4. Come **Target** della 0.2.0, scegli il commit `22df800ccb1b075f8ccd30315fa3dcd7fa2417d4`. Se scegli `main`, controlla che punti ancora a quel commit, senza ulteriori modifiche applicative rispetto ai binari verificati.
5. Titolo: **Tunnel v0.2.0 — build 2 (test privati)**.
6. Copia il contenuto di `C:\OpenCode\tunnel\docs\releases\v0.2.0.md` nel campo delle note.
7. Seleziona **This is a pre-release**, perché l'APK è debug e il collaudo sui dispositivi è ancora da completare.

Se il tag o la release `v0.2.0` esistono già, **non sovrascriverli**: fermati e verifica quale versione usare.
Il sito può creare il tag quando completi la pubblicazione: quella sarà una tua operazione manuale.

## 4. Allega i file

Apri in Esplora file:

```text
C:\OpenCode\tunnel\dist\releases\v0.2.0
```

Trascina nel riquadro degli allegati della release questi **quattro file**:

```text
Tunnel-0.2.0-build2-android-debug.apk
Tunnel-0.2.0-build2-android-debug.apk.sha256
Tunnel-Setup-0.2.0-build2-x64.exe
Tunnel-Setup-0.2.0-build2-x64.exe.sha256
```

Facoltativamente allega:

```text
Tunnel-0.2.0-build2-android-debug.permissions.txt
verifica-v0.2.0.txt
```

Non allegare keystore, chiavi, password, directory dell'app o dati personali.
Non caricare l'intera cartella del progetto.

## 5. Verifica e pubblica quando vuoi tu

1. Attendi il completamento di tutti gli allegati.
2. Controlla versione, nomi, note e badge **Private**.
3. Puoi prima scegliere **Save draft**.
4. Quando sei pronto, premi **Publish release**.

Il link della versione, **solo dopo la pubblicazione**, sarà:

<https://github.com/serioroberto490-cpu/SecretTunnel/releases/tag/v0.2.0>

L'APK debug non è una build di produzione. Il setup Windows non è firmato digitalmente.
Non è stata effettuata alcuna pubblicazione automatica.

## 6. Scarica e installa dal telefono Android

1. Nel browser del telefono accedi a GitHub con il tuo account autorizzato alla repo privata.
2. Apri il link della release sopra e poi **Assets**.
3. Tocca **`Tunnel-0.2.0-build2-android-debug.apk`**.
4. Non scegliere **Source code (zip)**: contiene i sorgenti, non l'app installabile.
5. Apri l'APK scaricato. Se Android lo chiede, autorizza quel browser/gestore file a installare app da questa origine.
6. Completa l'installazione e apri Tunnel. Puoi poi revocare il permesso di installazione da quell'origine.
7. In **Impostazioni**, controlla **Versione 0.2.0+2**; tieni l'app aperta per ricevere e associala ai PC.

Per aggiornare una copia esistente, Android richiede una firma compatibile.
Se segnala un conflitto di firma, **non disinstallare alla cieca**: rischi di perdere associazioni e vaschetta.
Questa build mantiene la firma debug originale del PC; non è stata introdotta una nuova chiave.
Non disattivare le protezioni del telefono: se un avviso blocca l'installazione, fermati e verifica origine e integrità.

Una repo privata richiede login anche sul telefono. Non usare token dentro URL o link pubblici per aggirare l'accesso.

## 7. Scarica e installa sugli altri PC

Accedi alla stessa release da un account autorizzato, scarica
**`Tunnel-Setup-0.2.0-build2-x64.exe`** ed eseguilo.
Il setup è per utente e include i runtime; collegamento Desktop e avvio con Windows sono facoltativi.
Windows può mostrare un avviso perché il setup non è firmato. Verifica prima che provenga dalla tua release privata.
Per ricevere dopo la X, l'app rimane nell'area di notifica; **Esci** dal suo menu la termina.

## Controllo SHA-256 facoltativo

Senza modificare o compilare nulla, in PowerShell:

```powershell
Set-Location C:\OpenCode\tunnel\dist\releases\v0.2.0
Get-FileHash .\Tunnel-0.2.0-build2-android-debug.apk -Algorithm SHA256
Get-Content .\Tunnel-0.2.0-build2-android-debug.apk.sha256
Get-FileHash .\Tunnel-Setup-0.2.0-build2-x64.exe -Algorithm SHA256
Get-Content .\Tunnel-Setup-0.2.0-build2-x64.exe.sha256
```

Il valore calcolato deve coincidere con quello nel rispettivo `.sha256`.
Puoi fare lo stesso controllo sui file riscaricati dalla release.
I checksum controllano l'integrità, ma non sostituiscono una firma digitale o la verifica dell'account da cui scarichi.
