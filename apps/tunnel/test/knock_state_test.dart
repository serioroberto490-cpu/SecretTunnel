import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/knock_pairing.dart';
import 'package:tunnel/core/models.dart';

import 'knock_pairing_test.dart' show waitFor;

class PairFixture {
  PairFixture({Duration lifetime = const Duration(minutes: 2)}) {
    a = node(aId, 'a', aPeers, () => b, 'a', () => aEnabled, lifetime);
    b = node(bId, 'b', bPeers, () => a, 'b', () => bEnabled, lifetime);
  }
  final aId = 'a' * 64;
  final bId = 'b' * 64;
  late final KnockPairing a;
  late final KnockPairing b;
  bool aEnabled = true;
  bool bEnabled = true;
  bool dropProofResponse = false;
  final aPeers = <Peer>[];
  final bPeers = <Peer>[];

  KnockPairing node(
    String id,
    String name,
    List<Peer> peers,
    KnockPairing Function() other,
    String host,
    bool Function() enabled,
    Duration lifetime,
  ) => KnockPairing(
    localId: () => id,
    localName: () => name,
    localPort: () => 45872,
    enabled: enabled,
    lifetime: lifetime,
    trust: (peer) async {
      peers.add(peer);
    },
    transport:
        ({
          required host,
          required atPort,
          required fingerprint,
          required path,
          body,
          token,
        }) async {
          expect(fingerprint, id == aId ? bId : aId);
          Map<String, dynamic> response;
          try {
            response = await other().handle(path, body!, name);
          } on KnockFault catch (error) {
            throw HttpException(error.message);
          }
          if (path.endsWith('/proof') && dropProofResponse) {
            dropProofResponse = false;
            throw const SocketException('Risposta persa');
          }
          return response;
        },
  );

  Future<void> start() =>
      a.start(NearbyDevice(id: bId, name: 'b', host: 'b', port: 45872));

  void dispose() {
    a.dispose();
    b.dispose();
  }
}

void main() {
  test('Rifiuto, richieste ravvicinate e visibilità disattivata', () async {
    final fixture = PairFixture();
    addTearDown(fixture.dispose);
    await fixture.start();
    fixture.b.rejectIncoming();
    await waitFor(() => fixture.a.outgoing!.state == KnockState.rejected);
    expect(fixture.b.latestIncoming!.code, isNull);
    await expectLater(fixture.start(), throwsA(isA<HttpException>()));
    fixture.bEnabled = false;
    await expectLater(
      fixture.b.handle('$knockPath/request', {
        'request': randomToken(),
        'id': fixture.aId,
        'name': 'a',
        'port': 45872,
      }, 'a'),
      throwsA(isA<KnockFault>()),
    );
    expect(fixture.aPeers, isEmpty);
    expect(fixture.bPeers, isEmpty);
  });

  test('Annullamento e scadenza non creano associazioni', () async {
    final fixture = PairFixture();
    addTearDown(fixture.dispose);
    await fixture.start();
    await fixture.a.cancelOutgoing();
    expect(fixture.b.incoming, isNull);
    expect(fixture.b.latestIncoming!.state, KnockState.cancelled);
    final expired = PairFixture(lifetime: const Duration(milliseconds: 1));
    addTearDown(expired.dispose);
    await expired.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expired.a.expire();
    expired.b.expire();
    expect(expired.a.outgoing!.state, KnockState.expired);
    expect(expired.b.incoming, isNull);
    expect(expired.b.latestIncoming!.code, isNull);
    expect(expired.aPeers, isEmpty);
    expect(expired.bPeers, isEmpty);
  });

  test(
    'Risposta persa: retry esplicito recupera la stessa prova senza duplicati',
    () async {
      final fixture = PairFixture();
      addTearDown(fixture.dispose);
      await fixture.start();
      await fixture.b.acceptIncoming();
      await waitFor(() => fixture.a.outgoing!.state == KnockState.accepted);
      final code = fixture.b.incoming!.code!;
      fixture.dropProofResponse = true;
      await expectLater(
        fixture.a.completeOutgoing(code),
        throwsA(isA<SocketException>()),
      );
      expect(fixture.aPeers, isEmpty);
      expect(fixture.bPeers, hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 2100));
      await fixture.a.completeOutgoing(code);
      expect(fixture.aPeers, hasLength(1));
      expect(fixture.bPeers, hasLength(1));
      expect(
        fixture.aPeers.single.sendToken,
        fixture.bPeers.single.receiveToken,
      );
    },
  );
}
