import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunnel/core/models.dart';
import 'package:tunnel/ui/bathroom_door.dart';

void main() {
  testWidgets(
    'Porta telefono: preparazione distinta da ascolto e reset dopo Stop',
    (tester) async {
      final peer = Peer(
        id: 'a' * 64,
        name: 'PC',
        host: '127.0.0.1',
        port: 9443,
        sendToken: 'a' * 32,
        receiveToken: 'b' * 32,
      );
      Future<void> show({
        bool preparing = false,
        bool listening = false,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: BathroomDoor(
                  peer: peer,
                  selected: false,
                  onTap: () {},
                  preparingMix: preparing,
                  receivingMix: listening,
                ),
              ),
            ),
          ),
        );
      }

      await show(preparing: true);
      expect(find.byKey(const ValueKey('mix-door-preparing')), findsOneWidget);
      expect(find.text('Collegamento audio…'), findsOneWidget);
      expect(find.byKey(const ValueKey('mix-door-open')), findsNothing);
      await show(listening: true);
      expect(find.byKey(const ValueKey('mix-door-open')), findsOneWidget);
      expect(find.text('In ascolto · check mix'), findsOneWidget);
      await show();
      expect(find.byKey(const ValueKey('mix-door-idle')), findsOneWidget);
      expect(find.text('In ascolto · check mix'), findsNothing);
    },
  );
}
