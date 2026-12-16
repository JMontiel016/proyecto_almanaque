import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kinex32/pantallas/inicio.dart';

void main() {
  testWidgets('Tablas de competencia con nivel y presencia independientes',
      (t) async {
    SharedPreferences.setMockInitialValues({'nombre': 'Ada'});
    await http.runWithClient(() async {
      await t.pumpWidget(const MaterialApp(home: Inicio(animar: false)));
      await t.pumpAndSettle();
      expect(find.text('Cómo conectarte'), findsNothing);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Leo'), findsOneWidget);
      expect(find.text('Nv. 4 · 60 m'), findsOneWidget);
      await t.ensureVisible(find.text('Web'));
      await t.tap(find.text('Web'));
      await t.pumpAndSettle();
      expect(find.text('Ana'), findsNothing);
      expect(find.text('Sol'), findsOneWidget);
      expect(find.text('Leo'), findsNothing);
      await t.ensureVisible(find.text('Acerca de'));
      await t.tap(find.text('Acerca de'));
      await t.pumpAndSettle();
      expect(find.text('Acerca de Kinex32'), findsOneWidget);
      expect(find.text('01  Wi-Fi'), findsNothing);
      await t.ensureVisible(find.text('Códigos QR'));
      await t.pumpAndSettle();
      await t.tap(find.text('Códigos QR'));
      await t.pumpAndSettle();
      expect(find.text('01  Wi-Fi'), findsOneWidget);
      expect(find.text('02  Jugar en la web'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
        () => MockClient((r) async {
              final app = jsonDecode(r.body)['ver'] == 'app';
              return http.Response.bytes(
                  utf8.encode(jsonEncode({
                    'juego': 'Kinex32',
                    'marcas': [
                      {
                        'nombre': app ? 'Ana' : 'Sol',
                        'puntos': 600,
                        'nivel': 4,
                        'avance': 60
                      }
                    ],
                    'vivos': app
                        ? [
                            {
                              'nombre': 'Leo',
                              'estado': 'jugando',
                              'modo': 'dino',
                              'puntos': 112,
                              'nivel': 1,
                              'avance': 10
                            }
                          ]
                        : []
                  })),
                  200);
            }));
  });
}
