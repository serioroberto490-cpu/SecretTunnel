import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

const accentBlue = Color(0xff78bfff);
const background = Color(0xff080f16);

class BathroomDoor extends StatelessWidget {
  const BathroomDoor({
    required this.peer,
    required this.selected,
    required this.onTap,
    this.receivingMix = false,
    this.preparingMix = false,
    super.key,
  }) : deviceName = null,
       available = null;
  const BathroomDoor.unpaired({
    required this.deviceName,
    required this.available,
    required this.onTap,
    super.key,
  }) : peer = null,
       receivingMix = false,
       preparingMix = false,
       selected = false;
  final Peer? peer;
  final String? deviceName;
  final bool? available;
  final bool selected;
  final bool receivingMix;
  final bool preparingMix;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final online = receivingMix || preparingMix || (peer?.online ?? available!);
    final name = peer?.name ?? deviceName!;
    final status = receivingMix && online
        ? 'In ascolto · check mix'
        : preparingMix
        ? 'Collegamento audio…'
        : peer == null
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
                  key: ValueKey(
                    receivingMix
                        ? 'mix-door-open'
                        : preparingMix
                        ? 'mix-door-preparing'
                        : 'mix-door-idle',
                  ),
                  height: 184,
                  width: double.infinity,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _DoorPainter(
                        online,
                        selected,
                        receivingMix,
                        preparingMix,
                      ),
                    ),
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
  const _DoorPainter(
    this.online,
    this.selected,
    this.receivingMix,
    this.preparingMix,
  );
  final bool online;
  final bool selected;
  final bool receivingMix;
  final bool preparingMix;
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
    if (online && receivingMix) {
      _paintListening(canvas, size);
      return;
    }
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
    if (preparingMix) {
      canvas.drawRect(
        Rect.fromLTWH(w - 20, 8, 10, h - 10),
        Paint()..color = const Color(0xff78bfff),
      );
    }
  }

  void _paintListening(Canvas canvas, Size size) {
    // One static vector drawing. No ticker, blur, shader or audio-rate repaint.
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.scale(w / 160, h / 184);
    canvas.drawRect(
      const Rect.fromLTRB(8, 8, 152, 184),
      Paint()..color = const Color(0xff16354b),
    );
    final tile = Paint()
      ..color = const Color(0xff294b60)
      ..strokeWidth = 1;
    for (var y = 24.0; y < 184; y += 30) {
      canvas.drawLine(Offset(10, y), Offset(150, y), tile);
    }
    for (var x = 25.0; x < 152; x += 30) {
      canvas.drawLine(Offset(x, 8), Offset(x, 184), tile);
    }
    final porcelain = Paint()..color = const Color(0xff91afbd);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(99, 100, 24, 35),
        const Radius.circular(4),
      ),
      porcelain,
    );
    canvas.drawOval(const Rect.fromLTWH(67, 132, 56, 19), porcelain);
    canvas.drawPath(
      Path()
        ..moveTo(81, 144)
        ..lineTo(104, 144)
        ..lineTo(108, 168)
        ..lineTo(80, 168)
        ..close(),
      porcelain,
    );
    final figure = Paint()
      ..color = const Color(0xff08121b)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(73, 136), const Offset(63, 157), figure);
    canvas.drawLine(const Offset(63, 157), const Offset(49, 157), figure);
    canvas.drawLine(const Offset(91, 138), const Offset(80, 167), figure);
    canvas.drawLine(const Offset(80, 167), const Offset(64, 167), figure);
    canvas.drawCircle(
      const Offset(84, 71),
      11,
      Paint()..color = const Color(0xff91afbd),
    );
    // The newspaper covers almost all of the seated character.
    final paper = Path()
      ..moveTo(43, 83)
      ..lineTo(81, 89)
      ..lineTo(122, 81)
      ..lineTo(117, 132)
      ..lineTo(82, 142)
      ..lineTo(47, 132)
      ..close();
    canvas.drawPath(paper, Paint()..color = const Color(0xffb1c5cb));
    final ink = Paint()
      ..color = const Color(0xff48606c)
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(82, 91), const Offset(82, 136), ink);
    for (var y = 99.0; y <= 124; y += 5) {
      canvas.drawLine(Offset(51, y), Offset(75, y + 3), ink);
      canvas.drawLine(Offset(90, y + 1), Offset(112, y - 3), ink);
    }
    // Door folded against the left jamb: the interior is fully visible.
    canvas.drawPath(
      Path()
        ..moveTo(8, 8)
        ..lineTo(29, 24)
        ..lineTo(29, 180)
        ..lineTo(8, 184)
        ..close(),
      Paint()..color = const Color(0xff253c4b),
    );
    canvas.drawRect(
      const Rect.fromLTWH(20, 105, 6, 4),
      Paint()..color = accentBlue,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DoorPainter oldDelegate) =>
      online != oldDelegate.online ||
      selected != oldDelegate.selected ||
      receivingMix != oldDelegate.receivingMix ||
      preparingMix != oldDelegate.preparingMix;
}
