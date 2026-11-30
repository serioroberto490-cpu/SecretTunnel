import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'knock_pake.dart';
import 'models.dart';

const knockPath = '/v2/knock';

typedef KnockTransport = Future<Map<String, dynamic>> Function({
  required String host,
  required int atPort,
  required String fingerprint,
  required String path,
  Map<String, dynamic>? body,
  String? token,
});

class NearbyDevice {
  NearbyDevice({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    DateTime? seen,
  }) : seen = seen ?? DateTime.now();
  final String id;
  final String name;
  final String host;
  final int port;
  final DateTime seen;
  bool get online =>
      DateTime.now().difference(seen) < const Duration(seconds: 24);
}

enum KnockState {
  waiting,
  accepted,
  complete,
  rejected,
  cancelled,
  expired,
  failed,
}

class IncomingKnock {
  IncomingKnock({
    required this.requestId,
    required this.device,
    required this.expiresAt,
  });
  final String requestId;
  final NearbyDevice device;
  final DateTime expiresAt;
  KnockState state = KnockState.waiting;
  int attempts = 0;
  String? error;
  bool dismissed = false;
  KnockPinHost? _pinHost;
  KnockServerAttempt? _serverAttempt;
  String? _attemptId;
  Map<String, String>? _completedProof;
  String? get code => state == KnockState.accepted ? _pinHost?.code : null;
  bool get active =>
      state == KnockState.waiting || state == KnockState.accepted;
}

class OutgoingKnock {
  OutgoingKnock({
    required this.requestId,
    required this.device,
    required this.expiresAt,
  });
  final String requestId;
  final NearbyDevice device;
  final DateTime expiresAt;
  KnockState state = KnockState.waiting;
  String? error;
  int attempts = 0;
  KnockClientAttempt? _client;
  String? _attemptId;
  String? _attemptCode;
  bool get active =>
      state == KnockState.waiting || state == KnockState.accepted;
}

