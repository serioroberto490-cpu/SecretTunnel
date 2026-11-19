import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' as pc;
import 'package:pointycastle/srp/srp6_client.dart';
import 'package:pointycastle/srp/srp6_server.dart';
import 'package:pointycastle/srp/srp6_standard_groups.dart';
import 'package:pointycastle/srp/srp6_verifier_generator.dart';

/// SRP-6a from PointyCastle, RFC 5054 3072-bit group, SHA-256.
/// The fixed identity binds the PAKE to the request and both TLS fingerprints.
class KnockPake {
  static final group = SRP6StandardGroups.rfc5054_3072;
  static final _hex = RegExp(r'^[0-9a-f]+$');

  static pc.SecureRandom random() {
    final system = Random.secure();
    return pc.FortunaRandom()..seed(
      pc.KeyParameter(
        Uint8List.fromList(List.generate(32, (_) => system.nextInt(256))),
      ),
    );
  }

  static String identity(String request, String initiator, String receiver) =>
      jsonEncode([
        'tunnel-knock-srp6a-3072-sha256-v1',
        request,
        initiator,
        receiver,
      ]);

  static BigInt publicValue(String value) {
    if (value.isEmpty || value.length > 768 || !_hex.hasMatch(value)) {
      throw const FormatException('Valore SRP non valido');
    }
    final result = BigInt.parse(value, radix: 16);
    if (result <= BigInt.zero || result >= group.N) {
      throw const FormatException('Valore SRP fuori dal gruppo');
    }
    return result;
  }

  static BigInt evidence(String value) {
    if (value.isEmpty || value.length > 64 || !_hex.hasMatch(value)) {
      throw const FormatException('Prova SRP non valida');
    }
    return BigInt.parse(value, radix: 16);
  }

  static ({String toInitiator, String toReceiver}) tokens(
    BigInt key,
    String identity,
  ) {
    final hex = key.toRadixString(16).padLeft(64, '0');
    final bytes = [
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ];
    String derive(String direction) => base64Url
        .encode(
          Hmac(
            sha256,
            bytes,
          ).convert(utf8.encode('$identity|$direction')).bytes,
        )
        .replaceAll('=', '');
    return (
      toInitiator: derive('receiver-to-initiator'),
      toReceiver: derive('initiator-to-receiver'),
    );
  }
}

class KnockPinHost {
  KnockPinHost._(this.code, this.identity, this.salt, this.verifier);
  final String code;
  final String identity;
  final Uint8List salt;
  final BigInt verifier;

  factory KnockPinHost.create(String identity) {
    final random = KnockPake.random();
    final code = Random.secure().nextInt(1000000).toString().padLeft(6, '0');
    final salt = random.nextBytes(32);
    final generator = SRP6VerifierGenerator(
      group: KnockPake.group,
      digest: pc.SHA256Digest(),
    );
    final verifier = generator.generateVerifier(
      salt,
      Uint8List.fromList(utf8.encode(identity)),
      Uint8List.fromList(utf8.encode(code)),
    );
    return KnockPinHost._(code, identity, salt, verifier);
  }

  KnockServerAttempt challenge() {
    final server = SRP6Server(
      group: KnockPake.group,
      v: verifier,
      digest: pc.SHA256Digest(),
      random: KnockPake.random(),
    );
    final public = server.generateServerCredentials()!;
    return KnockServerAttempt(server, public.toRadixString(16));
  }
}

class KnockServerAttempt {
  KnockServerAttempt(this._server, this.publicValue);
  final SRP6Server _server;
  final String publicValue;

  ({String proof, BigInt key}) verify(String clientPublic, String clientProof) {
    _server.calculateSecret(KnockPake.publicValue(clientPublic));
    if (!_server.verifyClientEvidenceMessage(KnockPake.evidence(clientProof))) {
      throw const FormatException(
        'Codice non corretto o identità non verificata',
      );
    }
    final proof = _server.calculateServerEvidenceMessage()!;
    return (
      proof: proof.toRadixString(16),
      key: _server.calculateSessionKey()!,
    );
  }
}

class KnockClientAttempt {
  KnockClientAttempt._(this._client, this.publicValue, this.proof);
  final SRP6Client _client;
  final String publicValue;
  final String proof;

  factory KnockClientAttempt.create({
    required String identity,
    required String code,
    required String salt,
    required String serverPublic,
  }) {
    if (!RegExp(r'^\d{6}$').hasMatch(code) || salt.length > 48) {
      throw const FormatException('Inserisci le sei cifre del codice');
    }
    final saltBytes = base64Url.decode(salt);
    if (saltBytes.length != 32) {
      throw const FormatException('Sale SRP non valido');
    }
    final client = SRP6Client(
      group: KnockPake.group,
      digest: pc.SHA256Digest(),
      random: KnockPake.random(),
    );
    final public = client.generateClientCredentials(
      saltBytes,
      Uint8List.fromList(utf8.encode(identity)),
      Uint8List.fromList(utf8.encode(code)),
    )!;
    client.calculateSecret(KnockPake.publicValue(serverPublic));
    final proof = client.calculateClientEvidenceMessage()!;
    return KnockClientAttempt._(
      client,
      public.toRadixString(16),
      proof.toRadixString(16),
    );
  }

  BigInt verify(String serverProof) {
    if (!_client.verifyServerEvidenceMessage(KnockPake.evidence(serverProof))) {
      throw const FormatException('Identità di chi bussa non verificata');
    }
    return _client.calculateSessionKey()!;
  }
}
