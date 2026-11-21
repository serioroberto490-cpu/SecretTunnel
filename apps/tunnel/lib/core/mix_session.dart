import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../platform/mix_audio.dart';
import 'knock_pairing.dart' show KnockTransport;
import 'mix_check_guard.dart';
import 'mix_fault.dart';
import 'models.dart';

/// Authenticated control plane only. Keys are ephemeral, never persisted.
/// Native playback/UDP feedback, not a UI animation, determines "listening".
class MixSession extends ChangeNotifier {
  MixSession({
    required this.platform,
    required this.guard,
    required this.transport,
    required this.isTrusted,
    required this.onError,
  });
  final MixAudioPlatform platform;
  final MixCheckGuard guard;
  final KnockTransport transport;
  final bool Function(Peer) isTrusted;
  final void Function(String) onError;
  Peer? _peer;
  MixCheckRole? _role;
  String? _remoteSession;
  String? _lease;
  Timer? _timer;
  int _epoch = 0;
  bool _polling = false;
  bool _disposed = false;
  bool _starting = false;
  Future<void>? _stop;
  MixEngineStatus? status;
  String? diagnosticError;
  String? diagnosticPeer;
  MixEngineStatus? diagnosticStatus;
  bool requestAccepted = false;
  String phase = '';
  Peer? get peer => _peer;
  bool get active => _peer != null || _starting;
  bool get receiving => _peer != null && _role == MixCheckRole.receiver;
  bool isListeningTo(String id) =>
      receiving &&
      _peer?.id == id &&
      status?.active == true &&
      status?.playing == true;
  bool blocksFiles(String peerId) => _peer?.id == peerId;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _recordFailure(Object error) {
    diagnosticError = switch (error) {
      MixFault fault => fault.message,
      SocketException() || TimeoutException() || HandshakeException() => 'Connessione al PC non riuscita: controlla che Tunnel sia aperto e sulla stessa rete.',
      PlatformException(:final message) =>
        message ?? 'Android non ha potuto avviare l’uscita audio.',
      FormatException(:final message) => message,
      _ => const MixFault('mix_unavailable').message,
    };
    _changed();
  }

  void clearDiagnostic() {
    if (active) return;
    diagnosticPeer = null;
    diagnosticError = null;
    diagnosticStatus = null;
    requestAccepted = false;
    phase = '';
    _changed();
  }

