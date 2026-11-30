import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/app.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/models.dart';
import 'package:tunnel/core/tunnel_service.dart';
import 'package:tunnel/core/knock_pairing.dart';
import 'package:tunnel/ui/bathroom_door.dart';
import 'package:tunnel/ui/knock_panel.dart';
import 'package:tunnel/platform/app_metadata.dart';
import 'package:tunnel/platform/mix_audio.dart';

class ReceiverUi extends NativeMixAudio {
  @override
  bool get canReceive => true;
  @override
  bool get canSend => false;
}

void main() {
  testWidgets('La porta del ricevitore in ascolto è statica e accessibile', (
    tester,
  ) async {
    final peer = Peer(
      id: 'a' * 64,
      name: 'PC mix',
      host: '127.0.0.1',
      port: 1,
      sendToken: '',
      receiveToken: '',
    )..seen = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BathroomDoor(
            peer: peer,
            selected: false,
            receivingMix: true,
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.text('In ascolto · check mix'), findsOneWidget);
    expect(
      tester.binding.transientCallbackCount,
      0,
      reason: 'La scena con il giornale non deve avere un ticker',
    );
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Una porta da associare offre Bussa, non seleziona destinatari', (
    tester,
  ) async {
    var knocks = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BathroomDoor.unpaired(
            deviceName: 'Bagno nuovo',
            available: true,
            onTap: () => knocks++,
          ),
        ),
      ),
    );
    expect(find.text('Da associare · Bussa'), findsOneWidget);
    await tester.tap(find.text('Bagno nuovo'));
    expect(knocks, 1);
  });

  testWidgets('Il destinatario mostra il PIN dopo aver accettato', (
    tester,
  ) async {
    final peers = <Peer>[];
    final pairing = KnockPairing(
      localId: () => 'b' * 64,
      localName: () => 'Bagno B',
      localPort: () => 45872,
      enabled: () => true,
      trust: (peer) async {
        peers.add(peer);
      },
      transport: ({
        required host,
        required atPort,
        required fingerprint,
        required path,
        body,
        token,
      }) async => {},
    );
    addTearDown(pairing.dispose);
    await pairing.handle('$knockPath/request', {
      'request': randomToken(),
      'id': 'a' * 64,
      'name': 'Bagno A',
      'port': 45872,
    }, '127.0.0.1');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<void>? actionResult;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: pairing,
            builder: (context, child) => SingleChildScrollView(
              child: KnockPanel(
                pairing: pairing,
                run: (action) => actionResult = action(),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Bagno A bussa al tuo Bagno'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.text('Accetta'));
      await actionResult;
    });
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(find.text(pairing.incoming!.code!), findsOneWidget);
    expect(peers, isEmpty);
    await tester.tap(find.text('Annulla'));
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(peers, isEmpty);
    expect(tester.takeException(), isNull);
  });

  TunnelService fixture({MixAudioPlatform? audioPlatform}) {
    final service = TunnelService(
      root: Directory.systemTemp,
      secrets: MemorySecretStore(),
      discovery: false,
      audioPlatform: audioPlatform,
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

  testWidgets('Ascolta mix appare solo per un VST3 rilevato e online', (
    tester,
  ) async {
    final service = fixture(audioPlatform: ReceiverUi());
    final source = service.peers.first..canSendMix = true;
    await tester.pumpWidget(TunnelApp(service: service));
    expect(find.text('Ascolta mix'), findsNothing);
    source.mixSourcePresent = true;
    service.audio.clearDiagnostic();
    await tester.pump();
    expect(find.text('Ascolta mix'), findsOneWidget);
    source.seen = DateTime.now().subtract(const Duration(minutes: 1));
    service.audio.clearDiagnostic();
    await tester.pump();
    expect(find.text('Ascolta mix'), findsNothing);
  });

  testWidgets(
    'Errore visibile, contatori nascosti fino al tap su Dettagli tecnici',
    (tester) async {
      final service = fixture(audioPlatform: ReceiverUi());
      service.audio
        ..diagnosticPeer = 'PC Studio'
        ..diagnosticError = 'Flusso interrotto'
        ..phase = 'Check audio interrotto'
        ..diagnosticStatus = const MixEngineStatus(
          active: false,
          playing: false,
          packets: 12,
        );
      await tester.pumpWidget(TunnelApp(service: service));
      expect(find.text('Ultimo errore: Flusso interrotto'), findsOneWidget);
      expect(find.textContaining('Pacchetti ricevuti: 12'), findsNothing);
      await tester.tap(find.text('Dettagli tecnici'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pacchetti ricevuti: 12'), findsOneWidget);
    },
  );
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
      final version = find.descendant(
        of: find.byType(AppBar),
        matching: find.text(AppMetadata.label),
      );
      expect(version, findsOneWidget);
      expect(tester.widget<Text>(version).style!.fontSize, 11);
      expect(tester.takeException(), isNull);
    }
  });
}
