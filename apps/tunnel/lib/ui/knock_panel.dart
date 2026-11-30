import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/knock_pairing.dart';

class KnockPanel extends StatefulWidget {
  const KnockPanel({required this.pairing, required this.run, super.key});
  final KnockPairing pairing;
  final Future<void> Function(Future<void> Function()) run;

  @override
  State<KnockPanel> createState() => _KnockPanelState();
}

class _KnockPanelState extends State<KnockPanel> {
  final _code = TextEditingController();
  String? _request;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _status(KnockState state) => switch (state) {
    KnockState.waiting => 'In attesa che il destinatario accetti…',
    KnockState.accepted => 'Il destinatario ha accettato.',
    KnockState.complete => 'Bagni associati.',
    KnockState.rejected => 'Bussata rifiutata.',
    KnockState.cancelled => 'Bussata annullata.',
    KnockState.expired => 'Bussata scaduta. Puoi bussare di nuovo.',
    KnockState.failed => 'Associazione non riuscita. Serve una nuova bussata.',
  };

  @override
  Widget build(BuildContext context) {
    final pairing = widget.pairing;
    final incoming = pairing.incoming ?? pairing.latestIncoming;
    final outgoing = pairing.outgoing;
    if (_request != outgoing?.requestId) {
      _request = outgoing?.requestId;
      _code.clear();
    }
    if (incoming == null && outgoing == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (incoming != null) ...[
              Text(
                '${incoming.device.name} bussa al tuo Bagno',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Il nome in rete non è verificato. Accetta solo se stai associando un tuo dispositivo.',
              ),
              if (!incoming.active) ...[
                Text(incoming.error ?? _status(incoming.state)),
                TextButton(
                  onPressed: pairing.dismissIncoming,
                  child: const Text('Chiudi'),
                ),
              ],
              if (incoming.state == KnockState.waiting)
                Wrap(
                  spacing: 12,
                  children: [
                    FilledButton(
                      onPressed: pairing.busy
                          ? null
                          : () => widget.run(pairing.acceptIncoming),
                      child: const Text('Accetta'),
                    ),
                    TextButton(
                      onPressed: () =>
                          widget.run(() async => pairing.rejectIncoming()),
                      child: const Text('Rifiuta'),
                    ),
                  ],
                ),
              if (incoming.code case final code?) ...[
                const Text(
                  'Digita questo codice sul dispositivo che ha bussato.',
                ),
                SelectableText(
                  code,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Text('Monouso · scade entro due minuti'),
                TextButton(
                  onPressed: () =>
                      widget.run(() async => pairing.rejectIncoming()),
                  child: const Text('Annulla'),
                ),
              ],
            ],
            if (outgoing != null) ...[
              Text('Hai bussato a ${outgoing.device.name}'),
              Text(outgoing.error ?? _status(outgoing.state)),
              if (outgoing.state == KnockState.accepted) ...[
                const Text(
                  'Inserisci il codice mostrato sul dispositivo che ha ricevuto la bussata.',
                ),
                TextField(
                  controller: _code,
                  enabled: !pairing.busy,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 4,
                  decoration: const InputDecoration(
                    labelText: 'Codice a quattro cifre',
                  ),
                ),
                FilledButton(
                  onPressed: pairing.busy
                      ? null
                      : () => widget.run(
                          () => pairing.completeOutgoing(_code.text),
                        ),
                  child: Text(pairing.busy ? 'Verifica…' : 'Associa'),
                ),
              ],
              TextButton(
                onPressed: pairing.busy
                    ? null
                    : () => widget.run(() async {
                        if (outgoing.active) {
                          await pairing.cancelOutgoing();
                        } else {
                          pairing.dismissOutgoing();
                        }
                      }),
                child: Text(outgoing.active ? 'Annulla bussata' : 'Chiudi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
