import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunnel/platform/desktop.dart';
import 'package:tunnel/ui/drag_out_file.dart';

void main() {
  testWidgets('Il trascinamento in uscita invoca la copia nativa Windows', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      DesktopIntegration.channel,
      (call) async {
        calls.add(call);
        return true;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DesktopIntegration.channel,
        null,
      ),
    );
    final errors = <Object>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DragOutFile(
            prepare: () async => r'C:\ricevuti\foto.jpg',
            onError: errors.add,
            child: const SizedBox(
              width: 240,
              height: 80,
              child: Text('foto.jpg'),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final start = tester.getCenter(find.text('foto.jpg'));
    await gesture.down(start);
    await tester.pump();
    await gesture.moveTo(start + const Offset(30, 0));
    await tester.pump();
    await gesture.up();
    expect(calls.single.method, 'dragFile');
    expect(calls.single.arguments, {'path': r'C:\ricevuti\foto.jpg'});
    expect(errors, isEmpty);
  });
}
