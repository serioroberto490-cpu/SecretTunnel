import 'dart:io';

import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as wm;

import '../core/tunnel_service.dart';

class DesktopIntegration {
  DesktopIntegration._();
  static final instance = DesktopIntegration._();
  tray.TrayIcon? _icon;
  bool startupEnabled = false;
  bool _exiting = false;
  static const _startupKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';

  Future<bool> _readStartup() async {
    final result = await Process.run('reg.exe', [
      'query',
      _startupKey,
      '/v',
      'Tunnel',
      '/reg:64',
    ]);
    return result.exitCode == 0 &&
        result.stdout.toString().contains('"${Platform.resolvedExecutable}"');
  }

  Future<void> initialize(TunnelService service) async {
    startupEnabled = await _readStartup();
    final window = wm.WindowManager.instance.getCurrent();
    if (window == null) return;
    window.title = 'Tunnel — scambio locale';
    final icon = tray.TrayIcon.create();
    if (icon == null) return;
    _icon = icon;
    icon.icon = tray.ImageAsset.fromAsset('assets/tray.ico');
    icon.setTooltip('Tunnel · pronto a ricevere sulla rete locale');
    final menu = tray.Menu.create()!;
    final show = tray.MenuItem.createWithLabelAndType(
      'Apri Tunnel',
      tray.MenuItemType.normal,
    )!;
    show.addListener((event) {
      if (event is tray.MenuItemClickedEvent) {
        window.show();
        window.focus();
      }
    });
    final quit = tray.MenuItem.createWithLabelAndType(
      'Esci',
      tray.MenuItemType.normal,
    )!;
    quit.addListener((event) async {
      if (event is tray.MenuItemClickedEvent && !_exiting) {
        _exiting = true;
        await service.shutdown();
        icon.dispose();
        window.close();
      }
    });
    menu.addItem(show);
    menu.addSeparator();
    menu.addItem(quit);
    icon.setContextMenu(menu);
    icon.setContextMenuTrigger(tray.ContextMenuTrigger.rightClicked);
    icon.addListener((event) {
      if (event is tray.TrayIconClickedEvent) {
        window.show();
        window.focus();
      }
    });
    icon.setVisible(true);
    window.addListener((event) {
      if (event is wm.WindowCloseRequestedEvent && !_exiting && _icon != null) {
        event.request.cancel();
        window.hide();
      }
    });
  }

  Future<void> setStartup(bool enabled) async {
    if (enabled) {
      final result = await Process.run('reg.exe', [
        'add',
        _startupKey,
        '/v',
        'Tunnel',
        '/t',
        'REG_SZ',
        '/d',
        '"${Platform.resolvedExecutable}"',
        '/f',
        '/reg:64',
      ]);
      if (result.exitCode != 0) {
        throw StateError('Avvio automatico non configurato');
      }
    } else {
      final result = await Process.run('reg.exe', [
        'delete',
        _startupKey,
        '/v',
        'Tunnel',
        '/f',
        '/reg:64',
      ]);
      if (result.exitCode != 0 && startupEnabled) {
        throw StateError('Avvio automatico non disattivato');
      }
    }
    startupEnabled = await _readStartup();
    if (startupEnabled != enabled) {
      throw StateError('Windows non ha applicato la modifica');
    }
  }
}
