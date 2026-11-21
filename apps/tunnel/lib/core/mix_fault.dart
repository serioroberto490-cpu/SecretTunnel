/// Whitelisted public audio errors. Never forward arbitrary native text/keys.
class MixFault implements Exception {
  const MixFault(this.code);
  final String code;
  static const messages = {
    'mix_source_missing': 'Tunnel Audio non rilevato: inserisci il VST3, non in bypass/offline. Avvia REAPER e Tunnel con lo stesso utente Windows.',
    'mix_source_disabled': 'Sorgente VST3 disabilitata: clicca sulla porta nel plugin e attendi lo stato PRONTO.',
    'mix_source_rate': 'Sample rate non compatibile: imposta progetto e dispositivo REAPER a 48000 Hz.',
    'mix_source_realtime': 'REAPER non fornisce blocchi in tempo reale. Controlla il motivo sotto la porta del VST3: elaborazione sospesa, anticipativa o offline.',
    'mix_source_occupied': 'Bridge audio occupato: lascia una sola istanza Tunnel Audio attiva e termina altri check.',
    'mix_source_stalled': 'REAPER non sta elaborando audio: premi Play e controlla bypass, mute e plugin offline.',
    'mix_network': 'Audio non confermato dal telefono: controlla Wi-Fi e firewall privato (UDP), poi riprova.',
    'mix_overflow': 'Check interrotto per accumulo audio: controlla carico del PC e rete, poi riprova.',
    'mix_transfer_busy': 'Attendi la fine del trasferimento già avviato prima di ascoltare il mix.',
    'mix_busy':
        'Un check audio è già in corso: interrompilo prima di riprovare.',
    'mix_unauthorized':
        'Dispositivo non autorizzato: controlla l’associazione con il PC.',
    'mix_version':
        'Aggiorna Tunnel sul PC e sul telefono per usare il check mix.',
    'mix_unavailable': 'Check audio non disponibile: controlla lo stato nel VST3 e la connessione locale.',
  };
  String get message => messages[code] ?? messages['mix_unavailable']!;
  @override
  String toString() => message;
}
