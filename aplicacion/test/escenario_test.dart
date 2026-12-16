import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/escenario.dart';

void main() {
  testWidgets(
      'la espera sigue animada al tocar al dinosaurio y pasa a la ronda',
      (tester) async {
    Widget escena(Map<String, dynamic> fase) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              height: 300,
              child: Escenario(estado: fase, propio: 'local'),
            ),
          ),
        );

    await tester.pumpWidget(escena({'estado': 'espera'}));
    final mascota = find.bySemanticsLabel('Acariciar al dinosaurio');
    expect(mascota, findsOneWidget);
    await tester.tap(mascota.hitTestable());
    for (final segundo in [16, 65, 23, 17, 24, 83, 27]) {
      await tester.pump(Duration(seconds: segundo));
      expect(tester.takeException(), isNull);
    }
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(escena({'estado': 'cuenta', 'cuenta': 2.2}));
    expect(find.text('3'), findsOneWidget);
    expect(mascota, findsNothing);
    await tester.pumpWidget(escena({'estado': 'jugando'}));
    expect(find.text('3'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
