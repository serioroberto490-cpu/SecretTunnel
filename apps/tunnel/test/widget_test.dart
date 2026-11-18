import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/app.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/models.dart';
import 'package:tunnel/core/tunnel_service.dart';

void main() {
  TunnelService fixture() {
    final service = TunnelService(
      root: Directory.systemTemp,
      secrets: MemorySecretStore(),
      discovery: false,
    );
    service.peers.addAll([
      Peer(
        id: 'studio',
        name: 'PC Studio',
        host: '127.0.0.1',
        port: 1,
        sendToken: '',
        receiveToken: '',
      )..seen = DateTime.now(),
      Peer(
        id: 'android',
        name: 'Android',
        host: '127.0.0.1',
        port: 1,
        sendToken: '',
        receiveToken: '',
      )..seen = DateTime.now(),
      Peer(
        id: 'garage',
        name: 'PC Garage',
        host: '127.0.0.1',
        port: 1,
        sendToken: '',
        receiveToken: '',
      ),
    ]);
    return service;
  }

  testWidgets('Tutti seleziona solo i dispositivi disponibili', (tester) async {
    await tester.pumpWidget(TunnelApp(service: fixture()));
    expect(find.text('0 destinatari selezionati'), findsOneWidget);
    await tester.tap(find.text('Tutti i disponibili'));
    await tester.pump();
    expect(find.text('2 destinatari selezionati'), findsOneWidget);
    final offline = tester.widget<OutlinedButton>(
      find.ancestor(
        of: find.text('PC Garage'),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(offline.onPressed, isNull);
  });

  testWidgets('Vaschetta vuota non può essere pulita', (tester) async {
    await tester.pumpWidget(TunnelApp(service: fixture()));
    await tester.tap(find.text('Vaschetta'));
    await tester.pump();
    expect(find.text('Tutto pulito. Nessun file ricevuto.'), findsOneWidget);
    final clean = tester.widget<OutlinedButton>(
      find.ancestor(
        of: find.text('Pulisci'),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(clean.onPressed, isNull);
  });

  testWidgets('Firma discreta sopra la navigazione in tutte le sezioni', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(TunnelApp(service: fixture()));

    for (final section in [
      'Corridoio',
      'Vaschetta',
      'Attività',
      'Impostazioni',
    ]) {
      await tester.tap(find.text(section));
      await tester.pump();
      final signature = find.text('RS ecosystem');
      expect(signature, findsOneWidget);
      final signatureBounds = tester.getRect(signature);
      final navigationBounds = tester.getRect(find.byType(NavigationBar));
      expect(signatureBounds.bottom, lessThan(navigationBounds.top));
      expect(signatureBounds.center.dx, closeTo(195, 1));
      final text = tester.widget<Text>(signature);
      expect(text.style!.fontSize, 11);
      expect(tester.takeException(), isNull);
    }
  });
}
