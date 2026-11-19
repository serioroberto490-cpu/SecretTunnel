import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/knock_pake.dart';

void main() {
  test('SRP autentica il PIN e deriva token distinti per le due direzioni', () {
    final identity = KnockPake.identity('richiesta', 'cert-a', 'cert-b');
    final host = KnockPinHost.create(identity);
    final server = host.challenge();
    final client = KnockClientAttempt.create(
      identity: identity,
      code: host.code,
      salt: base64Url.encode(host.salt),
      serverPublic: server.publicValue,
    );
    final verified = server.verify(client.publicValue, client.proof);
    expect(client.verify(verified.proof), verified.key);
    final tokens = KnockPake.tokens(verified.key, identity);
    expect(tokens.toInitiator, isNot(tokens.toReceiver));
    expect(tokens.toInitiator.length, 43);
  });

  test('PIN errato e contesto/certificato sostituito non autenticano', () {
    final identity = KnockPake.identity('richiesta', 'cert-a', 'cert-b');
    final host = KnockPinHost.create(identity);
    for (final changedIdentity in [false, true]) {
      final server = host.challenge();
      final wrong = host.code == '000000' ? '000001' : '000000';
      final client = KnockClientAttempt.create(
        identity: changedIdentity ? '$identity-modificato' : identity,
        code: changedIdentity ? host.code : wrong,
        salt: base64Url.encode(host.salt),
        serverPublic: server.publicValue,
      );
      expect(
        () => server.verify(client.publicValue, client.proof),
        throwsFormatException,
      );
    }
  });

  test('Valori pubblici nulli, fuori gruppo e prove enormi sono rifiutati', () {
    for (final value in [
      '',
      '0',
      '-1',
      'xyz',
      KnockPake.group.N.toRadixString(16),
      'f' * 769,
    ]) {
      expect(() => KnockPake.publicValue(value), throwsFormatException);
    }
    expect(() => KnockPake.evidence('f' * 65), throwsFormatException);
  });
}
