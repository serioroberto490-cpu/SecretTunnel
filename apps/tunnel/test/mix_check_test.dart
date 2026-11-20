import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/mix_check_guard.dart';
import 'package:tunnel/core/tunnel_service.dart';

void main() {
  test('Una lease protegge solo la coppia; serve conferma del player', () {
    final guard = MixCheckGuard(hasActiveTransfer: (_) => false);
    addTearDown(guard.dispose);
    final peer = 'a' * 64;
    final lease = guard.begin(peer, role: MixCheckRole.receiver);
    expect(guard.blocksFiles(peer), isTrue);
    expect(guard.blocksFiles('b' * 64), isFalse);
    expect(guard.isListening(peer), isFalse);
    expect(() => guard.renewFromPlayback(lease.id), throwsStateError);
    guard.confirmPlayback(lease.id);
    expect(guard.isListening(peer), isTrue);
    guard.finish('una-sessione-diversa');
    expect(guard.blocksFiles(peer), isTrue);
    guard.finish(lease.id);
    expect(guard.blocksFiles(peer), isFalse);
  });

  test('Trasferimenti in corso, sessioni concorrenti e lease scadute', () {
    var activeTransfer = true;
    var now = DateTime(2026, 11, 19);
    final guard = MixCheckGuard(
      hasActiveTransfer: (_) => activeTransfer,
      now: () => now,
    );
    addTearDown(guard.dispose);
    final peer = 'a' * 64;
    expect(
      () => guard.begin(peer, role: MixCheckRole.sender),
      throwsStateError,
    );
    activeTransfer = false;
    final lease = guard.begin(peer, role: MixCheckRole.sender);
    expect(
      () => guard.begin('b' * 64, role: MixCheckRole.sender),
      throwsStateError,
    );
    guard.confirmPlayback(lease.id);
    now = now.add(const Duration(seconds: 16));
    expect(guard.blocksFiles(peer), isFalse);
    expect(() => guard.renewFromPlayback(lease.id), throwsStateError);
    final next = guard.begin(peer, role: MixCheckRole.sender);
    guard.finish(lease.id);
    expect(guard.lease!.id, next.id);
    guard.revoke(peer);
    expect(guard.lease, isNull);
  });

  test('La lettura dello stato non notifica durante un build UI', () {
    var now = DateTime(2026, 11, 19);
    final guard = MixCheckGuard(
      hasActiveTransfer: (_) => false,
      now: () => now,
    );
    addTearDown(guard.dispose);
    guard.begin('a' * 64, role: MixCheckRole.receiver);
    var notifications = 0;
    guard.addListener(() => notifications++);
    now = now.add(const Duration(seconds: 16));
    expect(guard.lease, isNull);
    expect(notifications, 0);
    guard.expire();
    expect(notifications, 1);
  });

  test(
    'Il check rinvia file solo sul peer interessato e richiede Riprova',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'tunnel-mix-priority-',
      );
      final devices = [
        for (final name in ['a', 'b', 'c'])
          TunnelService(
            root: Directory('${root.path}/$name'),
            secrets: MemorySecretStore(),
            preferredPort: 0,
            discovery: false,
          ),
      ];
      final a = devices[0], b = devices[1], c = devices[2];
      addTearDown(() async {
        for (final service in devices) {
          await service.shutdown();
        }
        await root.delete(recursive: true);
      });
      for (final service in devices) {
        await service.initialize();
      }
      await a.pair(b.createInvitation('127.0.0.1').link);
      await a.pair(c.createInvitation('127.0.0.1').link);
      final source = File('${root.path}/originale.txt');
      await source.writeAsString('Il mix ha priorità sulla coppia A-B');
      final lease = a.mixCheck.begin(b.id, role: MixCheckRole.sender);
      a.mixCheck.confirmPlayback(lease.id);
      final job = await a.enqueue(source, 'prova.txt', [b.id, c.id]);
      await a.sendPending();
      expect(b.inbox, isEmpty);
      expect(c.inbox, hasLength(1));
      expect(job.targets[b.id], isFalse);
      expect(job.targets[c.id], isTrue);
      expect(await a.outboxFile(job).exists(), isTrue);
      a.mixCheck.finish(lease.id);
      expect(b.inbox, isEmpty, reason: 'La fine del check non avvia retry');
      await a.retryPending();
      expect(job.complete, isTrue);
      expect(b.inbox, hasLength(1));

      // The sender might not yet know about a receiver-side listening session:
      // the authenticated receipt response defers it before transmitting data.
      final receiveLease = b.mixCheck.begin(a.id, role: MixCheckRole.receiver);
      final direct =
          HttpClient(context: SecurityContext(withTrustedRoots: false))
            ..badCertificateCallback = (certificate, host, port) =>
                sha256.convert(certificate.der).toString() == b.id;
      try {
        final request = await direct.postUrl(
          Uri.parse('https://127.0.0.1:${b.port}/v1/file/direct-test'),
        );
        request
          ..contentLength = 0
          ..headers.set('x-tunnel-device', a.id)
          ..headers.set(
            'authorization',
            'Bearer ${a.peers.firstWhere((p) => p.id == b.id).sendToken}',
          );
        final response = await request.close();
        expect(response.statusCode, 423);
        await response.drain<void>();
      } finally {
        direct.close(force: true);
      }
      final deferred = await a.enqueue(source, 'secondo.txt', [b.id]);
      await a.sendPending();
      expect(deferred.complete, isFalse);
      expect(b.inbox, hasLength(1));
      expect(a.peers.firstWhere((p) => p.id == b.id).online, isTrue);
      b.mixCheck.finish(receiveLease.id);
      await a.retryPending();
      expect(deferred.complete, isTrue);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
