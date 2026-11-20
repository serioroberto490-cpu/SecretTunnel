import 'package:flutter/services.dart';

/// Source metadata only. Actual PCM must stay in the native transport engine.
class MixSourceStatus {
  const MixSourceStatus({
    required this.available,
    required this.enabled,
    required this.sampleRate,
    required this.realtime,
  });
  final bool available;
  final bool enabled;
  final int sampleRate;
  final bool realtime;
  bool get compatible =>
      available && enabled && realtime && sampleRate == 48000;
}

class MixSourceProbe {
  const MixSourceProbe();
  static const _channel = MethodChannel('tunnel/desktop');

  Future<MixSourceStatus> read() async {
    final data = await _channel.invokeMapMethod<String, dynamic>(
      'mixSourceStatus',
    );
    return MixSourceStatus(
      available: data?['available'] == true,
      enabled: data?['enabled'] == true,
      sampleRate: data?['sampleRate'] as int? ?? 0,
      realtime: data?['realtime'] == true,
    );
  }
}
