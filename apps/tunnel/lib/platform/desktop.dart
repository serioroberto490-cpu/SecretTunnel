import 'dart:io';

import 'package:flutter/services.dart';

import '../core/tunnel_service.dart';

class DesktopIntegration {
  DesktopIntegration._();
  static final instance = DesktopIntegration._();
  static const channel = MethodChannel('tunnel/desktop');
  bool startupEnabled = false;
  bool backgroundReady = false;
  bool _exiting = false;
  static const _startupKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';

  Future<bool> _readStartup() async {
    final result = await Process.run('reg.exe', [
      'query',
      _startupKey,
      '/v',
      'Tunnel',
      '/reg:64',
    ]);
    return result.exitCode == 0 &&
        result.stdout.toString().contains('"${Platform.resolvedExecutable}"');
  }

  Future<void> initialize(TunnelService service) async {
    startupEnabled = await _readStartup();
    channel.setMethodCallHandler((call) async {
      if (call.method == 'quitRequested' && !_exiting) {
        _exiting = true;
        try {
          await service.shutdown();
          await channel.invokeMethod<void>('exit');
        } on Object {
          _exiting = false;
          rethrow;
        }
      }
    });
    backgroundReady = await channel.invokeMethod<bool>('initialize') ?? false;
    if (!backgroundReady) {
      service.inform(
        'Icona di notifica non disponibile: la X ridurrà a icona Tunnel.',
      );
    }
  }

  Future<bool> startFileDrag(String path) async =>
      await channel.invokeMethod<bool>('dragFile', {'path': path}) ?? false;

  Future<bool> linkExport(String source, String destination) async =>
      await channel.invokeMethod<bool>('prepareExport', {
        'source': source,
        'destination': destination,
      }) ??
      false;

  Future<void> setStartup(bool enabled) async {
    if (enabled) {
      final result = await Process.run('reg.exe', [
        'add',
        _startupKey,
        '/v',
        'Tunnel',
        '/t',
        'REG_SZ',
        '/d',
        '"${Platform.resolvedExecutable}"',
        '/f',
        '/reg:64',
      ]);
      if (result.exitCode != 0) {
        throw StateError('Avvio automatico non configurato');
      }
    } else {
      final result = await Process.run('reg.exe', [
        'delete',
        _startupKey,
        '/v',
        'Tunnel',
        '/f',
        '/reg:64',
      ]);
      if (result.exitCode != 0 && startupEnabled) {
        throw StateError('Avvio automatico non disattivato');
      }
    }
    startupEnabled = await _readStartup();
    if (startupEnabled != enabled) {
      throw StateError('Windows non ha applicato la modifica');
    }
  }
}
