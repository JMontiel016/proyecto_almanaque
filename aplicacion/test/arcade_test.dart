import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/escenario.dart';
import 'package:kinex32/pantallas/inicio.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Carrusel y accesos directos', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Inicio(animar: false)));
    await tester.pumpAndSettle();
    await tester.fling(
        find.byType(ClipRRect).first, const Offset(-220, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('PTERO'), findsNWidgets(2));
    await tester.tap(find.text('VIBORITA'));
    await tester.pumpAndSettle();
    expect(find.text('VIBORITA'), findsNWidgets(2));
  });
  for (final modo in ['vuelo', 'vibora']) {
    testWidgets('Espera y partida de $modo', (tester) async {
      for (final fase in ['espera', 'jugando']) {
        await tester.pumpWidget(MaterialApp(
            home: Escenario(propio: 'a', estado: {
          'modo': modo,
          'estado': fase,
          'tiempo_carrera': 1,
          'jugadores': [
            {
              'identificador': 'a',
              'altura': 150,
              'distancia': 140,
              'cola': [
                [5, 6],
                [4, 6]
              ],
              'fruta': [12, 6]
            }
          ],
          'obstaculos': [
            {'mundo': 780, 'centro': 150}
          ]
        })));
        if (fase == 'espera' && modo == 'vuelo') {
          await tester.tap(find.byType(Escenario));
        }
        await tester.pump(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull);
      }
    });
  }
}
