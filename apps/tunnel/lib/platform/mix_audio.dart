import 'dart:io';

import 'package:flutter/services.dart';

class MixEngineStatus {
  const MixEngineStatus({
    required this.active,
    required this.playing,
    this.error,
    this.bufferMs = 0,
    this.missing = 0,
  });
  factory MixEngineStatus.fromMap(Map<String, dynamic>? data) =>
      MixEngineStatus(
        active: data?['active'] == true,
        playing: data?['playing'] == true,
        error: data?['error'] as String?,
        bufferMs: data?['bufferMs'] as int? ?? 0,
        missing: data?['missing'] as int? ?? 0,
      );
  final bool active;
  final bool playing;
  final String? error;
  final int bufferMs;
  final int missing;
}

abstract class MixAudioPlatform {
  bool get canSend;
  bool get canReceive;
  Future<int> startSender(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  );
  Future<MixEngineStatus> senderStatus();
  Future<void> stopSender();
  Future<int> prepareReceiver();
  Future<void> configureReceiver(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  );
  Future<MixEngineStatus> receiverStatus();
  Future<void> stopReceiver();
}

class NativeMixAudio extends MixAudioPlatform {
  static const _windows = MethodChannel('tunnel/desktop');
  static const _android = MethodChannel('tunnel/mix');
  @override
  bool get canSend => Platform.isWindows;
  @override
  bool get canReceive => Platform.isAndroid;
  @override
  Future<int> startSender(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  ) async =>
      await _windows.invokeMethod<int>('mixStartSender', {
        'host': host,
        'port': port,
        'session': session,
        'key': key,
      }) ??
      (throw StateError('Avvio audio non riuscito'));
  @override
  Future<MixEngineStatus> senderStatus() async => MixEngineStatus.fromMap(
    await _windows.invokeMapMethod<String, dynamic>('mixSenderStatus'),
  );
  @override
  Future<void> stopSender() => _windows.invokeMethod<void>('mixStopSender');
  @override
  Future<int> prepareReceiver() async =>
      await _android.invokeMethod<int>('prepare') ??
      (throw StateError('Ricevitore audio non disponibile'));
  @override
  Future<void> configureReceiver(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  ) => _android.invokeMethod<void>('configure', {
    'host': host,
    'port': port,
    'session': session,
    'key': key,
  });
  @override
  Future<MixEngineStatus> receiverStatus() async => MixEngineStatus.fromMap(
    await _android.invokeMapMethod<String, dynamic>('status'),
  );
  @override
  Future<void> stopReceiver() => _android.invokeMethod<void>('stop');
}
