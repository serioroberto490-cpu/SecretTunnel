import 'dart:async';
import 'dart:convert';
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
  test('Dopo il riavvio un annuncio legacy supera il probe bloccato e conserva i trasferimenti', () async {
    final root = await Directory.systemTemp.createTemp('tunnel-reconnect-');
    final secrets = MemorySecretStore();
    final pcRoot = Directory('${root.path}/pc');
    final old = TunnelService(
      root: pcRoot,
      secrets: secrets,
      preferredPort: 0,
      discovery: false,
    );
    final remote = TunnelService(
      root: Directory('${root.path}/remote'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
    );
    TunnelService? restarted;
    final stalled = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final connected = Completer<Socket>();
    final held = <Socket>[];
    stalled.listen((socket) {
      held.add(socket);
      socket.listen((_) {}, onError: (Object _) {});
      if (!connected.isCompleted) connected.complete(socket);
    });
    final udp = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    final reservation = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
    );
    final testDiscoveryPort = reservation.port;
    reservation.close();
    addTearDown(() async {
      udp.close();
      for (final socket in held) {
        socket.destroy();
      }
      await stalled.close();
      await restarted?.shutdown();
      await old.shutdown();
      await remote.shutdown();
      await root.delete(recursive: true);
    });
    await remote.initialize();
    await old.initialize();
    await old.pair(remote.createInvitation('127.0.0.1').link);
    final oldPort = old.port;
    final oldId = old.id;
    final token = old.peers.single.sendToken;
    await old.shutdown();

    final saved = jsonDecode((await secrets.read())!) as Map<String, dynamic>;
    final savedPeer = (saved['peers'] as List).single as Map;
    savedPeer['port'] = stalled.port;
    await secrets.write(jsonEncode(saved));
    final pc = restarted = TunnelService(
      root: pcRoot,
      secrets: secrets,
      preferredPort: oldPort,
      lanDiscoveryPort: testDiscoveryPort,
    );
    await pc.initialize();
    final staleSocket = await connected.future.timeout(
      const Duration(seconds: 4),
    );
    final peer = pc.peers.single;
    expect(pc.id, oldId);
    expect(peer.online, isFalse);

    udp.send(
      utf8.encode(
        jsonEncode({
          'app': 'tunnel-lan-v1',
          'id': remote.id,
          'port': remote.port,
          'name': remote.name,
          'knock': 1,
        }),
      ),
      InternetAddress.loopbackIPv4,
      testDiscoveryPort,
    );
    await waitFor(() => peer.port == remote.port && peer.online)
        .timeout(const Duration(seconds: 3));
    staleSocket.destroy();
    expect(peer.sendToken, token);
    expect(pc.peers, hasLength(1));
    expect(remote.peers, hasLength(1));
    final file = File('${root.path}/prova.txt');
    await file.writeAsString('Associazione conservata');
    final forward = await pc.enqueue(file, 'andata.txt', [remote.id]);
    await pc.sendPending();
    expect(forward.complete, isTrue, reason: forward.error);
    final reverse = await remote.enqueue(file, 'ritorno.txt', [pc.id]);
    await remote.sendPending();
    expect(reverse.complete, isTrue, reason: reverse.error);
    expect(
      (jsonDecode((await secrets.read())!)['peers'] as List).single['port'],
      remote.port,
    );

    // A genuine 401 is reported separately, without discarding the saved peer.
    await remote.revoke(remote.peers.single);
    await pc.probe(peer);
    expect(peer.online, isFalse);
    expect(peer.associationRejected, isTrue);
    expect(pc.peers.single, same(peer));
  });

  test('Un nome uguale non sostituisce il peer; un indirizzo verificato viene salvato', () async {
    final root = await Directory.systemTemp.createTemp('tunnel-probe-move-');
    final secrets = MemorySecretStore();
    TunnelService node(String name, {MemorySecretStore? store}) =>
        TunnelService(
          root: Directory('${root.path}/$name'),
          secrets: store ?? MemorySecretStore(),
          preferredPort: 0,
          discovery: false,
        );
    final a = node('a', store: secrets);
    final b = node('b');
    final other = node('other');
    addTearDown(() async {
      await a.shutdown();
      await b.shutdown();
      await other.shutdown();
      await root.delete(recursive: true);
    });
    await a.initialize();
    await b.initialize();
    await other.initialize();
    await other.rename(b.name);
    await a.pair(b.createInvitation('127.0.0.1').link);
    final peer = a.peers.single;
    final token = peer.sendToken;
    await a.probe(peer, host: '127.0.0.1', atPort: other.port);
    expect(peer.port, b.port);
    expect(a.peers.single.id, b.id);

    peer.host =
        '127.0.0.2'; // Simula un indirizzo salvato prima del cambio LAN.
    await a.probe(peer, host: '127.0.0.1', atPort: b.port);
    expect(peer.host, '127.0.0.1');
    expect(peer.sendToken, token);
    final saved = jsonDecode((await secrets.read())!) as Map<String, dynamic>;
    final savedPeer = (saved['peers'] as List).single as Map;
    expect(savedPeer['host'], '127.0.0.1');
    expect(savedPeer['id'], b.id);
  });

  test(
    'Bussata TLS: PIN sul destinatario e trasferimenti bidirezionali',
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
      expect(b.knocks.incoming!.code, isNull);
      expect(a.peers, isEmpty);
      expect(b.peers, isEmpty);
      await expectLater(
        a.knocks.completeOutgoing('0000'),
        throwsA(isA<KnockFault>()),
      );
      await b.knocks.acceptIncoming();
      await waitFor(() => a.knocks.outgoing!.state == KnockState.accepted);
      final code = b.knocks.incoming!.code!;
      expect(code, matches(r'^[0-9]{4}$'));
      final wrong = code == '0000' ? '0001' : '0000';
      await expectLater(
        a.knocks.completeOutgoing(wrong),
        throwsA(isA<HttpException>()),
      );
      expect(a.peers, isEmpty);
      expect(b.peers, isEmpty);
      await a.knocks.completeOutgoing(code);
      expect(a.peers.single.sendToken, b.peers.single.receiveToken);
      expect(b.peers.single.sendToken, a.peers.single.receiveToken);
      expect(b.knocks.latestIncoming!.code, isNull);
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
    await b.knocks.acceptIncoming();
    await waitFor(() => a.knocks.outgoing!.state == KnockState.accepted);
    final code = b.knocks.incoming!.code!;
    final wrong = code == '0000' ? '0001' : '0000';
    for (var i = 0; i < 3; i++) {
      await expectLater(
        a.knocks.completeOutgoing(wrong),
        throwsA(isA<HttpException>()),
      );
    }
    expect(a.knocks.outgoing!.state, KnockState.failed);
    expect(b.knocks.latestIncoming!.state, KnockState.failed);
    expect(b.knocks.latestIncoming!.code, isNull);
    expect(a.peers, isEmpty);
    expect(b.peers, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
