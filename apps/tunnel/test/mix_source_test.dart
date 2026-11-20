import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/platform/mix_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Il probe Windows riceve solo metadati, senza campioni PCM', () async {
    const channel = MethodChannel('tunnel/desktop');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'mixSourceStatus');
      return {
        'available': true,
        'enabled': true,
        'sampleRate': 48000,
        'realtime': true,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect((await const MixSourceProbe().read()).compatible, isTrue);
  });

  test('Nessuna sorgente o sample rate diverso non è compatibile', () {
    expect(
      const MixSourceStatus(
        available: false,
        enabled: true,
        sampleRate: 48000,
        realtime: true,
      ).compatible,
      isFalse,
    );
    expect(
      const MixSourceStatus(
        available: true,
        enabled: true,
        sampleRate: 96000,
        realtime: true,
      ).compatible,
      isFalse,
    );
  });
}
