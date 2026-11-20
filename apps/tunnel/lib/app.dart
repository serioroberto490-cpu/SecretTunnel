import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:open_filex/open_filex.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'core/models.dart';
import 'platform/mix_source.dart';
import 'core/tunnel_service.dart';
import 'platform/desktop.dart';
import 'platform/app_metadata.dart';
import 'platform/apk_installer.dart';
import 'ui/bathroom_door.dart';
import 'ui/signed_screen.dart';
import 'ui/sewer_wall.dart';
import 'ui/drag_out_file.dart';
import 'ui/knock_panel.dart';

ThemeData tunnelTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: accentBlue,
    brightness: Brightness.dark,
  ),
  scaffoldBackgroundColor: background,
  cardTheme: CardThemeData(
    color: const Color(0xf20d1923),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
      side: const BorderSide(color: Color(0xff30414e)),
    ),
  ),
  navigationBarTheme: const NavigationBarThemeData(
    backgroundColor: Color(0xff080f16),
    indicatorColor: Color(0xff203b50),
  ),
  splashFactory: NoSplash.splashFactory,
);

class TunnelApp extends StatelessWidget {
  const TunnelApp({required this.service, super.key});
  final TunnelService service;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tunnel',
    debugShowCheckedModeBanner: false,
    theme: tunnelTheme(),
    home: TunnelHome(service: service),
  );
}

class _Draft {
  _Draft(this.file, this.name, this.size);
  final File file;
  final String name;
  final int size;
}

class TunnelHome extends StatefulWidget {
  const TunnelHome({required this.service, super.key});
  final TunnelService service;
  @override
  State<TunnelHome> createState() => _TunnelHomeState();
}

class _TunnelHomeState extends State<TunnelHome> with WidgetsBindingObserver {
  static const _native = MethodChannel('tunnel/files');
  TunnelService get service => widget.service;
  int page = 0;
  bool working = false;
  bool dragOver = false;
  final preparedExports = <String, Future<String>>{};
  String? shownMessage;
  String? mixSourceDiagnostic;

  Future<void> checkMixSource() async {
    final source = await const MixSourceProbe().read();
    if (!mounted) return;
    setState(
      () => mixSourceDiagnostic = !source.available
          ? 'VST3 non rilevato'
          : !source.enabled
          ? 'VST3 rilevato, sorgente disabilitata'
          : source.sampleRate != 48000
          ? 'Frequenza rilevata: ${source.sampleRate} Hz (servono 48.000 Hz)'
          : !source.realtime
          ? 'Nessun processing in tempo reale rilevato'
          : 'VST3 abilitato · 48 kHz realtime rilevato. Controlla PRONTO nel plugin.',
    );
  }

