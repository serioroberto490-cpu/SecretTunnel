import 'dart:io';

import 'package:flutter/services.dart';

class AppMetadata {
  static String label = 'Build di sviluppo';

  static Future<void> load() async {
    final channel = MethodChannel(
      Platform.isWindows ? 'tunnel/desktop' : 'tunnel/files',
    );
    final value = await channel.invokeMethod<String>('version');
    if (value != null) label = 'Versione $value';
  }
}
