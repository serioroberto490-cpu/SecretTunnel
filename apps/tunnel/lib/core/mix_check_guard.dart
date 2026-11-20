import 'dart:async';

import 'package:flutter/foundation.dart';

import 'models.dart';

enum MixCheckPhase { preparing, listening }

enum MixCheckRole { sender, receiver }

/// Peer-scoped file priority. This is NOT a network authorization mechanism.
/// Only the authenticated audio-session controller may grant/renew a
/// lease, and only after native playback confirms that it is alive.
class MixCheckLease {
  MixCheckLease._(this.id, this.peerId, this.role, this.expiresAt);
  final String id;
  final String peerId;
  final MixCheckRole role;
  DateTime expiresAt;
  MixCheckPhase phase = MixCheckPhase.preparing;
}

class MixCheckGuard extends ChangeNotifier {
  MixCheckGuard({
    required this.hasActiveTransfer,
    DateTime Function()? now,
    this.leaseDuration = const Duration(seconds: 15),
  }) : _now = now ?? DateTime.now;

  final bool Function(String peerId) hasActiveTransfer;
  final DateTime Function() _now;
  final Duration leaseDuration;
  MixCheckLease? _lease;
  Timer? _expiry;
  bool _disposed = false;

  MixCheckLease? get lease {
    final current = _lease;
    return current != null && _now().isBefore(current.expiresAt)
        ? current
        : null;
  }

  bool blocksFiles(String peerId) => lease?.peerId == peerId;
  bool isListening(String peerId) =>
      lease?.peerId == peerId && _lease?.phase == MixCheckPhase.listening;

  MixCheckLease begin(String peerId, {required MixCheckRole role}) {
    if (_disposed) throw StateError('Controllo audio chiuso');
    expire();
    if (!validId(peerId)) throw ArgumentError('Dispositivo non valido');
    if (_lease != null) throw StateError('Un check audio è già in corso');
    if (hasActiveTransfer(peerId)) {
      throw StateError(
        'Attendi il trasferimento già avviato prima di iniziare il check audio',
      );
    }
    final next = MixCheckLease._(
      randomToken(),
      peerId,
      role,
      _now().add(leaseDuration),
    );
    _lease = next;
    _scheduleExpiry();
    notifyListeners();
    return next;
  }

  void confirmPlayback(String id) {
    final current = _require(id);
    current.phase = MixCheckPhase.listening;
    _renew(current);
  }

  void renewFromPlayback(String id) {
    final current = _require(id);
    if (current.phase != MixCheckPhase.listening) {
      throw StateError('Il ricevitore non ha confermato la riproduzione');
    }
    _renew(current);
  }

  MixCheckLease _require(String id) {
    expire();
    final current = _lease;
    if (_disposed || current == null || current.id != id) {
      throw StateError('Sessione audio non disponibile o scaduta');
    }
    return current;
  }

  void _renew(MixCheckLease current) {
    current.expiresAt = _now().add(leaseDuration);
    _scheduleExpiry();
    notifyListeners();
  }

  void _scheduleExpiry() {
    _expiry?.cancel();
    _expiry = Timer(leaseDuration, expire);
  }

  void expire() {
    final current = _lease;
    if (current != null && !_now().isBefore(current.expiresAt)) {
      stop();
    }
  }

  void finish(String id) {
    if (_lease?.id == id) stop();
  }

  void revoke(String peerId) {
    if (_lease?.peerId == peerId) stop();
  }

  void stop() {
    _expiry?.cancel();
    _expiry = null;
    if (_lease == null) return;
    _lease = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }
}