class KnockFault implements Exception {
  KnockFault(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Pairing coordinator. No PIN, verifier, proof or session is persisted.
class KnockPairing extends ChangeNotifier {
  KnockPairing({
    required this.localId,
    required this.localName,
    required this.localPort,
    required this.enabled,
    required this.transport,
    required this.trust,
    this.lifetime = const Duration(minutes: 2),
  });
  final String Function() localId;
  final String Function() localName;
  final int Function() localPort;
  final bool Function() enabled;
  final KnockTransport transport;
  final Future<void> Function(Peer peer) trust;
  final Duration lifetime;
  final Map<String, IncomingKnock> _incoming = {};
  IncomingKnock? get incoming =>
      _incoming.values.where((k) => k.active).firstOrNull;
  IncomingKnock? get latestIncoming =>
      _incoming.values.where((item) => !item.dismissed).lastOrNull;
  OutgoingKnock? outgoing;
  bool _busy = false;
  bool get busy => _busy || _preparing || _verifying;
  bool _polling = false;
  bool _preparing = false;
  bool _verifying = false;
  bool _disposed = false;
  DateTime? _lastIncoming;
  Timer? _timer;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _tick() {
    expire();
    if (outgoing?.active == true && !_polling) unawaited(_poll());
    if (incoming == null &&
        outgoing?.active != true &&
        (outgoing == null || !DateTime.now().isBefore(outgoing!.expiresAt))) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _watch() {
    _timer ??= Timer.periodic(const Duration(seconds: 2), (_) => _tick());
  }

  void expire() {
    final now = DateTime.now();
    var changed = false;
    for (final item in _incoming.values) {
      if (item.active && !now.isBefore(item.expiresAt)) {
        item.state = KnockState.expired;
        _clearIncoming(item);
        changed = true;
      }
    }
    _incoming.removeWhere(
      (_, item) => now.difference(item.expiresAt) > const Duration(minutes: 2),
    );
    final out = outgoing;
    if (out != null && !now.isBefore(out.expiresAt)) {
      if (out.active) {
        out.state = KnockState.expired;
        changed = true;
      }
      _clearSecrets();
    }
    if (changed) _changed();
  }

  void _clearSecrets() {
    outgoing?._client = null;
    outgoing?._attemptId = null;
    outgoing?._attemptCode = null;
  }

  void _clearIncoming(IncomingKnock item) {
    item._pinHost = null;
    item._serverAttempt = null;
    item._attemptId = null;
    item._completedProof = null;
  }

  void dismissIncoming() {
    for (final item in _incoming.values) {
      if (!item.active) item.dismissed = true;
    }
    _changed();
  }

  Future<void> start(NearbyDevice device) async {
    expire();
    if (_preparing ||
        _busy ||
        _verifying ||
        outgoing?.active == true ||
        incoming != null ||
        !enabled()) {
      throw KnockFault('Associazione già in corso o visibilità disattivata');
    }
    if (!validId(device.id) ||
        device.id == localId() ||
        !device.online ||
        device.port < 1 ||
        device.port > 65535) {
      throw KnockFault('Il dispositivo non è disponibile');
    }
    _preparing = true;
    _clearSecrets();
    final request = randomToken();
    try {
      final out = OutgoingKnock(
        requestId: request,
        device: device,
        expiresAt: DateTime.now().add(lifetime),
      );
      outgoing = out;
      final response = await transport(
        host: device.host,
        atPort: device.port,
        fingerprint: device.id,
        path: '$knockPath/request',
        body: {
          'request': request,
          'id': localId(),
          'name': localName(),
          'port': localPort(),
        },
      );
      if (response['request'] != request || response['state'] != 'waiting') {
        throw KnockFault('Il destinatario non ha accettato la richiesta');
      }
      _watch();
      _changed();
    } on Object {
      outgoing?.state = KnockState.failed;
      _clearSecrets();
      _changed();
      rethrow;
    } finally {
      _preparing = false;
    }
  }

  Future<void> _poll() async {
    final out = outgoing;
    if (out == null || !out.active) return;
    _polling = true;
    try {
      final response = await transport(
        host: out.device.host,
        atPort: out.device.port,
        fingerprint: out.device.id,
        path: '$knockPath/status',
        body: {'request': out.requestId, 'id': localId()},
      );
      if (!identical(outgoing, out) || !out.active) return;
      if (response['state'] == 'accepted') {
        out.state = KnockState.accepted;
      } else if (response['state'] != 'waiting' &&
          !_busy &&
          !(response['state'] == 'complete' && out._client != null)) {
        out.state = response['state'] == 'rejected'
            ? KnockState.rejected
            : response['state'] == 'failed'
            ? KnockState.failed
            : KnockState.expired;
        _clearSecrets();
      }
      _changed();
    } on Object {
      // Polling the consent status does not send a PIN or retry a transfer.
      // A temporary interruption can recover only within the original TTL.
    } finally {
      _polling = false;
    }
  }

  Future<void> acceptIncoming() async {
    expire();
    final item = incoming;
    if (item == null ||
        item.state != KnockState.waiting ||
        !enabled() ||
        _preparing) {
      throw KnockFault('Richiesta scaduta o non disponibile');
    }
    _preparing = true;
    _changed();
    try {
      final identity = KnockPake.identity(
        item.requestId,
        localId(),
        item.device.id,
      );
      final host = await Isolate.run(() => KnockPinHost.create(identity));
      if (_disposed ||
          !enabled() ||
          item.state != KnockState.waiting ||
          !DateTime.now().isBefore(item.expiresAt)) {
        throw KnockFault('Richiesta scaduta o annullata');
      }
      item._pinHost = host;
      item.state = KnockState.accepted;
    } finally {
      _preparing = false;
      _changed();
    }
  }

  void rejectIncoming() {
    if (_verifying) throw KnockFault('Attendi la verifica in corso');
    final item = incoming;
    if (item != null) {
      item.state = KnockState.rejected;
      _clearIncoming(item);
    }
    _changed();
  }

  Future<void> completeOutgoing(String code) async {
    expire();
    final item = outgoing;
    if (_busy ||
        item == null ||
        item.state != KnockState.accepted ||
        !enabled()) {
      throw KnockFault('Richiesta non disponibile');
    }
    if (!RegExp(r'^[0-9]{4}$').hasMatch(code)) {
      throw KnockFault('Inserisci le quattro cifre mostrate dal destinatario');
    }
    _busy = true;
    item.error = null;
    _changed();
    final identity = KnockPake.identity(
      item.requestId,
      item.device.id,
      localId(),
    );
    try {
      if (_disposed || !enabled()) throw KnockFault('Associazione annullata');
      if (item._client == null || item._attemptCode != code) {
        _clearSecrets();
        final challenge = await transport(
          host: item.device.host,
          atPort: item.device.port,
          fingerprint: item.device.id,
          path: '$knockPath/challenge',
          body: {'request': item.requestId, 'id': localId()},
        );
        item.attempts++;
        final salt = challenge['salt'] as String;
        final serverPublic = challenge['public'] as String;
        final attemptId = challenge['attempt'] as String;
        if (!validToken(attemptId)) throw KnockFault('Risposta non valida');
        final client = await Isolate.run(
          () => KnockClientAttempt.create(
            identity: identity,
            code: code,
            salt: salt,
            serverPublic: serverPublic,
          ),
        );
        if (!item.active ||
            !enabled() ||
            !DateTime.now().isBefore(item.expiresAt)) {
          throw KnockFault('Richiesta annullata o scaduta');
        }
        item._client = client;
        item._attemptId = attemptId;
        item._attemptCode = code;
      }
      final client = item._client!;
      if (!item.active ||
          !enabled() ||
          !DateTime.now().isBefore(item.expiresAt)) {
        throw KnockFault('Richiesta annullata o scaduta');
      }
      final result = await transport(
        host: item.device.host,
        atPort: item.device.port,
        fingerprint: item.device.id,
        path: '$knockPath/proof',
        body: {
          'request': item.requestId,
          'id': localId(),
          'attempt': item._attemptId,
          'public': client.publicValue,
          'proof': client.proof,
        },
      );
      final key = client.verify(result['proof'] as String);
      if (!item.active ||
          !enabled() ||
          !DateTime.now().isBefore(item.expiresAt)) {
        throw KnockFault('Richiesta annullata o scaduta');
      }
      final tokens = KnockPake.tokens(key, identity);
      await trust(
        Peer(
          id: item.device.id,
          name: item.device.name,
          host: item.device.host,
          port: item.device.port,
          sendToken: tokens.toPinHost,
          receiveToken: tokens.toPinClient,
        )..seen = DateTime.now(),
      );
      item.state = KnockState.complete;
      _clearSecrets();
    } on Object catch (error) {
      // Preserve the same public/proof after a lost response, so an explicit
      // retry can recover without authorizing a second peer or guessing again.
      if (error is FormatException || error is HttpException) _clearSecrets();
      item.error = 'Associazione non riuscita: controlla il codice e la rete.';
      if (item.attempts >= 3 && item._client == null) {
        item.state = KnockState.failed;
        _clearSecrets();
        item.error = 'Tre tentativi esauriti. Serve una nuova bussata.';
      }
      rethrow;
    } finally {
      _busy = false;
      _changed();
    }
  }

  Future<void> cancelOutgoing() async {
    final out = outgoing;
    if (out == null || !out.active || _busy) return;
    out.state = KnockState.cancelled;
    _clearSecrets();
    _changed();
    try {
      await transport(
        host: out.device.host,
        atPort: out.device.port,
        fingerprint: out.device.id,
        path: '$knockPath/cancel',
        body: {'request': out.requestId, 'id': localId()},
      );
    } on Object {
      /* The remote request still expires automatically. */
    }
  }

  void dismissOutgoing() {
    if (outgoing?.active == true || _preparing || _verifying) return;
    outgoing = null;
    _clearSecrets();
    _changed();
  }

  String _string(Map<String, dynamic> body, String key, int max) {
    final value = body[key];
    if (value is! String || value.length > max) {
      throw KnockFault('Richiesta non valida');
    }
    return value;
  }

  Future<Map<String, dynamic>> handle(
    String path,
    Map<String, dynamic> body,
    String remoteHost,
  ) async {
    expire();
    final request = _string(body, 'request', 43);
    final peerId = _string(body, 'id', 64);
    if (!validToken(request) || !validId(peerId) || peerId == localId()) {
      throw KnockFault('Richiesta non valida');
    }
    if (path == '$knockPath/request') {
      if (!enabled() || outgoing?.active == true || _preparing) {
        throw KnockFault('Il dispositivo non accetta bussate');
      }
      final prior = _incoming[request];
      if (prior != null && prior.device.id == peerId) {
        return {'request': request, 'state': prior.state.name};
      }
      if (incoming != null ||
          _incoming.length >= 8 ||
          (_lastIncoming != null &&
              DateTime.now().difference(_lastIncoming!) <
                  const Duration(seconds: 30))) {
        throw KnockFault('Attendi prima di bussare di nuovo');
      }
      final name = _string(body, 'name', 180);
      final port = body['port'];
      if (port is! int || port < 1 || port > 65535) {
        throw KnockFault('Porta non valida');
      }
      _lastIncoming = DateTime.now();
      _incoming[request] = IncomingKnock(
        requestId: request,
        device: NearbyDevice(
          id: peerId,
          name: displayName(name)
              .substring(0, displayName(name).length.clamp(0, 40)),
          host: remoteHost,
          port: port,
        ),
        expiresAt: DateTime.now().add(lifetime),
      );
      _watch();
      _changed();
      return {'request': request, 'state': 'waiting'};
    }
    if (path == '$knockPath/status' || path == '$knockPath/cancel') {
      final item = _incoming[request];
      if (item == null ||
          item.device.id != peerId ||
          item.device.host != remoteHost) {
        throw KnockFault('Richiesta non disponibile');
      }
      if (path.endsWith('/cancel') && !_verifying && item.active) {
        item.state = KnockState.cancelled;
        _clearIncoming(item);
        _changed();
      }
      return {'request': request, 'state': item.state.name};
    }
    final out = _incoming[request];
    if (out == null ||
        out.device.id != peerId ||
        out.device.host != remoteHost ||
        !enabled() ||
        !DateTime.now().isBefore(out.expiresAt)) {
      throw KnockFault('Bussata scaduta o non disponibile');
    }
    if (path == '$knockPath/challenge') {
      if (out.state != KnockState.accepted ||
          out._pinHost == null ||
          _verifying) {
        throw KnockFault('Associazione non disponibile');
      }
      if (out._serverAttempt == null) {
        if (out.attempts >= 3 || _preparing) {
          throw KnockFault('Tentativi esauriti');
        }
        out.attempts++;
        _preparing = true;
        try {
          final host = out._pinHost!;
          final attempt = await Isolate.run(host.challenge);
          if (!out.active ||
              !enabled() ||
              !DateTime.now().isBefore(out.expiresAt)) {
            throw KnockFault('Bussata scaduta');
          }
          out._serverAttempt = attempt;
          out._attemptId = randomToken();
        } finally {
          _preparing = false;
        }
      }
      return {
        'attempt': out._attemptId,
        'salt': base64Url.encode(out._pinHost!.salt),
        'public': out._serverAttempt!.publicValue,
      };
    }
    if (path == '$knockPath/proof') {
      final attempt = _string(body, 'attempt', 43);
      final public = _string(body, 'public', 768);
      final proof = _string(body, 'proof', 64);
      if (out._completedProof != null &&
          out.state == KnockState.complete &&
          out._completedProof!['attempt'] == attempt &&
          out._completedProof!['public'] == public &&
          out._completedProof!['clientProof'] == proof) {
        return {'proof': out._completedProof!['serverProof']};
      }
      if (out._serverAttempt == null ||
          attempt != out._attemptId ||
          _verifying ||
          !out.active) {
        throw KnockFault('Tentativo non disponibile');
      }
      _verifying = true;
      final server = out._serverAttempt!;
      // Consume before verification: at most one guess per challenge.
      out._serverAttempt = null;
      out._attemptId = null;
      try {
        final verified = await Isolate.run(() => server.verify(public, proof));
        if (!out.active ||
            !enabled() ||
            !DateTime.now().isBefore(out.expiresAt)) {
          throw KnockFault('Richiesta scaduta o annullata');
        }
        final tokens = KnockPake.tokens(
          verified.key,
          KnockPake.identity(request, localId(), peerId),
        );
        await trust(
          Peer(
            id: peerId,
            name: out.device.name,
            host: out.device.host,
            port: out.device.port,
            sendToken: tokens.toPinClient,
            receiveToken: tokens.toPinHost,
          )..seen = DateTime.now(),
        );
        out._completedProof = {
          'attempt': attempt,
          'public': public,
          'clientProof': proof,
          'serverProof': verified.proof,
        };
        out.state = KnockState.complete;
        out._pinHost = null;
        _changed();
        return {'proof': verified.proof};
      } on Object {
        if (out.attempts >= 3) {
          out.state = KnockState.failed;
          _clearIncoming(out);
        }
        _changed();
        throw KnockFault(
          'Codice non corretto, identità non verificata o tentativi esauriti',
        );
      } finally {
        _verifying = false;
      }
    }
    throw KnockFault('Comando di associazione non valido');
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    for (final item in _incoming.values) {
      if (item.active) item.state = KnockState.cancelled;
      _clearIncoming(item);
    }
    if (outgoing?.active == true) outgoing!.state = KnockState.cancelled;
    _clearSecrets();
    _changed();
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }
}
