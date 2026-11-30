# Tunnel

**Pre-release: 0.4.8 — build 13.**
Versione corrente dei sorgenti app: `apps/tunnel/pubspec.yaml` (`version: 0.4.8+13`).
Il prototipo [check mix REAPER](docs/audio-mix-check.md) è collegato nei sorgenti:
VST3, trasporto cifrato, player Android e priorità dei file. Deve ancora essere
collaudato sul telefono fisico; i pacchetti sono destinati a prove private.
APK Android debug, setup Windows con VST3 facoltativo, ZIP portatile e VST3
Release **0.4.8** sono preparati in `dist/releases/v0.4.8/`, esclusa da Git.
Le versioni precedenti restano separate e non vengono sostituite.
L'aggiornamento precedente del solo APK resta in `dist/releases/v0.4.4/`.
La versione è visibile sotto il titolo **TUNNEL** e nelle Impostazioni.

- [Novità e pubblicazione della 0.4.8](docs/releases/v0.4.8.md)
- [Installazione e prova della riconnessione](docs/releases/ISTRUZIONI-v0.4.8.md)
- [Prova del check mix](docs/audio-mix-check.md)
- [Versione precedente 0.3.0](docs/releases/v0.3.0.md)

Applicazione per scambiare manualmente file e foto tra Android e PC Windows sulla stessa rete locale.

## Concept

Ogni dispositivo è un “Bagno”: una porta in un corridoio di una stazione di servizio abbandonata. Le porte disponibili sono semiaperte e debolmente illuminate; quelle offline sono chiuse e scure. Il nome e lo stato restano sempre leggibili.

Si scelgono i destinatari, si aggiungono i file e si aziona lo sciacquone. I file ricevuti finiscono in una vaschetta temporanea privata: solo chi riceve decide se salvarli altrove o eliminarli.

**Niente suoni. Animazioni minime. Priorità a leggerezza e chiarezza.**

## Stato

Implementazione funzionale in `apps/tunnel/`: associazione QR/invito o **Bussa** con codice,
rete LAN, trasferimenti cifrati, coda e vaschetta persistenti.
Sulla 0.3.0: analisi statica senza problemi e **27 test unit/widget superati**,
inclusi pairing SRP, trasferimenti HTTPS bidirezionali in loopback e interfaccia.
Due prove isolate verificano la pulizia mirata del setup con inventario e fallback legacy.
Firma Android originale conservata; APK debug e setup Windows non firmato restano destinati a test privati.
Il test nativo Windows di ricezione dopo la X è stato superato sulla 0.2.0, non rieseguito sulla 0.3.0.
Restano il collaudo Android/PC fisici e l'aggiornamento completo su un PC già configurato.
Consultare [il README applicativo](apps/tunnel/README.md) per preparazione e prima prova.

La tecnologia scelta è **Flutter con Dart**, con una sola applicazione per Android e Windows.
Consumi e integrazioni native richiedono ancora misurazioni e prove sui dispositivi.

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

L'ultimo installer compilato per utente è `artifacts/Tunnel-Setup-0.3.0-build4-x64.exe`.
Include i runtime Microsoft app-local, menu Start, collegamento Desktop e avvio automatico facoltativi.
Non richiede normalmente elevazione e non scarica risorse durante l'installazione.
Associazione dei dispositivi e consenso firewall per la rete privata restano espliciti.
Il pacchetto non è firmato digitalmente: Windows può mostrare avvisi di attendibilità.
Disinstallazione e aggiornamento non eliminano vaschetta o identità in Application Support.
Gli aggiornamenti sovrascrivono i componenti correnti e rimuovono quelli obsoleti
inventariati, senza cancellare file personali o copie esportate.

Per verificare anche la ricezione dopo la X:

```powershell
.\scripts\verify.ps1 -WindowsIntegration
```

## GitHub

Repository: [SecretTunnel](https://github.com/serioroberto490-cpu/SecretTunnel).
Distribuzione prevista soltanto da repository **privata**, da verificare con il proprio account.
Commit, push, tag e pubblicazione della release sono manuali; nessuna GitHub Action.
I binari si allegano alla release, non si committano nel repository.
La licenza di distribuzione è ancora da scegliere.
