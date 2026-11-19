import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/knock_pairing.dart';
import 'package:tunnel/core/tunnel_service.dart';

Future<void> waitFor(bool Function() condition) async {
  final end = DateTime.now().add(const Duration(seconds: 15));
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('Attesa associazione scaduta');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  test(
    'Bussata TLS: consenso, PIN sul mittente e trasferimenti bidirezionali',
    () async {
      final root = await Directory.systemTemp.createTemp('tunnel-knock-');
      final a = TunnelService(
        root: Directory('${root.path}/a'),
        secrets: MemorySecretStore(),
        preferredPort: 0,
        discovery: false,
      );
      final b = TunnelService(
        root: Directory('${root.path}/b'),
        secrets: MemorySecretStore(),
        preferredPort: 0,
        discovery: false,
      );
      addTearDown(() async {
        await a.shutdown();
        await b.shutdown();
        await root.delete(recursive: true);
      });
      await a.initialize();
      await b.initialize();
      await a.knocks.start(
        NearbyDevice(id: b.id, name: b.name, host: '127.0.0.1', port: b.port),
      );
      expect(a.knocks.outgoing!.code, isNull);
      expect(a.peers, isEmpty);
      expect(b.peers, isEmpty);
      await expectLater(
        b.knocks.completeIncoming('000000'),
        throwsA(isA<KnockFault>()),
      );
      b.knocks.acceptIncoming();
      await waitFor(() => a.knocks.outgoing!.code != null);
      final code = a.knocks.outgoing!.code!;
      final wrong = code == '000000' ? '000001' : '000000';
      await expectLater(
        b.knocks.completeIncoming(wrong),
        throwsA(isA<HttpException>()),
      );
      expect(a.peers, isEmpty);
      expect(b.peers, isEmpty);
      await b.knocks.completeIncoming(code);
      expect(a.peers.single.sendToken, b.peers.single.receiveToken);
      expect(b.peers.single.sendToken, a.peers.single.receiveToken);
      expect(a.knocks.outgoing!.code, isNull);
      final file = File('${root.path}/originale.txt');
      await file.writeAsString('Prova bussata');
      final forward = await a.enqueue(file, 'andata.txt', [b.id]);
      await a.sendPending();
      expect(forward.complete, isTrue, reason: forward.error);
      final reverse = await b.enqueue(file, 'ritorno.txt', [a.id]);
      await b.sendPending();
      expect(reverse.complete, isTrue, reason: reverse.error);
      expect(a.inbox.single.name, 'ritorno.txt');
      expect(b.inbox.single.name, 'andata.txt');
      await a.setVisibleToNewDevices(false);
      await a.probe(a.peers.single);
      expect(a.peers.single.online, isTrue);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('Tre PIN errati non autorizzano alcun dispositivo', () async {
    final root = await Directory.systemTemp.createTemp('tunnel-knock-deny-');
    final a = TunnelService(
      root: Directory('${root.path}/a'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
    );
    final b = TunnelService(
      root: Directory('${root.path}/b'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
    );
    addTearDown(() async {
      await a.shutdown();
      await b.shutdown();
      await root.delete(recursive: true);
    });
    await a.initialize();
    await b.initialize();
    await a.knocks.start(
      NearbyDevice(id: b.id, name: b.name, host: '127.0.0.1', port: b.port),
    );
    b.knocks.acceptIncoming();
    await waitFor(() => a.knocks.outgoing!.code != null);
    final code = a.knocks.outgoing!.code!;
    final wrong = code == '000000' ? '000001' : '000000';
    for (var i = 0; i < 3; i++) {
      await expectLater(
        b.knocks.completeIncoming(wrong),
        throwsA(isA<HttpException>()),
      );
    }
    expect(a.knocks.outgoing!.state, KnockState.failed);
    expect(b.knocks.latestIncoming!.state, KnockState.failed);
    expect(a.knocks.outgoing!.code, isNull);
    expect(a.peers, isEmpty);
    expect(b.peers, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
