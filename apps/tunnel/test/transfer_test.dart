import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/models.dart';
import 'package:tunnel/core/tunnel_service.dart';

void main() {
  test(
    'Nomi non attendibili e inviti malformati vengono normalizzati/rifiutati',
    () {
      expect(displayName('../../foto.pdf'), '.._.._foto.pdf');
      expect(displayName('CON.pdf'), '_CON.pdf');
      expect(
        () => Invitation.parse('https://example.com'),
        throwsFormatException,
      );
      expect(validToken(randomToken()), isTrue);
    },
  );

  test(
    'Associazione TLS, trasferimento, deduplica, riavvio, pulizia e revoca',
    () async {
      final root = await Directory.systemTemp.createTemp('tunnel-test-');
      final firstSecrets = MemorySecretStore();
      final secondSecrets = MemorySecretStore();
      final a = TunnelService(
        root: Directory('${root.path}/a'),
        secrets: firstSecrets,
        preferredPort: 0,
        discovery: false,
      );
      var b = TunnelService(
        root: Directory('${root.path}/b'),
        secrets: secondSecrets,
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
      await b.rename('Bagno ricevente');
      final invitation = b.createInvitation('127.0.0.1');
      await a.pair(invitation.link);
      expect(a.peers.single.name, 'Bagno ricevente');
      await expectLater(a.pair(invitation.link), throwsA(isA<HttpException>()));

      final source = File('${root.path}/originale.txt');
      await source.writeAsString(
        'Una foto e un PDF nelle tubature — prova UTF-8',
      );
      final job = await a.enqueue(source, 'prova.txt', [b.id]);
      await a.sendPending();
      expect(job.complete, isTrue, reason: job.error);
      expect(b.inbox, hasLength(1));
      expect(
        await b.inboxFile(b.inbox.single).readAsBytes(),
        await source.readAsBytes(),
      );

      // Simulate a lost acknowledgement: resend identical transfer id/data.
      // Recreate the private sender snapshot, as a failed send would retain it.
      await source.copy(a.outboxFile(job).path);
      job.targets[b.id] = false;
      await a.retryPending();
      expect(job.complete, isTrue, reason: job.error);
      expect(b.inbox, hasLength(1));

      final receiverId = b.id;
      await b.shutdown();
      b = TunnelService(
        root: Directory('${root.path}/b'),
        secrets: secondSecrets,
        preferredPort: 0,
        discovery: false,
      );
      await b.initialize();
      expect(b.id, receiverId);
      expect(b.name, 'Bagno ricevente');
      expect(b.inbox, hasLength(1));
      a.peers.single.port = b.port;

      final exported = File('${root.path}/salvata.txt');
      await b.inboxFile(b.inbox.single).copy(exported.path);
      await b.clearInbox();
      expect(b.inbox, isEmpty);
      expect(await source.exists(), isTrue);
      expect(await exported.exists(), isTrue);

      await source.copy(a.outboxFile(job).path);
      job.targets[b.id] = false;
      await a.retryPending();
      expect(job.complete, isTrue, reason: job.error);
      expect(
        b.inbox,
        isEmpty,
        reason: 'Un retry non deve ripristinare file puliti',
      );

      // Reverse direction uses the independently issued authorization token.
      final reverse = await b.enqueue(exported, 'ritorno.txt', [a.id]);
      await b.sendPending();
      expect(reverse.complete, isTrue, reason: reverse.error);
      expect(a.inbox.single.name, 'ritorno.txt');

      await b.revoke(b.peers.single);
      final denied = await a.enqueue(source, 'vietato.txt', [b.id]);
      await a.sendPending();
      expect(denied.complete, isFalse);
      expect(denied.error, isNotNull);
      expect(b.inbox, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'Un certificato diverso da quello dell’invito non viene accettato',
    () async {
      final root = await Directory.systemTemp.createTemp('tunnel-pin-');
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
      final correct = b.createInvitation('127.0.0.1');
      final tampered = Invitation(
        host: correct.host,
        port: correct.port,
        fingerprint: sha256
            .convert(utf8.encode('not the certificate'))
            .toString(),
        token: correct.token,
      );
      await expectLater(
        a.pair(tampered.link),
        throwsA(isA<HandshakeException>()),
      );
      expect(a.peers, isEmpty);
      expect(b.peers, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
