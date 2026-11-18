import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/tunnel_service.dart';

void main() {
  test(
    'Coda persistente, file vuoti e sorgente rimossa dopo accodamento',
    () async {
      final root = await Directory.systemTemp.createTemp('tunnel-queue-');
      final secret = MemorySecretStore();
      var a = TunnelService(
        root: Directory('${root.path}/a'),
        secrets: secret,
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
      await a.pair(b.createInvitation('127.0.0.1').link);
      final source = File('${root.path}/vuoto.txt');
      await source.writeAsBytes([]);
      await a.enqueue(source, 'vuoto.txt', [b.id]);
      await source.delete();
      final identity = a.id;
      await a.shutdown();
      a = TunnelService(
        root: Directory('${root.path}/a'),
        secrets: secret,
        preferredPort: 0,
        discovery: false,
      );
      await a.initialize();
      expect(a.id, identity);
      expect(a.jobs, hasLength(1));
      expect(a.jobs.single.complete, isFalse);
      expect(
        b.inbox,
        isEmpty,
        reason: 'Al riavvio non si reinvia automaticamente',
      );
      await a.retryPending();
      expect(a.jobs.single.complete, isTrue, reason: a.jobs.single.error);
      expect(b.inbox.single.size, 0);
      expect(await b.inboxFile(b.inbox.single).length(), 0);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
