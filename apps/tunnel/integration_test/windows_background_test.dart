import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tunnel/app.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/tunnel_service.dart';
import 'package:tunnel/platform/desktop.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('La X nasconde la finestra e la ricezione TLS resta attiva', (
    tester,
  ) async {
    if (!Platform.isWindows) return;
    final root = await Directory.systemTemp.createTemp('tunnel-hidden-');
    final receiver = TunnelService(
      root: Directory('${root.path}/receiver'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
    );
    final sender = TunnelService(
      root: Directory('${root.path}/sender'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
    );
    try {
      await tester.runAsync(() async {
        await receiver.initialize();
        await sender.initialize();
        await DesktopIntegration.instance.initialize(receiver);
      });
      await tester.pumpWidget(TunnelApp(service: receiver));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await sender.pair(receiver.createInvitation('127.0.0.1').link);
        await DesktopIntegration.channel.invokeMethod<void>('hide');
        final state = await DesktopIntegration.channel
            .invokeMapMethod<String, dynamic>('windowState');
        expect(state!['visible'], isFalse);
        expect(state['tray'], isTrue);
        expect(receiver.listening, isTrue);
        final file = File('${root.path}/prova-background.txt');
        await file.writeAsString('Ricevuto anche dopo aver premuto X.');
        final job = await sender.enqueue(file, 'prova-background.txt', [
          receiver.id,
        ]);
        await sender.sendPending();
        expect(job.complete, isTrue, reason: job.error);
        expect(receiver.inbox, hasLength(1));
        expect(
          await receiver.inboxFile(receiver.inbox.single).readAsString(),
          await file.readAsString(),
        );
        await DesktopIntegration.channel.invokeMethod<void>('show');
      });
    } finally {
      // Remove UI listeners before disposing the temporary services.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await DesktopIntegration.channel.invokeMethod<void>('show');
        await sender.shutdown();
        await receiver.shutdown();
        await root.delete(recursive: true);
      });
    }
  });
}
