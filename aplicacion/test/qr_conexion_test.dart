import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kinex32/pantallas/inicio.dart';
import 'package:kinex32/pantallas/partida.dart';

void main() {
  for (final codigo in [
    'HTTP://192.168.4.1/',
    'WIFI:T:WPA;S:Kinex32;P:jugar321;;'
  ]) {
    for (final exito in [true, false]) {
      testWidgets(
          'Escaneo $codigo con nombre guardado y servidor disponible $exito',
          (tester) async {
        const base = 'http://192.168.4.1';
        const anterior = 'http://192.168.100.1:8011';
        SharedPreferences.setMockInitialValues(
            {'nombre': 'Prueba', 'servidor': anterior});
        var salud = 0;
        await http.runWithClient(() async {
          await tester
              .pumpWidget(const MaterialApp(home: Inicio(animar: false)));
          await tester.pumpAndSettle();
          await tester.tap(find.text('VIBORITA').first);
          await tester.pumpAndSettle();
          final lector = find.byTooltip('Conectar al servidor por QR').first;
          await tester.ensureVisible(lector);
          await tester.tap(lector);
          final nav = tester.state<NavigatorState>(find.byType(Navigator));
          nav.pop(codigo);
          await tester.pumpAndSettle();
          expect(salud, 3);
          expect(find.byType(Partida), findsNothing);
          expect(find.text('Jugar · Viborita'), findsOneWidget);
          expect(
              find.textContaining(exito ? 'Conectado a' : 'Conectate al Wi-Fi'),
              findsOneWidget);
          expect((await SharedPreferences.getInstance()).getString('servidor'),
              anterior);
          await tester.pumpWidget(const SizedBox());
        },
            () => MockClient((r) async {
                  if (r.url.toString().startsWith('$base/sala/app/')) {
                    salud++;
                    return http.Response(
                        '{"juego":"Kinex32","version":"0.6.0"}',
                        exito ? 200 : 503);
                  }
                  return http.Response('{}', 503);
                }));
      });
    }
  }
}
