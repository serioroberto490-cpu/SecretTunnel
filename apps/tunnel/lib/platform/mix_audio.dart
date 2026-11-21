import 'dart:io';

import 'package:flutter/services.dart';

import '../core/mix_fault.dart';
import 'mix_source.dart';

class MixEngineStatus {
  const MixEngineStatus({
    required this.active,
    required this.playing,
    this.error,
    this.bufferMs = 0,
    this.missing = 0,
    this.udpConfirmed = false,
    this.packets = 0,
    this.renderedFrames = 0,
    this.refilling = false,
  });
  factory MixEngineStatus.fromMap(Map<String, dynamic>? data) =>
      MixEngineStatus(
        active: data?['active'] == true,
        playing: data?['playing'] == true,
        error: data?['issue'] is String && (data!['issue'] as String).isNotEmpty
            ? MixFault(data['issue'] as String).message
            : data?['error'] as String?,
        bufferMs: data?['bufferMs'] as int? ?? 0,
        missing: data?['missing'] as int? ?? 0,
        udpConfirmed: data?['udpConfirmed'] == true,
        packets: data?['packets'] as int? ?? 0,
        renderedFrames: data?['renderedFrames'] as int? ?? 0,
        refilling: data?['refilling'] == true,
      );
  final bool active;
  final bool playing;
  final String? error;
  final int bufferMs;
  final int missing;
  final bool udpConfirmed;
  final int packets;
  final int renderedFrames;
  final bool refilling;
}

abstract class MixAudioPlatform {
  bool get canSend;
  bool get canReceive;
  Future<bool> sourcePresent() async => false;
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
  Future<bool> sourcePresent() async =>
      (await const MixSourceProbe().read()).available;
  @override
  Future<int> startSender(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  ) async {
    try {
      return await _windows.invokeMethod<int>('mixStartSender', {
            'host': host,
            'port': port,
            'session': session,
            'key': key,
          }) ??
          (throw const MixFault('mix_unavailable'));
    } on PlatformException catch (error) {
      throw MixFault(
        MixFault.messages.containsKey(error.code)
            ? error.code
            : 'mix_unavailable',
      );
    }
  }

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
