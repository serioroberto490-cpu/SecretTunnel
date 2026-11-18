import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/desktop.dart';

/// Native OLE copy, not a Flutter-only drag that Explorer cannot receive.
class DragOutFile extends StatefulWidget {
  const DragOutFile({
    required this.prepare,
    required this.onError,
    required this.child,
    super.key,
  });
  final Future<String> Function() prepare;
  final void Function(Object error) onError;
  final Widget child;
  @override
  State<DragOutFile> createState() => _DragOutFileState();
}

class _DragOutFileState extends State<DragOutFile> {
  Offset? origin;
  Future<String>? prepared;
  bool dragging = false;

  Future<void> startDrag() async {
    if (dragging || prepared == null) return;
    dragging = true;
    try {
      final path = await prepared!;
      if (mounted) await DesktopIntegration.instance.startFileDrag(path);
    } on Object catch (error) {
      widget.onError(error);
    } finally {
      dragging = false;
      origin = null;
    }
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.grab,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        if (event.kind != PointerDeviceKind.mouse ||
            event.buttons != kPrimaryMouseButton) {
          return;
        }
        origin = event.position;
        // The future never leaks an unhandled error if the user only clicks.
        prepared = widget.prepare();
        prepared!.ignore();
      },
      onPointerMove: (event) {
        if (origin != null &&
            event.buttons == kPrimaryMouseButton &&
            (event.position - origin!).distance >= 8) {
          startDrag();
        }
      },
      onPointerUp: (_) => origin = null,
      onPointerCancel: (_) => origin = null,
      child: widget.child,
    ),
  );
}
