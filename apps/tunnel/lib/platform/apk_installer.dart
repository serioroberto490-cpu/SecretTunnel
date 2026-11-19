import 'package:flutter/services.dart';

enum ApkInstallOutcome { cancelled, permissionDenied, installerOpened }

/// User-initiated installation only. Android always owns the final confirmation.
class ApkInstaller {
  ApkInstaller({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('tunnel/files');

  final MethodChannel _channel;
  bool _busy = false;

  static bool isApk(String name) => name.toLowerCase().endsWith('.apk');

  Future<ApkInstallOutcome> install({
    required String sourcePath,
    required String name,
    required Future<bool> Function() confirmInstall,
    required Future<bool> Function() confirmPermission,
  }) async {
    if (!isApk(name)) throw ArgumentError('Il file non è un APK');
    if (_busy) throw StateError('Un’installazione è già in preparazione');
    _busy = true;
    try {
      if (!await confirmInstall()) return ApkInstallOutcome.cancelled;
      var allowed = await _channel.invokeMethod<bool>('canInstallApk') ?? false;
      if (!allowed) {
        if (!await confirmPermission()) return ApkInstallOutcome.cancelled;
        await _channel.invokeMethod<bool>('requestInstallPermission');
        // Never trust only the activity's return code or its earlier state.
        allowed = await _channel.invokeMethod<bool>('canInstallApk') ?? false;
        if (!allowed) return ApkInstallOutcome.permissionDenied;
      }
      await _channel.invokeMethod<void>('installApk', {
        'path': sourcePath,
        'name': name,
      });
      return ApkInstallOutcome.installerOpened;
    } finally {
      _busy = false;
    }
  }
}
