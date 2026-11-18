import 'package:material_ui/material_ui.dart';

/// Static vector scenery: no images, timers, shaders or network resources.
class SewerWall extends StatelessWidget {
  const SewerWall({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        child: RepaintBoundary(child: CustomPaint(painter: _WallPainter())),
      ),
      child,
    ],
  );
}

class _WallPainter extends CustomPainter {
  const _WallPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xff080f16),
    );
    const tileW = 82.0;
    const tileH = 49.0;
    for (var row = 0; row * tileH < size.height; row++) {
      for (var col = -1; col * tileW < size.width; col++) {
        final x = col * tileW + (row.isOdd ? 35 : 0);
        final y = row * tileH;
        final shade = (row * 7 + col * 3).abs() % 5;
        canvas.drawRect(
          Rect.fromLTWH(x + 2, y + 2, tileW - 4, tileH - 4),
          Paint()
            ..color = [
              const Color(0xff101c27),
              const Color(0xff13212d),
              const Color(0xff0e1a25),
              const Color(0xff15232e),
              const Color(0xff101e29),
            ][shade],
        );
        if ((row * 3 + col).abs() % 7 == 0) {
          final crack = Path()
            ..moveTo(x + 18, y + 2)
            ..lineTo(x + 30, y + 17)
            ..lineTo(x + 25, y + 24)
            ..lineTo(x + 46, y + 41)
            ..lineTo(x + 42, y + 47)
            ..moveTo(x + 25, y + 24)
            ..lineTo(x + 13, y + 32);
          canvas.drawPath(
            crack,
            Paint()
              ..color = const Color(0xff03090e)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4,
          );
        }
      }
    }
    // Oxidised pipes frame the corridor without interfering with its controls.
    for (final x in [6.0, size.width - 12]) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 6, size.height),
        Paint()..color = const Color(0xff263847),
      );
      for (double y = 30; y < size.height; y += 145) {
        canvas.drawRect(
          Rect.fromLTWH(x - 3, y, 12, 9),
          Paint()..color = const Color(0xff40505c),
        );
      }
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0x55030a11),
    );
  }

  @override
  bool shouldRepaint(_WallPainter oldDelegate) => false;
}

class ToiletSymbol extends StatelessWidget {
  const ToiletSymbol({this.size = 28, super.key});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: const CustomPaint(painter: _ToiletPainter()),
  );
}

class _ToiletPainter extends CustomPainter {
  const _ToiletPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    final porcelain = Paint()..color = const Color(0xffb3d4e8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, 2, 16, 11),
        const Radius.circular(2),
      ),
      porcelain,
    );
    canvas.drawRect(
      const Rect.fromLTWH(19, 5, 3, 2),
      Paint()..color = const Color(0xff3f708e),
    );
    canvas.drawOval(const Rect.fromLTWH(5, 12, 22, 10), porcelain);
    canvas.drawOval(
      const Rect.fromLTWH(9, 14, 14, 5),
      Paint()..color = const Color(0xff193145),
    );
    canvas.drawPath(
      Path()
        ..moveTo(9, 21)
        ..lineTo(12, 29)
        ..lineTo(22, 29)
        ..lineTo(20, 21)
        ..close(),
      porcelain,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ToiletPainter oldDelegate) => false;
}
