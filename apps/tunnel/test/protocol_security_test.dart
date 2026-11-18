import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/models.dart';
import 'package:tunnel/core/tunnel_service.dart';

void main() {
  test(
    'Token, integrità, quota e tentativo manuale proteggono la vaschetta',
    () async {
      final root = await Directory.systemTemp.createTemp('tunnel-security-');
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
      await a.pair(b.createInvitation('127.0.0.1').link);
      final peer = a.peers.single;

      Future<int> upload(
        List<int> bytes, {
        required String token,
        required String digest,
      }) async {
        final client =
            HttpClient(context: SecurityContext(withTrustedRoots: false))
              ..badCertificateCallback = (cert, host, port) =>
                  sha256.convert(cert.der).toString() == b.id;
        try {
          final request = await client.postUrl(
            Uri(
              scheme: 'https',
              host: '127.0.0.1',
              port: b.port,
              path: '/v1/file/${randomToken()}',
            ),
          );
          request
            ..contentLength = bytes.length
            ..headers.set('authorization', 'Bearer $token')
            ..headers.set('x-tunnel-device', a.id)
            ..headers.set('x-tunnel-sha256', digest)
            ..headers.set(
              'x-tunnel-name',
              base64Url.encode(utf8.encode('../prova.txt')),
            )
            ..add(bytes);
          final response = await request.close();
          await response.drain<void>();
          return response.statusCode;
        } finally {
          client.close(force: true);
        }
      }

      final bytes = utf8.encode('contenuto');
      final digest = sha256.convert(bytes).toString();
      expect(await upload(bytes, token: randomToken(), digest: digest), 401);
      expect(b.inbox, isEmpty);
      expect(
        await upload(
          bytes,
          token: peer.sendToken,
          digest: sha256.convert(utf8.encode('diverso')).toString(),
        ),
        400,
      );
      expect(b.inbox, isEmpty);
      expect(await Directory('${b.root.path}/inbox').list().toList(), isEmpty);

      await b.setQuota(1024 * 1024);
      final source = File('${root.path}/grande.bin');
      final handle = await source.open(mode: FileMode.write);
      await handle.truncate(2 * 1024 * 1024);
      await handle.close();
      final job = await a.enqueue(source, 'grande.bin', [b.id]);
      await a.sendPending();
      expect(job.complete, isFalse);
      expect(b.inbox, isEmpty);
      expect(await a.outboxFile(job).exists(), isTrue);
      // No transfer occurs just because the quota has been increased.
      await b.setQuota(3 * 1024 * 1024);
      expect(job.complete, isFalse);
      await a.retryPending();
      expect(job.complete, isTrue, reason: job.error);
      expect(b.inbox.single.size, 2 * 1024 * 1024);

      // Same filename is not a collision: every intentional send has a new id.
      await b.setQuota(5 * 1024 * 1024);
      final again = await a.enqueue(source, 'grande.bin', [b.id]);
      await a.sendPending(only: {again.id});
      expect(again.complete, isTrue, reason: again.error);
      expect(b.inbox, hasLength(2));
      expect(b.inbox.map((i) => i.id).toSet(), hasLength(2));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
