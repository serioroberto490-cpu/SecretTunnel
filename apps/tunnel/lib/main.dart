import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/identity.dart';
import 'core/tunnel_service.dart';
import 'platform/desktop.dart';
import 'platform/app_metadata.dart';
import 'ui/signed_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late final Future<TunnelService> boot = _start();

  Future<TunnelService> _start() async {
    final directory = await getApplicationSupportDirectory();
    final service = TunnelService(
      root: Directory('${directory.path}/tunnel-v1'),
      secrets: DeviceSecretStore(),
    );
    try {
      await service.initialize();
      await AppMetadata.load();
      if (Platform.isAndroid) await service.audio.resetOrphanOnBoot();
      if (Platform.isWindows) {
        try {
          await DesktopIntegration.instance.initialize(service);
        } on Object catch (error) {
          service.inform('Area di notifica non disponibile: $error');
        }
      }
      return service;
    } on Object {
      await service.shutdown();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TunnelService>(
    future: boot,
    builder: (context, snapshot) {
      if (snapshot.hasData) return TunnelApp(service: snapshot.data!);
      return MaterialApp(
        theme: tunnelTheme(),
        home: Scaffold(
          body: SignedScreen(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  snapshot.hasError
                      ? 'Avvio non riuscito:\n${snapshot.error}\n'
                            'Chiudi e riapri Tunnel dopo aver verificato disco e permessi.'
                      : 'TUNNEL\nPreparazione dell’identità locale…',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
