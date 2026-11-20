import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/identity.dart';
import 'package:tunnel/core/mix_check_guard.dart';
import 'package:tunnel/core/tunnel_service.dart';
import 'package:tunnel/platform/mix_audio.dart';

class TestAudio extends MixAudioPlatform {
  TestAudio({this.canSend = false, this.canReceive = false});
  @override
  final bool canSend;
  @override
  final bool canReceive;
  bool sender = false, receiver = false, playing = false;
  int starts = 0;
  bool failConfigure = false;
  String? host;
  Uint8List? key, session;
  @override
  Future<int> startSender(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  ) async {
    this.host = host;
    this.key = Uint8List.fromList(key);
    this.session = Uint8List.fromList(session);
    sender = true;
    starts++;
    return 49152;
  }

  @override
  Future<MixEngineStatus> senderStatus() async =>
      MixEngineStatus(active: sender, playing: playing);
  @override
  Future<void> stopSender() async {
    sender = false;
  }

  @override
  Future<int> prepareReceiver() async {
    receiver = true;
    return 49153;
  }

  @override
  Future<void> configureReceiver(
    String host,
    int port,
    Uint8List session,
    Uint8List key,
  ) async {
    if (failConfigure) throw StateError('Player non disponibile');
    this.host = host;
    this.key = Uint8List.fromList(key);
    this.session = Uint8List.fromList(session);
  }

  @override
  Future<MixEngineStatus> receiverStatus() async =>
      MixEngineStatus(active: receiver, playing: playing, bufferMs: 152);
  @override
  Future<void> stopReceiver() async {
    receiver = false;
  }
}

Future<void> until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('Sessione non terminata');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  test('Controllo TLS: consenso locale, chiavi effimere, player reale e file in attesa', () async {
    final directory = await Directory.systemTemp.createTemp(
      'tunnel-mix-session-',
    );
    final senderNative = TestAudio(canSend: true);
    final receiverNative = TestAudio(canReceive: true);
    final pc = TunnelService(
      root: Directory('${directory.path}/pc'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
      audioPlatform: senderNative,
    );
    final phone = TunnelService(
      root: Directory('${directory.path}/phone'),
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
      audioPlatform: receiverNative,
    );
    addTearDown(() async {
      await phone.shutdown();
      await pc.shutdown();
      await directory.delete(recursive: true);
    });
    await pc.initialize();
    await phone.initialize();
    await phone.pair(pc.createInvitation('127.0.0.1').link);
    final sourcePeer = phone.peers.single;
    await phone.probe(sourcePeer);
    expect(sourcePeer.canSendMix, isTrue);
    expect(senderNative.starts, 0, reason: 'La scoperta non avvia audio');
    await phone.audio.listen(sourcePeer);
    expect(senderNative.key, receiverNative.key);
    expect(senderNative.session, receiverNative.session);
    expect(senderNative.host, '127.0.0.1');
    expect(pc.mixCheck.lease!.phase, MixCheckPhase.preparing);
    expect(phone.mixCheck.isListening(pc.id), isFalse);
    final firstKey = Uint8List.fromList(senderNative.key!);
    senderNative.playing = true;
    receiverNative.playing = true;
    await pc.audio.refresh();
    await phone.audio.refresh();
    expect(phone.mixCheck.isListening(pc.id), isTrue);
    expect(pc.mixCheck.isListening(phone.id), isTrue);
    final file = File('${directory.path}/prova.txt');
    await file.writeAsString('Il file non deve competere con il mix');
    final job = await pc.enqueue(file, 'prova.txt', [phone.id]);
    await pc.sendPending();
    expect(job.complete, isFalse);
    expect(phone.inbox, isEmpty);
    // Native playback continues with the Flutter file server suspended.
    await phone.stopNetwork(preserveMix: true);
    phone.audio.suspendUiPolling();
    expect(phone.listening, isFalse);
    expect(receiverNative.receiver, isTrue);
    expect(phone.audio.receiving, isTrue);
    phone.mixCheck.stop(); // Simulate a UI-local lease deadline in background.
    await phone.audio.resumeUiPolling();
    expect(phone.mixCheck.isListening(pc.id), isTrue);
    await phone.startNetwork();
    pc.peers.single.port = phone.port;
    await phone.audio.stop();
    await until(() => !pc.audio.active);
    expect(pc.mixCheck.lease, isNull);
    expect(phone.mixCheck.lease, isNull);
    expect(phone.inbox, isEmpty, reason: 'Nessun retry automatico dopo Stop');
    await pc.retryPending();
    expect(job.complete, isTrue);
    await phone.audio.listen(sourcePeer);
    expect(senderNative.key, isNot(firstKey));
    receiverNative.receiver = false;
    await phone.audio.refresh();
    await until(() => !pc.audio.active);
    expect(phone.audio.active, isFalse);
    receiverNative.failConfigure = true;
    await expectLater(phone.audio.listen(sourcePeer), throwsStateError);
    await until(() => !pc.audio.active);
    expect(phone.mixCheck.lease, isNull);
    expect(receiverNative.receiver, isFalse);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('Un chiamante non autorizzato non apre il sender nativo', () async {
    final directory = await Directory.systemTemp.createTemp('tunnel-mix-auth-');
    final native = TestAudio(canSend: true);
    final pc = TunnelService(
      root: directory,
      secrets: MemorySecretStore(),
      preferredPort: 0,
      discovery: false,
      audioPlatform: native,
    );
    addTearDown(() async {
      await pc.shutdown();
      await directory.delete(recursive: true);
    });
    await pc.initialize();
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..badCertificateCallback = (certificate, host, port) =>
          sha256.convert(certificate.der).toString() == pc.id;
    try {
      final request = await client.postUrl(
        Uri.parse('https://127.0.0.1:${pc.port}/v1/mix/start'),
      );
      request.headers.set('authorization', 'Bearer wrong');
      request.contentLength = 0;
      final response = await request.close();
      expect(response.statusCode, 401);
      await response.drain<void>();
      expect(native.starts, 0);
      expect(pc.audio.active, isFalse);
    } finally {
      client.close(force: true);
    }
  });
}
