import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/motor.dart';

void main() {
  test('Kinex32 salta más de un segundo y conserva el choque en suelo', () {
    final m = Motor('dino');
    double pico = 0;
    for (int i = 0; i < 66; i++) {
      m.avanzar(1 / 60, 0, salto: i == 0);
      if (m.altura > pico) pico = m.altura;
    }
    expect(pico, closeTo(166.67, .1));
    expect(m.altura, greaterThan(0));
    m.avanzar(1 / 60, 0);
    expect(m.altura, 0);
    for (int i = 0; i < 160 && !m.fin; i++) {
      m.avanzar(1 / 60, 0);
    }
    expect(m.fin, isTrue);
  });
  test('Kinex32 supera 12 rocas seguidas al trote y acelerando', () {
    for (final hz in [30, 60, 90]) {
      for (final orden in [0.0, 1.0]) {
        for (final margen in [.22, .45, .70]) {
          final m = Motor('dino');
          int saltos = 0;
          for (int i = 0; i < 55 * hz && saltos < 13 && !m.fin; i++) {
            final proxima =
                m.obstaculos.firstWhere((o) => o['mundo'] > m.distancia);
            final saltar = m.altura == 0 &&
                proxima['mundo'] - m.distancia <= m.velocidad * margen;
            if (saltar) saltos++;
            m.avanzar(1 / hz, orden, salto: saltar);
          }
          expect(m.fin, false, reason: '$hz Hz, orden $orden, margen $margen');
          expect(saltos, 13);
        }
      }
    }
  });
  test('Cada salida requiere desviar la trayectoria antes de la fruta', () {
    for (final web in [false, true]) {
      for (int n = 1; n <= 100; n++) {
        final m = Motor('vibora', nivel: n, web: web);
        for (int k = 0; k < 3; k++) {
          m.paso();
          expect(m.fin, false);
        }
        for (int k = 0; k < 6 && !m.fin; k++) {
          m.paso();
        }
        expect(m.fin, true);
        expect(m.avance, 0);
        for (final b in m.muros) {
          expect([b + 1, b - 1, b + 20, b - 20].any(m.muros.contains), true);
        }
      }
    }
  });
}
