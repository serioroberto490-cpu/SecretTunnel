import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/platform/apk_installer.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tunnel/files');
  late List<MethodCall> calls;
  late ApkInstaller installer;
  const source = '/private/tunnel-v1/inbox/file.bin';

  setUp(() {
    calls = [];
    installer = ApkInstaller(channel: channel);
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });
  void respond(Future<Object?> Function(MethodCall) handler) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call);
      return handler(call);
    });
  }

  Future<ApkInstallOutcome> start({
    Future<bool> Function()? confirm,
    Future<bool> Function()? permission,
    String name = 'prova.apk',
  }) => installer.install(
    sourcePath: source,
    name: name,
    confirmInstall: confirm ?? () async => true,
    confirmPermission: permission ?? () async => true,
  );

  test('L’annullamento non controlla permessi né apre l’installer', () async {
    respond((_) async => throw StateError('Non deve essere chiamato'));
    expect(
      await start(confirm: () async => false),
      ApkInstallOutcome.cancelled,
    );
    expect(calls, isEmpty);
  });

  test('Se già autorizzata apre solo l’installer dopo il consenso', () async {
    var confirmed = false;
    respond((call) async {
      expect(confirmed, isTrue);
      return call.method == 'canInstallApk' ? true : null;
    });
    expect(
      await start(
        confirm: () async {
          confirmed = true;
          return true;
        },
      ),
      ApkInstallOutcome.installerOpened,
    );
    expect(calls.map((call) => call.method), ['canInstallApk', 'installApk']);
    expect(calls.last.arguments, {'path': source, 'name': 'prova.apk'});
  });

  test('Non apre le impostazioni se la spiegazione viene annullata', () async {
    respond((_) async => false);
    expect(
      await start(permission: () async => false),
      ApkInstallOutcome.cancelled,
    );
    expect(calls.map((call) => call.method), ['canInstallApk']);
  });

  test('Dopo le impostazioni ricontrolla il permesso e prosegue', () async {
    var checks = 0;
    respond((call) async {
      if (call.method == 'canInstallApk') return ++checks > 1;
      if (call.method == 'requestInstallPermission') return true;
      return null;
    });
    expect(await start(), ApkInstallOutcome.installerOpened);
    expect(calls.map((call) => call.method), [
      'canInstallApk',
      'requestInstallPermission',
      'canInstallApk',
      'installApk',
    ]);
  });

  test('Se il permesso manca ancora non apre l’installer', () async {
    respond((call) async => call.method == 'requestInstallPermission');
    expect(await start(), ApkInstallOutcome.permissionDenied);
    expect(calls.where((call) => call.method == 'installApk'), isEmpty);
  });

  test(
    'Un blocco Android non viene scambiato per installazione riuscita',
    () async {
      respond((call) async {
        if (call.method == 'canInstallApk') return true;
        throw PlatformException(
          code: 'install_blocked',
          message: 'Bloccato da Android',
        );
      });
      await expectLater(start(), throwsA(isA<PlatformException>()));
      // A failed request must not leave the controller stuck in busy state.
      expect(
        await start(confirm: () async => false),
        ApkInstallOutcome.cancelled,
      );
    },
  );

  test('Accetta estensione maiuscola e rifiuta file non APK', () async {
    respond((call) async => call.method == 'canInstallApk' ? true : null);
    expect(await start(name: 'prova.APK'), ApkInstallOutcome.installerOpened);
    calls.clear();
    await expectLater(start(name: 'prova.pdf'), throwsArgumentError);
    expect(calls, isEmpty);
  });

  test('Due tocchi non avviano due richieste concorrenti', () async {
    final confirmation = Completer<bool>();
    final first = start(confirm: () => confirmation.future);
    await expectLater(start(), throwsStateError);
    confirmation.complete(false);
    expect(await first, ApkInstallOutcome.cancelled);
    expect(calls, isEmpty);
  });
}