  Uint8List _random(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List.generate(length, (_) => random.nextInt(256)),
    );
  }

  void _check(int epoch) {
    if (_disposed || epoch != _epoch || _peer == null || !isTrusted(_peer!)) {
      throw StateError('Sessione audio annullata o associazione revocata');
    }
  }

  void _begin(Peer peer, MixCheckRole role) {
    if (active || _stop != null) throw const MixFault('mix_busy');
    if (!isTrusted(peer)) throw StateError('Dispositivo non associato');
    late final MixCheckLease lease;
    try {
      lease = guard.begin(peer.id, role: role);
    } on StateError {
      throw MixFault(guard.lease != null ? 'mix_busy' : 'mix_transfer_busy');
    }
    _peer = peer;
    _role = role;
    _lease = lease.id;
    _starting = true;
    status = null;
    diagnosticStatus = null;
    diagnosticError = null;
    diagnosticPeer = peer.name;
    requestAccepted = false;
    phase = role == MixCheckRole.sender
        ? 'Controllo sorgente REAPER'
        : 'Preparazione uscita Android';
    _changed();
  }

  Future<Map<String, dynamic>> acceptStart(
    Peer peer,
    String remoteHost,
    Map<String, dynamic> body,
  ) async {
    if (!platform.canSend) {
      throw StateError('Questo dispositivo non invia audio');
    }
    final port = body['port'];
    if (port is! int ||
        port < 1 ||
        port > 65535 ||
        !validToken(body['request'] as String? ?? '')) {
      throw const FormatException('Richiesta audio non valida');
    }
    _begin(peer, MixCheckRole.sender);
    final epoch = ++_epoch;
    final key = _random(32), session = _random(16);
    try {
      _remoteSession = _lease;
      final bound = await platform.startSender(remoteHost, port, session, key);
      _check(epoch);
      if (bound < 1 || bound > 65535) {
        throw StateError('Porta audio non valida');
      }
      _starting = false;
      requestAccepted = true;
      phase = 'In attesa di conferma UDP dal telefono';
      _watch();
      return {
        'request': body['request'],
        'id': _remoteSession,
        'port': bound,
        'session': base64Url.encode(session),
        'key': base64Url.encode(key),
        'rate': 48000,
        'channels': 2,
        'format': 'f32le',
        'protocol': 'tmx1',
      };
    } on Object catch (error) {
      if (epoch == _epoch) {
        _recordFailure(error);
        await stop();
      }
      rethrow;
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  Future<void> listen(Peer peer) async {
    if (!platform.canReceive) {
      throw StateError('Ascolto disponibile su Android');
    }
    try {
      _begin(peer, MixCheckRole.receiver);
    } on MixFault catch (error) {
      if (!active) {
        clearDiagnostic();
        diagnosticPeer = peer.name;
        phase = 'Richiesta non avviata';
        _recordFailure(error);
      }
      rethrow;
    }
    final epoch = ++_epoch;
    Uint8List? key;
    try {
      final port = await platform.prepareReceiver();
      _check(epoch);
      phase = 'Richiesta di ascolto inviata al PC';
      _changed();
      final request = randomToken();
      final offer = await transport(
        host: peer.host,
        atPort: peer.port,
        fingerprint: peer.id,
        path: '/v1/mix/start',
        token: peer.sendToken,
        body: {'port': port, 'request': request},
      );
      _check(epoch);
      if (offer['request'] != request ||
          offer['rate'] != 48000 ||
          offer['channels'] != 2 ||
          offer['format'] != 'f32le' ||
          offer['protocol'] != 'tmx1' ||
          offer['port'] is! int ||
          (offer['port'] as int) < 1 ||
          (offer['port'] as int) > 65535 ||
          !validToken(offer['id'] as String? ?? '')) {
        throw const FormatException('Formato audio non supportato');
      }
      final encodedKey = offer['key'], encodedSession = offer['session'];
      if (encodedKey is! String ||
          encodedKey.length != 44 ||
          encodedSession is! String ||
          encodedSession.length != 24) {
        throw const FormatException('Credenziali di sessione non valide');
      }
      late final Uint8List session;
      try {
        key = base64Url.decode(encodedKey);
        session = base64Url.decode(encodedSession);
      } on FormatException {
        // Never include secret input in a FormatException shown by the UI.
        throw const FormatException('Credenziali di sessione non valide');
      }
      if (key.length != 32 || session.length != 16) {
        throw const FormatException('Credenziali di sessione non valide');
      }
      _remoteSession = offer['id'] as String;
      requestAccepted = true;
      phase = 'In attesa dei pacchetti UDP dal PC';
      await platform.configureReceiver(
        peer.host,
        offer['port'] as int,
        session,
        key,
      );
      _check(epoch);
      _starting = false;
      _watch();
    } on Object catch (error) {
      if (epoch == _epoch) {
        _recordFailure(error);
        await stop();
      }
      rethrow;
    } finally {
      key?.fillRange(0, key.length, 0);
    }
  }

  void _watch() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(refresh());
    });
    _changed();
  }

  Future<void> refresh() async {
    if (!active || _starting || _polling || _disposed || _stop != null) return;
    _polling = true;
    final epoch = _epoch;
    try {
      final current = _role == MixCheckRole.sender
          ? await platform.senderStatus()
          : await platform.receiverStatus();
      if (epoch != _epoch || _disposed) return;
      _check(epoch);
      status = current;
      diagnosticStatus = current;
      if (current.playing) {
        phase = receiving
            ? 'Uscita Android in riproduzione'
            : 'Il telefono conferma la riproduzione';
      } else if (receiving && current.refilling) {
        phase = 'Flusso discontinuo: ricarico il buffer audio';
      } else if (receiving &&
          current.packets > 0 &&
          current.renderedFrames > 0) {
        phase = 'Riproduzione Android interrotta';
      } else if (receiving && current.packets > 0) {
        phase = 'Pacchetti ricevuti, carico il buffer audio';
      } else if (!receiving && current.udpConfirmed) {
        phase = 'UDP confermato, attendo la riproduzione sul telefono';
      }
      if (!current.active) {
        final error = current.error;
        diagnosticError = error;
        if (error != null) phase = 'Check audio interrotto';
        await stop();
        if (error != null) onError(error);
        return;
      }
      if (current.playing) {
        _peer!.seen = DateTime.now();
        // On Android a paused Flutter UI may miss a local lease deadline.
        // The native service still owns playback; re-establish the file gate
        // BEFORE reopening the file server on resume.
        if (guard.lease == null) {
          _lease = guard.begin(_peer!.id, role: _role!).id;
        }
        if (guard.lease!.phase == MixCheckPhase.preparing) {
          guard.confirmPlayback(_lease!);
        } else {
          guard.renewFromPlayback(_lease!);
        }
      }
      _changed();
    } on Object {
      if (epoch == _epoch && !_disposed) {
        diagnosticError =
            'Check audio interrotto: controlla la sorgente e la rete locale.';
        await stop();
        onError(diagnosticError!);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> acceptStop(Peer peer, Map<String, dynamic> body) async {
    if (_peer?.id != peer.id || body['id'] != _remoteSession) {
      throw StateError('Sessione non disponibile');
    }
    await stop(notifyRemote: false);
  }

  Future<void> resetOrphanOnBoot() async {
    if (platform.canReceive && !active) {
      final current = await platform.receiverStatus();
      if (current.active) await platform.stopReceiver();
    }
  }

  void suspendUiPolling() {
    if (receiving) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> resumeUiPolling() async {
    await refresh();
    if (active && !_starting) _watch();
  }

  Future<void> stop({bool notifyRemote = true}) {
    if (_stop != null) return _stop!;
    if (!active) return Future.value();
    final operation = _doStop(notifyRemote);
    _stop = operation;
    return operation.whenComplete(() => _stop = null);
  }

  Future<void> _doStop(bool notifyRemote) async {
    ++_epoch;
    _timer?.cancel();
    _timer = null;
    final oldPeer = _peer,
        remote = _remoteSession,
        lease = _lease,
        role = _role;
    try {
      if (role == MixCheckRole.sender) {
        if (requestAccepted) {
          try {
            final snapshot = await platform.senderStatus();
            diagnosticStatus = snapshot;
            diagnosticError ??= snapshot.error;
          } on Object {
            // A diagnostics failure must not prevent native shutdown.
          }
        }
        await platform.stopSender();
      }
      if (role == MixCheckRole.receiver) await platform.stopReceiver();
    } finally {
      if (lease != null) guard.finish(lease);
      _peer = null;
      _role = null;
      _lease = null;
      _remoteSession = null;
      _starting = false;
      status = null;
      if (diagnosticError == null) phase = 'Ascolto terminato';
      _changed();
    }
    if (notifyRemote && oldPeer != null && remote != null) {
      unawaited(
        transport(
          host: oldPeer.host,
          atPort: oldPeer.port,
          fingerprint: oldPeer.id,
          path: '/v1/mix/stop',
          token: oldPeer.sendToken,
          body: {'id': remote},
        ).catchError((Object _) => <String, dynamic>{}),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_epoch;
    _timer?.cancel();
    super.dispose();
  }
}
