# Tunnel

Tunnel scambia file e foto tra PC Windows e telefoni Android sulla stessa rete locale. Con il plugin **Tunnel Audio** per REAPER puoi anche ascoltare il mix sul telefono.

**Versione dei sorgenti: 0.4.8, build 13.** Per questa versione sono stati preparati il setup Windows, l'APK Android debug e gli ZIP di Windows portatile e del VST3.

- [Download su GitHub Releases](https://github.com/serioroberto490-cpu/SecretTunnel/releases) — serve accesso al repository privato.
- [Installazione, aggiornamento e prova della riconnessione](docs/releases/ISTRUZIONI-v0.4.8.md)
- [Changelog](CHANGELOG.md) · [Note 0.4.8](docs/releases/v0.4.8.md) · [Guida al check mix](docs/audio-mix-check.md)

![Icona di Tunnel](apps/tunnel/android/app/src/main/res/mipmap-mdpi/ic_launcher.png)

## Installa e prova

| Piattaforma | Pacchetto | Come iniziare |
|---|---|---|
| Windows x64 | `Tunnel-Setup-0.4.8-build13-x64.exe` | Installa per l'utente corrente. Il VST3 è facoltativo. Per aggiornare, esci dall'icona di Tunnel vicino all'orologio e avvia il setup senza disinstallare. Il setup non è firmato. |
| Windows x64 portatile | `Tunnel-0.4.8-build13-windows-x64.zip` | Estrai tutto lo ZIP e avvia `tunnel.exe`. |
| Android | `Tunnel-0.4.8-build13-android-debug.apk` | Installa l'APK di prova. Per aggiornare, usa un APK con la stessa firma senza disinstallare. |

1. Apri Tunnel su entrambi i dispositivi collegati alla stessa rete. Su Windows consenti l'accesso alla rete privata quando richiesto.
2. Vai in **Impostazioni → Dispositivi → Cerca nella rete**. Per un nuovo dispositivo visibile, scegli **Bussa**: il destinatario accetta e mostra un codice di quattro cifre a chi ha bussato. Puoi usare anche QR o invito di testo.
3. Scegli il dispositivo associato, aggiungi un file e invialo. Il destinatario lo trova nella vaschetta e decide dove salvarlo.

Se i dispositivi sono già associati, lasciali associati: Tunnel verifica un nuovo indirizzo prima di salvarlo. Su Windows, la **X** lascia Tunnel attivo nell'area di notifica; per chiuderlo usa **Esci**.

## Ascolta un mix

Inserisci **Tunnel Audio** nel progetto stereo a 48 kHz in REAPER e abilita la sorgente. Sul telefono associato, sotto la porta del PC, tocca **Ascolta mix**. Il check mix serve all'ascolto di verifica; la [guida](docs/audio-mix-check.md) descrive configurazione e limiti.

## Dati e privacy

Trasferimenti e check mix usano la LAN e non richiedono account, cloud o Internet. Tunnel conserva localmente identità, associazioni, coda e vaschetta privata. La pulizia della vaschetta non tocca gli originali o le copie già esportate. La fotocamera Android viene usata per la scansione esplicita del QR.

## Sviluppo

Prerequisiti: Flutter 3.50 / Dart 3.14; su Windows, Visual Studio con C++/ATL e Windows SDK. Per Android, setup e VST3 consulta la [guida di sviluppo](docs/SVILUPPO.md).

```powershell
.\scripts\verify.ps1
```

- [`apps/tunnel/`](apps/tunnel/README.md): app Android e Windows, runner nativi e test.
- `plugins/tunnel_audio_vst3/`: plugin **Tunnel Audio**.
- `installer/` e `scripts/`: setup, verifiche e preparazione pacchetti.
- [Stato del progetto](docs/STATO-PROGETTO.md) · [Procedura release](docs/RELEASES.md) · [Protocollo LAN](docs/protocollo-lan.md)

Il plugin usa il [VST3 SDK di Steinberg](https://github.com/steinbergmedia/vst3sdk); le licenze dei componenti SDK utilizzati sono incluse nel pacchetto del plugin. La licenza di distribuzione di Tunnel resta da definire.
