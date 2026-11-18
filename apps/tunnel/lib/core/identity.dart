import 'dart:convert';
import 'dart:isolate';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SecretStore {
  Future<String?> read();
  Future<void> write(String value);
}

class DeviceSecretStore implements SecretStore {
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read() => _storage.read(key: 'tunnel.identity.v1');
  @override
  Future<void> write(String value) =>
      _storage.write(key: 'tunnel.identity.v1', value: value);
}

// Used only by tests, never selected automatically in production.
class MemorySecretStore implements SecretStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async => value = data;
}

Future<Map<String, String>> createIdentity() => Isolate.run(() {
  final pair = CryptoUtils.generateRSAKeyPair();
  final privateKey = pair.privateKey as RSAPrivateKey;
  final publicKey = pair.publicKey as RSAPublicKey;
  final csr = X509Utils.generateRsaCsrPem(
    {'CN': 'Tunnel local device'},
    privateKey,
    publicKey,
  );
  final certificate = X509Utils.generateSelfSignedCertificate(
    privateKey,
    csr,
    3650,
    notBefore: DateTime.now().subtract(const Duration(days: 1)),
  );
  final body = certificate
      .replaceAll(RegExp(r'-----[^-]+-----'), '')
      .replaceAll(RegExp(r'\s'), '');
  return {
    'certificate': certificate,
    'privateKey': CryptoUtils.encodeRSAPrivateKeyToPem(privateKey),
    'id': sha256.convert(base64.decode(body)).toString(),
  };
});