  final selected = <String>{};
  final drafts = <_Draft>[];
  final apkInstaller = ApkInstaller();
  String? installingApkId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    service.addListener(changed);
    if (Platform.isAndroid) {
      _native.setMethodCallHandler((call) async {
        if (call.method == 'sharedFiles') {
          await guard(() => _importShared(call.arguments as List));
        } else if (call.method == 'shareError') {
          service.inform('Condivisione non riuscita: ${call.arguments}');
        }
      });
      unawaited(
        guard(() async {
          final shared = await _native.invokeListMethod<dynamic>('takeShared');
          if (shared != null) await _importShared(shared);
        }),
      );
    }
  }

  void changed() {
    if (!mounted) return;
    setState(() {});
    if (service.message != null && service.message != shownMessage) {
      shownMessage = service.message;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(service.message!),
            duration: const Duration(seconds: 5),
          ),
        );
      });
    }
  }

  Future<void> guard(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      if (mounted) service.inform('$error');
    }
  }

  Future<void> _importShared(List<dynamic> items) async {
    for (final raw in items) {
      final item = raw as Map;
      final file = File(item['path'] as String);
      await addDraft(
        file.openRead(),
        item['name'] as String,
        await file.length(),
      );
      await file.delete();
    }
    if (mounted) setState(() => page = 0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!Platform.isAndroid) return;
    if (state == AppLifecycleState.paused) {
      service.audio.suspendUiPolling();
      unawaited(
        guard(() => service.stopNetwork(preserveMix: service.audio.receiving)),
      );
    } else if (state == AppLifecycleState.resumed) {
      unawaited(
        guard(() async {
          await service.audio.resumeUiPolling();
          await service.startNetwork();
        }),
      );
    }
  }

  @override
  void dispose() {
    service.removeListener(changed);
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isAndroid) _native.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> addDraft(Stream<List<int>> data, String name, int size) async {
    if (size > maxFileBytes) throw ArgumentError('Massimo 10 GB per file');
    final directory = Directory('${service.root.path}/drafts');
    await directory.create(recursive: true);
    final file = File('${directory.path}/${randomToken()}.bin');
    var bytes = 0;
    try {
      await data
          .map((chunk) {
            bytes += chunk.length;
            if (bytes > maxFileBytes) throw ArgumentError('File troppo grande');
            return chunk;
          })
          .pipe(file.openWrite());
      if (!mounted) {
        await file.delete();
        return;
      }
      setState(() => drafts.add(_Draft(file, displayName(name), bytes)));
    } on Object {
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }

  Future<void> pick() => guard(() async {
    final files = await openFiles();
    if (!mounted) return;
    setState(() => working = true);
    try {
      for (final file in files) {
        await addDraft(file.openRead(), file.name, await file.length());
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
  });

  Future<void> send() => guard(() async {
    final targets = service.peers
        .where((p) => p.online && selected.contains(p.id))
        .map((p) => p.id)
        .toList();
    if (targets.isEmpty) throw StateError('Nessun destinatario disponibile');
    setState(() => working = true);
    final submitted = <String>{};
    try {
      for (final draft in List<_Draft>.of(drafts)) {
        final job = await service.enqueue(draft.file, draft.name, targets);
        submitted.add(job.id);
        drafts.remove(draft);
        await draft.file.delete();
      }
    } finally {
      if (mounted) setState(() => working = false);
    }
    if (mounted) setState(() => page = 2);
    await service.sendPending(only: submitted);
  });

  Future<bool> confirm(
    String title,
    String text, {
    String confirmLabel = 'Conferma',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ) ??
      false;

  Future<String?> editText(
    String title,
    String initial, {
    int? maxLength,
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: maxLength,
          maxLines: maxLength == null ? 4 : 1,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            child: const Text('Conferma'),
          ),
        ],
      ),
    );
    // The route may still be animating out when showDialog resolves.
    Future<void>.delayed(const Duration(seconds: 1), controller.dispose);
    return result;
  }

  Future<void> showInvitation() => guard(() async {
    if (service.addresses.isEmpty) {
      throw StateError('Nessun indirizzo locale. Collega Wi-Fi o Ethernet.');
    }
    var host = service.addresses.first;
    var invitation = service.createInvitation(host);
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Associa un Bagno'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Apri Tunnel sull’altro dispositivo e scansiona il QR '
                    'o incolla l’invito. Valido 5 minuti, un solo utilizzo.\n'
                    'Non condividere l’invito con persone non autorizzate.',
                  ),
                  DropdownButton<String>(
                    value: host,
                    isExpanded: true,
                    items: service.addresses
                        .map(
                          (address) => DropdownMenuItem(
                            value: address,
                            child: Text(address),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      update(() {
                        host = value;
                        invitation = service.createInvitation(host);
                      });
                    },
                  ),
                  Container(
                    color: Colors.white,
                    child: QrImageView(data: invitation.link, size: 260),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: invitation.link),
                      );
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copia invito'),
                  ),
                  const Text(
                    'Più indirizzi? Scegli quello della rete condivisa, '
                    'non quello di VPN o adattatori virtuali.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Chiudi'),
            ),
          ],
        ),
      ),
    );
    service.cancelInvitation();
  });

  Future<void> importInvitation() => guard(() async {
    final value = await editText('Incolla invito Tunnel', '');
    if (value != null) await service.pair(value);
  });

  Future<void> scan() => guard(() async {
    final value = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const _Scanner()));
    if (value != null) await service.pair(value);
  });

  Future<void> saveFile(StagedFile item) => guard(() async {
    if (Platform.isAndroid) {
      final saved = await _native.invokeMethod<bool>('exportFile', {
        'path': service.inboxFile(item).path,
        'name': item.name,
      });
      if (saved == true) {
        service.inform('Copia salvata. L’originale resta nella vaschetta.');
      }
    } else {
      final target = await getSaveLocation(suggestedName: item.name);
      if (target == null) return;
      if (File(target.path).absolute.path ==
          service.inboxFile(item).absolute.path) {
        throw ArgumentError('Scegli una cartella esterna alla vaschetta');
      }
      await service.inboxFile(item).copy(target.path);
      service.inform(
        'Copia salvata. Il file nella vaschetta non è stato eliminato.',
      );
    }
  });

  Future<void> installApk(StagedFile item) async {
    if (installingApkId != null) return;
    setState(() => installingApkId = item.id);
    try {
      final outcome = await apkInstaller.install(
        sourcePath: service.inboxFile(item).path,
        name: item.name,
        confirmInstall: () async =>
            mounted &&
            await confirm(
              'Installare questo APK?',
              '${item.name}\n\nProsegui solo se il file proviene da una fonte '
                  'attendibile. Android chiederà la conferma finale. '
                  'Il file resterà nella vaschetta.',
              confirmLabel: 'Continua',
            ),
        confirmPermission: () async =>
            mounted &&
            await confirm(
              'Autorizza Tunnel come origine',
              'Android deve consentire a Tunnel di richiedere l’installazione '
                  'di app. Aprirò la pagina “Installa app sconosciute”: abilita '
                  '“Consenti da questa origine” solo per Tunnel, poi torna qui.\n\n'
                  'Puoi revocare questa autorizzazione dalle impostazioni Android. '
                  'Se preferisci, annulla e usa Salva.',
              confirmLabel: 'Apri impostazioni',
            ),
      );
      if (!mounted) return;
      switch (outcome) {
        case ApkInstallOutcome.cancelled:
          break;
        case ApkInstallOutcome.permissionDenied:
          service.inform(
            'Autorizzazione non concessa. Nessuna installazione '
            'avviata: puoi riprovare o salvare l’APK.',
          );
        case ApkInstallOutcome.installerOpened:
          service.inform(
            'Richiesta inviata all’installer Android: '
            'conferma lì per proseguire. Il file resta nella vaschetta.',
          );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        service.inform(
          error.message ??
              'Impossibile richiedere '
                  'l’installazione. Puoi salvare l’APK e aprirlo dal gestore file.',
        );
      }
    } on Object catch (error) {
      if (mounted) service.inform('Installazione non avviata: $error');
    } finally {
      if (mounted) setState(() => installingApkId = null);
    }
  }

  Future<String> prepareDrag(StagedFile item) =>
      preparedExports.putIfAbsent(item.id, () async {
        final directory = Directory(
          '${service.root.path}/dragExports/${item.id}',
        );
        await directory.create(recursive: true);
        final destination = File('${directory.path}/${displayName(item.name)}');
        if (!await destination.exists()) {
          final linked = await DesktopIntegration.instance.linkExport(
            service.inboxFile(item).path,
            destination.path,
          );
          if (!linked) await service.inboxFile(item).copy(destination.path);
        }
        return destination.path;
      });

  Widget receivedHeader(StagedFile item) {
    final header = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.description_outlined, color: accentBlue),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: Theme.of(context).textTheme.titleMedium),
                Text('${sizeLabel(item.size)} · da ${item.sender}'),
                if (Platform.isWindows)
                  const Text(
                    'Trascina sul Desktop o in una cartella per copiarlo',
                    style: TextStyle(fontSize: 12, color: Color(0xff8ba6ba)),
                  ),
              ],
            ),
          ),
          if (Platform.isWindows) const Icon(Icons.drag_indicator),
        ],
      ),
    );
    if (!Platform.isWindows) return header;
    return DragOutFile(
      prepare: () => prepareDrag(item),
      onError: (error) {
        preparedExports.remove(item.id);
        service.inform('Trascinamento non riuscito: $error');
      },
      child: header,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        children: [
          const ToiletSymbol(),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('TUNNEL'),
                Text(
                  AppMetadata.label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xff8ba6ba),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      backgroundColor: background,
      actions: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Icon(
            service.listening ? Icons.wifi : Icons.wifi_off,
            color: accentBlue,
          ),
        ),
      ],
    ),
    body: SewerWall(
      child: SignedScreen(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${service.name} · ${service.listening ? "LAN attiva" : "Ricezione file sospesa"}',
                        style: const TextStyle(color: accentBlue),
                      ),
                      const SizedBox(height: 24),
                      if (service.audioPlatform.canSend)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextButton(
                              onPressed: () => guard(checkMixSource),
                              child: const Text('Verifica sorgente REAPER'),
                            ),
                            if (mixSourceDiagnostic case final source?)
                              Text('Ultima verifica: $source'),
                          ],
                        ),
                      if (service.audio.active ||
                          service.audio.diagnosticPeer != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Check mix · ${service.audio.diagnosticPeer ?? "Preparazione"}',
                                ),
                                Text(
                                  service.audio.status?.playing == true
                                      ? '${service.audio.receiving ? "In ascolto" : "Telefono in ascolto"} · PCM 48 kHz stereo'
                                      : service.audio.phase,
                                ),
                                if (service.audio.diagnosticError
                                    case final error?)
                                  SelectableText('Ultimo errore: $error'),
                                Text(
                                  'Richiesta HTTPS: ${service.audio.requestAccepted ? "accettata" : "non ancora confermata"}',
                                ),
                                if (service.audioPlatform.canSend)
                                  Text(
                                    'UDP: ${service.audio.diagnosticStatus?.udpConfirmed == true ? "telefono confermato" : "non confermato"} · '
                                    'pacchetti inviati: ${service.audio.diagnosticStatus?.packets ?? 0}',
                                  ),
                                if (service.audioPlatform.canReceive)
                                  Text(
                                    'Pacchetti ricevuti: ${service.audio.diagnosticStatus?.packets ?? 0} · '
                                    'frame riprodotti: ${service.audio.diagnosticStatus?.renderedFrames ?? 0}',
                                  ),
                                if (service.audio.active)
                                  const Text(
                                    'File sulla coppia in attesa · nessun retry automatico',
                                  ),
                                if (service.audio.receiving &&
                                    service.audio.status != null)
                                  Text(
                                    'Buffer rete: ${service.audio.status!.bufferMs} ms · '
                                    'pacchetti mancanti: ${service.audio.status!.missing}',
                                  ),
                                if ((service.audio.status?.missing ?? 0) > 0)
                                  const Text(
                                    'Rete instabile: eventuali scatti '
                                    'potrebbero non appartenere al mix.',
                                  ),
                                if (service.audio.active)
                                  TextButton(
                                    onPressed: () => guard(service.audio.stop),
                                    child: const Text('Interrompi check'),
                                  )
                                else
                                  TextButton(
                                    onPressed: service.audio.clearDiagnostic,
                                    child: const Text('Chiudi diagnostica'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      KnockPanel(pairing: service.knocks, run: guard),
                      if (page == 0) ...corridor(),
                      if (page == 1) ...staging(),
                      if (page == 2) ...activity(),
                      if (page == 3) ...settings(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: page,
      animationDuration: Duration.zero,
      onDestinationSelected: (value) => setState(() => page = value),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.door_front_door_outlined),
          label: 'Corridoio',
        ),
        NavigationDestination(
          icon: Icon(Icons.inbox_outlined),
          label: 'Vaschetta',
        ),
        NavigationDestination(icon: Icon(Icons.swap_vert), label: 'Attività'),
        NavigationDestination(icon: Icon(Icons.tune), label: 'Impostazioni'),
      ],
    ),
  );

  List<Widget> corridor() => [
    Text(
      'Scegli il tuo scarico.',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 12),
    if (service.visibleToNewDevices) ...[
      const Text('Bagni in rete · nomi non verificati'),
      const SizedBox(height: 12),
      if (service.nearby.isEmpty)
        const Text(
          'Nessun nuovo Bagno visibile. Apri Tunnel sull’altro dispositivo e abilita la visibilità.',
        ),
      Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final device in service.nearby)
            BathroomDoor.unpaired(
              deviceName: device.name,
              available: device.online,
              onTap: () => guard(() => service.knocks.start(device)),
            ),
        ],
      ),
      const SizedBox(height: 16),
    ],
    if (service.peers.isEmpty) ...[
      const Text(
        'Nessun Bagno associato. Configura i tuoi dispositivi per iniziare.',
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: showInvitation,
        icon: const Icon(Icons.qr_code),
        label: const Text('Associa un dispositivo'),
      ),
      TextButton(
        onPressed: importInvitation,
        child: const Text('Ho già un invito'),
      ),
    ],
    if (service.peers.isNotEmpty) ...[
      Wrap(
        spacing: 12,
        children: [
          OutlinedButton.icon(
            onPressed: () => setState(() {
              selected
                ..clear()
                ..addAll(service.peers.where((p) => p.online).map((p) => p.id));
            }),
            icon: const Icon(Icons.done_all),
            label: const Text('Tutti i disponibili'),
          ),
          TextButton.icon(
            onPressed: () => guard(() async {
              await Future.wait(service.peers.map(service.probe));
            }),
            icon: const Icon(Icons.refresh),
            label: const Text('Aggiorna'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          for (final peer in service.peers)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BathroomDoor(
                  peer: peer,
                  receivingMix: service.audio.isListeningTo(peer.id),
                  preparingMix:
                      service.audio.receiving &&
                      service.audio.peer?.id == peer.id &&
                      !service.audio.isListeningTo(peer.id),
                  selected: selected.contains(peer.id),
                  onTap: () => setState(() {
                    if (!selected.add(peer.id)) selected.remove(peer.id);
                  }),
                ),
                if (service.audioPlatform.canReceive)
                  TextButton.icon(
                    onPressed: !peer.online || service.audio.active
                        ? null
                        : () => guard(() async {
                            await service.probe(peer);
                            await service.audio.listen(peer);
                          }),
                    icon: const Icon(Icons.headphones),
                    label: const Text('Ascolta mix'),
                  ),
              ],
            ),
        ],
      ),
    ],
    const SizedBox(height: 24),
    if (service.audioPlatform.canSend)
      const Text(
        'Check mix: inserisci Tunnel Audio VST3 sul master o bus REAPER, '
        'abilita la sorgente e avvia la riproduzione a 48 kHz. '
        'Sul telefono associato premi “Ascolta mix”.',
      ),
    Text(
      '${service.peers.where((p) => p.online && selected.contains(p.id)).length} destinatari selezionati',
    ),
    const SizedBox(height: 16),
    DropTarget(
      enable: Platform.isWindows && !working && !service.busy,
      onDragEntered: (_) => setState(() => dragOver = true),
      onDragExited: (_) => setState(() => dragOver = false),
      onDragDone: (details) async {
        if (mounted) {
          setState(() {
            working = true;
            dragOver = false;
          });
        }
        try {
          await guard(() async {
            for (final item in details.files) {
              await addDraft(item.openRead(), item.name, await item.length());
            }
          });
        } finally {
          if (mounted) setState(() => working = false);
        }
      },
      child: Card(
        color: dragOver ? const Color(0xff19384b) : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(
            color: dragOver ? accentBlue : const Color(0xff3d596b),
            width: dragOver ? 2 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(
                Icons.move_to_inbox_outlined,
                size: 30,
                color: accentBlue,
              ),
              const SizedBox(height: 10),
              Text(
                dragOver
                    ? 'Rilascia qui i file'
                    : 'Trascina qui foto e documenti',
              ),
              const SizedBox(height: 4),
              const Text(
                'Area di ingresso · nessun invio finché non azioni lo sciacquone',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: working || service.busy ? null : pick,
                icon: const Icon(Icons.add),
                label: const Text('Scegli file'),
              ),
            ],
          ),
        ),
      ),
    ),
    for (final draft in drafts)
      ListTile(
        title: Text(draft.name),
        subtitle: Text(sizeLabel(draft.size)),
        trailing: IconButton(
          tooltip: 'Rimuovi dalla preparazione',
          onPressed: working
              ? null
              : () => guard(() async {
                  await draft.file.delete();
                  if (mounted) setState(() => drafts.remove(draft));
                }),
          icon: const Icon(Icons.close),
        ),
      ),
    const SizedBox(height: 12),
    FilledButton.icon(
      onPressed:
          working ||
              service.busy ||
              drafts.isEmpty ||
              !service.peers.any((p) => p.online && selected.contains(p.id))
          ? null
          : send,
      icon: const Icon(Icons.plumbing),
      label: Text(working ? 'Preparazione…' : 'Tira lo sciacquone'),
    ),
    const SizedBox(height: 8),
    const Text(
      'Un tentativo. In caso di errore, avviso e attesa di “Riprova”.',
    ),
  ];

  List<Widget> staging() => [
    Text('La vaschetta', style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 12),
    Text('${sizeLabel(service.usedBytes)} / ${sizeLabel(service.quotaBytes)}'),
    for (final entry in service.incomingProgress.entries)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ricezione: ${entry.key}'),
            LinearProgressIndicator(value: entry.value),
          ],
        ),
      ),
    if (service.incomingProgress.isNotEmpty)
      OutlinedButton(
        onPressed: service.cancelReceiving,
        child: const Text('Interrompi ricezioni'),
      ),
    if (service.inbox.isEmpty)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text('Tutto pulito. Nessun file ricevuto.'),
      ),
    for (final item in service.inbox)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              receivedHeader(item),
              Wrap(
                spacing: 8,
                children: [
                  if (Platform.isAndroid && ApkInstaller.isApk(item.name))
                    TextButton.icon(
                      onPressed: installingApkId == null
                          ? () => installApk(item)
                          : null,
                      icon: const Icon(Icons.install_mobile),
                      label: Text(
                        installingApkId == item.id
                            ? 'Preparazione…'
                            : 'Installa',
                      ),
                    )
                  else
                    TextButton.icon(
                      onPressed: () => guard(() async {
                        final directory = Directory(
                          '${service.root.path}/opened/${item.id}',
                        );
                        await directory.create(recursive: true);
                        final copy = await service
                            .inboxFile(item)
                            .copy(
                              '${directory.path}/${displayName(item.name)}',
                            );
                        final result = await OpenFilex.open(copy.path);
                        if (result.type != ResultType.done) {
                          throw StateError(result.message);
                        }
                      }),
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Apri'),
                    ),
                  TextButton.icon(
                    onPressed: () => saveFile(item),
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Salva'),
                  ),
                  TextButton.icon(
                    onPressed: installingApkId != null
                        ? null
                        : () => guard(() async {
                            if (await confirm('Elimina file?', item.name)) {
                              await service.deleteReceived(item);
                            }
                          }),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Elimina'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    const SizedBox(height: 16),
    OutlinedButton.icon(
      onPressed: service.inbox.isEmpty || installingApkId != null
          ? null
          : () => guard(() async {
              if (await confirm(
                'Pulisci la vaschetta?',
                'Elimina ${service.inbox.length} file da questo dispositivo. '
                    'Le copie salvate e gli altri Bagni non verranno toccati.',
              )) {
                await service.clearInbox();
              }
            }),
      icon: const Icon(Icons.delete_sweep_outlined),
      label: const Text('Pulisci'),
    ),
  ];

  List<Widget> activity() => [
    Text('Nelle tubature', style: Theme.of(context).textTheme.headlineMedium),
    const SizedBox(height: 12),
    if (service.jobs.isEmpty) const Text('Nessun invio.'),
    for (final job in service.jobs.reversed)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(job.name),
              Text('${sizeLabel(job.size)} · ${job.status}'),
              Text(
                '${job.targets.values.where((v) => v).length}/${job.targets.length} destinatari confermati',
              ),
              if (service.busy && !job.complete)
                LinearProgressIndicator(value: job.progress),
              if (job.error != null) Text(job.error!),
              if (!service.busy)
                TextButton(
                  onPressed: () => guard(() => service.removeJob(job)),
                  child: Text(
                    job.complete ? 'Rimuovi dalla cronologia' : 'Annulla invio',
                  ),
                ),
            ],
          ),
        ),
      ),
    const SizedBox(height: 12),
    if (service.busy)
      OutlinedButton(
        onPressed: service.cancelSending,
        child: const Text('Interrompi invio'),
      ),
    if (!service.busy && service.jobs.any((j) => !j.complete))
      FilledButton.icon(
        onPressed: () => guard(service.retryPending),
        icon: const Icon(Icons.refresh),
        label: const Text('Riprova invii in attesa'),
      ),
  ];

  List<Widget> settings() => [
    Text(
      'Dietro le tubature',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Rendimi visibile ai nuovi dispositivi'),
      subtitle: const Text(
        'Mostra il nome del Bagno sulla LAN e consenti le bussate. I dispositivi già associati continuano a funzionare.',
      ),
      value: service.visibleToNewDevices,
      onChanged: (value) => guard(() => service.setVisibleToNewDevices(value)),
    ),
    ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Nome del Bagno'),
      subtitle: Text(service.name),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => guard(() async {
        final value = await editText(
          'Nome del Bagno',
          service.name,
          maxLength: 40,
        );
        if (value != null) await service.rename(value);
      }),
    ),
    SelectableText(
      'Indirizzi locali: ${service.addresses.join(", ")}\nPorta TLS: ${service.port}',
    ),
    const SizedBox(height: 16),
    Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: showInvitation,
          icon: const Icon(Icons.qr_code),
          label: const Text('Mostra invito'),
        ),
        OutlinedButton(
          onPressed: importInvitation,
          child: const Text('Incolla invito'),
        ),
        if (Platform.isAndroid)
          OutlinedButton.icon(
            onPressed: scan,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scansiona QR'),
          ),
      ],
    ),
    const SizedBox(height: 16),
    const Text(
      'Scansiona o incolla soltanto inviti mostrati dai tuoi dispositivi.',
    ),
    for (final peer in service.peers)
      ListTile(
        title: Text(peer.name),
        subtitle: Text('${peer.host}:${peer.port}'),
        trailing: IconButton(
          tooltip: 'Revoca associazione',
          icon: const Icon(Icons.link_off),
          onPressed: () => guard(() async {
            if (await confirm('Revoca associazione?', peer.name)) {
              await service.revoke(peer);
            }
          }),
        ),
      ),
    const Divider(height: 32),
    ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Limite vaschetta'),
      subtitle: Text(sizeLabel(service.quotaBytes)),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => guard(() async {
        final value = await editText(
          'Limite in GB',
          '${service.quotaBytes ~/ (1024 * 1024 * 1024)}',
          maxLength: 4,
        );
        if (value == null) return;
        final gb = int.tryParse(value);
        if (gb == null || gb < 1 || gb > 1000) {
          throw ArgumentError('Inserisci un numero tra 1 e 1000');
        }
        await service.setQuota(gb * 1024 * 1024 * 1024);
      }),
    ),
    if (Platform.isWindows)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Avvia con Windows'),
        subtitle: const Text(
          'Facoltativo. La chiusura della finestra lascia Tunnel vicino all’orologio.',
        ),
        value: DesktopIntegration.instance.startupEnabled,
        onChanged: (enabled) => guard(() async {
          await DesktopIntegration.instance.setStartup(enabled);
          if (mounted) setState(() {});
        }),
      ),
    const SizedBox(height: 16),
    const Text('Solo LAN · trasferimenti TLS · nessun account · nessun suono'),
    const SizedBox(height: 8),
    Text(
      AppMetadata.label,
      style: const TextStyle(fontSize: 12, color: Color(0xff8ba6ba)),
    ),
    if (Platform.isAndroid)
      const Text(
        'Tieni Tunnel aperto per ricevere. Uscendo dall’app i trasferimenti possono interrompersi.',
      ),
  ];
}

class _Scanner extends StatefulWidget {
  const _Scanner();
  @override
  State<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends State<_Scanner> {
  bool found = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scansiona l’invito Tunnel')),
    body: SignedScreen(
      child: MobileScanner(
        onDetect: (capture) {
          if (found) return;
          final value = capture.barcodes.firstOrNull?.rawValue;
          if (value == null || !value.startsWith('tunnel://pair')) return;
          found = true;
          Navigator.pop(context, value);
        },
      ),
    ),
  );
}
