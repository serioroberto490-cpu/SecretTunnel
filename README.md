# Tunnel

**Versione attuale: 0.2.0 — build 2.**
Fonte ufficiale: `apps/tunnel/pubspec.yaml` (`version: 0.2.0+2`).
L'app mostra i metadati di build nelle Impostazioni. Prima di distribuire una nuova build, aggiornare versione/build nel pubspec e ricompilare.

Applicazione per scambiare manualmente file e foto tra Android e PC Windows sulla stessa rete locale.

## Concept

Ogni dispositivo è un “Bagno”: una porta in un corridoio di una stazione di servizio abbandonata. Le porte disponibili sono semiaperte e debolmente illuminate; quelle offline sono chiuse e scure. Il nome e lo stato restano sempre leggibili.

Si scelgono i destinatari, si aggiungono i file e si aziona lo sciacquone. I file ricevuti finiscono in una vaschetta temporanea privata: solo chi riceve decide se salvarli altrove o eliminarli.

**Niente suoni. Animazioni minime. Priorità a leggerezza e chiarezza.**

## Stato

Prima implementazione funzionale in `apps/tunnel/`: associazione, rete LAN, trasferimenti cifrati, coda e vaschetta persistenti.
Verificati 9 test unit/widget e un test nativo Windows di ricezione a finestra nascosta, analisi statica e build Windows release/Android debug.
Pacchetti locali disponibili in `artifacts/`. Resta la prova tra dispositivi fisici; le build precedenti erano solo dimostrative.
Consultare [il README applicativo](apps/tunnel/README.md) per preparazione e prima prova.

La tecnologia scelta è **Flutter con Dart**, con una sola applicazione per Android e Windows.
Prima dell'implementazione completa un prototipo verificherà consumi, distribuzione e integrazioni native.

## Struttura

```text
apps/                   Applicazione Flutter per Android e Windows
packages/               Eventuali componenti condivisi
docs/requisiti.md        Comportamenti concordati
docs/architettura.md     Vincoli e proposta tecnica
docs/interfaccia.md      Schermate e direzione visiva
docs/roadmap.md          Ordine di implementazione e verifiche
docs/protocollo-lan.md   Protocollo implementato, sicurezza e limiti
docs/collaudo.md         Verifiche eseguite e prove sui dispositivi
scripts/                Verifica e confezionamento delle build
```

## Principi

- Solo rete locale, nessun account, cloud o server Internet.
- Associazione esplicita e trasferimenti cifrati tra dispositivi autorizzati.
- Invio manuale a uno o più dispositivi, con comando “Tutti”.
- Un tentativo per destinatario: in caso di errore, avviso e attesa di un nuovo comando.
- Nessuna sincronizzazione automatica di cartelle.
- Pulizia solo locale, senza toccare originali o copie esportate.

## Sviluppo

Preparazione, limiti e comandi di build/test sono documentati in [apps/tunnel/README.md](apps/tunnel/README.md).
I runner Android e Windows sono stati generati con Flutter.
Per eseguire controlli e build da PowerShell:

```powershell
.\scripts\verify.ps1 -BuildWindows -BuildAndroid
.\scripts\package.ps1
```

I pacchetti locali finiscono in `artifacts/`, esclusa da Git.

## Installer Windows

Con Inno Setup 6 installato:

```powershell
.\scripts\build-installer.ps1
.\scripts\package.ps1
.\scripts\update-test-pc.ps1
```

L'installer per utente è `artifacts/Tunnel-Setup-0.2.0-build2-x64.exe`.
Include i runtime Microsoft app-local, menu Start, collegamento Desktop e avvio automatico facoltativi.
Non richiede normalmente elevazione e non scarica risorse durante l'installazione.
Associazione dei dispositivi e consenso firewall per la rete privata restano espliciti.
Il pacchetto non è firmato digitalmente: Windows può mostrare avvisi di attendibilità.
Disinstallazione e aggiornamento non eliminano vaschetta o identità in Application Support.

Per verificare anche la ricezione dopo la X:

```powershell
.\scripts\verify.ps1 -WindowsIntegration
```

## GitHub

La cartella è predisposta per un futuro repository. Non sono stati creati repository remoti né pubblicati file.
La licenza di distribuzione è ancora da scegliere.
