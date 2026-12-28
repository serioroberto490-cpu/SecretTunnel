# Lavorare su Tunnel

Tunnel è un'app Flutter per trasferimenti manuali in LAN tra Windows e Android, con il plugin Tunnel Audio per ascoltare i mix di REAPER su Android. Leggi [README](README.md), [Stato del progetto](docs/STATO-PROGETTO.md), [Sviluppo](docs/SVILUPPO.md) e, per pacchetti e pubblicazione, [Release](docs/RELEASES.md).

## Punti di ingresso e convenzioni

- `apps/tunnel/lib/main.dart` avvia l'app; `lib/app.dart` contiene l'interfaccia; `lib/core/tunnel_service.dart` gestisce scoperta, associazioni e trasferimenti. I percorsi `lib/` sono relativi a `apps/tunnel/`.
- `apps/tunnel/android/` e `apps/tunnel/windows/` contengono le integrazioni native; `plugins/tunnel_audio_vst3/` il plugin; `installer/tunnel.iss` il setup.
- UI in italiano, blu scuro, senza suoni; firma piccola, centrata e discreta `RS ecosystem`. Nome e versione leggibili nell'app. La X su Windows nasconde la finestra; **Esci** nell'area di notifica termina Tunnel.
- Conserva identità, associazioni, vaschetta, originali, copie esportate e coda. Verifica gli indirizzi aggiornati con certificato e credenziali esistenti: il nome non identifica un peer. Conserva QR/inviti come alternative a **Bussa**.
- Il check mix privilegia continuità e qualità. Durante un check rimanda solo i nuovi trasferimenti tra i partecipanti; non interrompere quelli attivi e non ritentare automaticamente.
- Prima di intervenire controlla Git e preserva il lavoro dell'utente. Non cambiare piattaforma, tecnologia, ID di installazione, configurazione o firma senza autorizzazione. Da PowerShell, dalla radice: `.\scripts\verify.ps1`. Dichiara verifiche e limiti reali.

## Versione, portatile e release

- `apps/tunnel/pubspec.yaml` è la fonte della versione app (`X.Y.Z+BUILD`). Quando viene richiesta una release, applica SemVer, incrementa il build Android, allinea versione UI, README, changelog, note e istruzioni; allinea anche i metadati VST3 se distribuisci il plugin. Distingui sempre sorgenti, portatile di prova, pacchetti locali verificati e release realmente pubblicate.
- Per ogni modifica provabile a Windows, aggiorna `test-pc/Release/` appena esiste una build Windows aggiornata e autorizzata. `verify.ps1 -BuildWindows` aggiorna questa copia; `update-test-pc.ps1` riusa una build già disponibile. La copia è rigenerabile e può essere sovrascritta; tienici solo il runtime.
- La distribuzione locale va in `dist/releases/vX.Y.Z/`, ignorata da Git. Usa i nomi `Tunnel-Setup-X.Y.Z-buildN-x64.exe`, `Tunnel-X.Y.Z-buildN-android-debug.apk`, `Tunnel-X.Y.Z-buildN-windows-x64.zip` e `TunnelAudio-X.Y.Z-buildN-vst3-windows-x64.zip`, con `.sha256` individuali, `SHA256SUMS`, report dei permessi ricavato dall'APK e `release.json`. Note e istruzioni vanno versionate in `docs/releases/`.
- `scripts/stage-mix-release.ps1` verifica e confeziona build esistenti; usa `-AndroidOnly` quando distribuisci solo un APK. Conserva gli archivi precedenti e rifiuta contenuti diversi sotto la stessa versione. Lascia `source_commit` a `null` se la provenienza da un commit non è dimostrata.
- La repository è privata. Build di distribuzione, staging Git, commit, tag, push e pubblicazione richiedono richiesta esplicita; il push non autorizza la pubblicazione. Escludi pacchetti, cache, SDK esterni, chiavi e dati utente. Verifica anche i nuovi file, gli ignorati e l'indice prima di un push autorizzato; il push trasferisce solo i commit.

## Ripresa del lavoro

Controlla ramo, stato e ultimo commit, poi leggi [docs/STATO-PROGETTO.md](docs/STATO-PROGETTO.md). Usa i prerequisiti documentati per ripetere i test su un clone separato quando possibile. Aggiorna lo stato prima del passaggio di consegne, distinguendo prove effettuate, problemi aperti e prossimo passo.
