import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

const accentBlue = Color(0xff78bfff);
const background = Color(0xff080f16);

class BathroomDoor extends StatelessWidget {
  const BathroomDoor({
    required this.peer,
    required this.selected,
    required this.onTap,
    super.key,
  }) : deviceName = null,
       available = null;
  const BathroomDoor.unpaired({
    required this.deviceName,
    required this.available,
    required this.onTap,
    super.key,
  }) : peer = null,
       selected = false;
  final Peer? peer;
  final String? deviceName;
  final bool? available;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final online = peer?.online ?? available!;
    final name = peer?.name ?? deviceName!;
    final status = peer == null
        ? 'Da associare · Bussa'
        : online
        ? 'Disponibile'
        : 'Offline';
    return Semantics(
      button: true,
      enabled: online,
      selected: selected,
      label: '$name, $status',
      child: ExcludeSemantics(
        child: SizedBox(
          width: 190,
          child: OutlinedButton(
            onPressed: online ? onTap : null,
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xe6081018),
              padding: const EdgeInsets.all(12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(3),
              ),
              side: BorderSide(
                color: selected ? accentBlue : const Color(0xff30414e),
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 184,
                  width: double.infinity,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _DoorPainter(online, selected)),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: online ? Colors.white : const Color(0xffa0aab5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      selected
                          ? Icons.check_circle
                          : online
                          ? Icons.circle_outlined
                          : Icons.lock_outline,
                      size: 16,
                      color: online ? accentBlue : Colors.grey,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        status,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: online ? accentBlue : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DoorPainter extends CustomPainter {
  const _DoorPainter(this.online, this.selected);
  final bool online;
  final bool selected;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final frame = Paint()..color = const Color(0xff384754);
    canvas.drawRect(Offset.zero & size, frame);
    canvas.drawRect(
      Rect.fromLTWH(5, 5, w - 10, h - 5),
      Paint()..color = const Color(0xff020609),
    );
    if (online) {
      canvas.drawRect(
        Rect.fromLTWH(w - 22, 8, 14, h - 10),
        Paint()
          ..color = selected
              ? const Color(0xff88c7ef)
              : const Color(0xff3e6b84),
      );
      canvas.drawPath(
        Path()
          ..moveTo(w - 22, h)
          ..lineTo(w - 4, h - 1)
          ..lineTo(w, h)
          ..close(),
        Paint()..color = accentBlue,
      );
    }
    final right = w - (online ? 23 : 7);
    canvas.drawRect(
      Rect.fromLTRB(8, 8, right, h),
      Paint()
        ..color = online ? const Color(0xff253c4b) : const Color(0xff111b23),
    );
    // Scratches, seams, rust and deep branching cracks are deterministic.
    final scratches = Paint()
      ..color = const Color(0xff35424a)
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final x = 14.0 + i * 12;
      if (x < right - 5) {
        canvas.drawLine(Offset(x, 12), Offset(x - 3, h - 9), scratches);
      }
    }
    final crack = Path()
      ..moveTo(right - 20, 9)
      ..lineTo(right - 29, 36)
      ..lineTo(right - 17, 51)
      ..lineTo(right - 38, 76)
      ..lineTo(right - 32, 109)
      ..moveTo(right - 17, 51)
      ..lineTo(right - 4, 63)
      ..moveTo(17, h - 5)
      ..lineTo(32, h - 31)
      ..lineTo(25, h - 49)
      ..lineTo(48, h - 71);
    canvas.drawPath(
      crack,
      Paint()
        ..color = const Color(0xff03080c)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final rust = Paint()..color = const Color(0xff5b4540);
    for (final y in [29.0, h - 42]) {
      canvas.drawRect(Rect.fromLTWH(3, y, 11, 8), rust);
      canvas.drawLine(
        Offset(8, y + 8),
        Offset(8, y + 26),
        Paint()
          ..color = const Color(0xff44332e)
          ..strokeWidth = 2,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(29, 24, 48, 30),
      Paint()..color = const Color(0xff070d12),
    );
    final label = TextPainter(
      text: TextSpan(
        text: 'WC',
        style: TextStyle(
          fontSize: 14,
          letterSpacing: 3,
          color: online ? const Color(0xff9ebed2) : Colors.grey,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(37, 30));
    canvas.drawRect(
      Rect.fromLTWH(right - 22, h * .59, 14, 5),
      Paint()..color = const Color(0xff9aabb2),
    );
    canvas.drawRect(
      Rect.fromLTWH(14, h - 14, right - 24, 5),
      Paint()..color = const Color(0xff080e13),
    );
  }

  @override
  bool shouldRepaint(_DoorPainter oldDelegate) =>
      online != oldDelegate.online || selected != oldDelegate.selected;
}
