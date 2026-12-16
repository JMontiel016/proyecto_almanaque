import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/motor.dart';

void main() {
  test('Dino web permite saltar en los ocho niveles con cambios de velocidad',
      () {
    for (final orden in [-1.0, 0.0, 1.0]) {
      final m = Motor('dino', web: true);
      for (int i = 0; i < 9000 && !m.fin && m.avance < 170; i++) {
        final o = m.obstaculos.firstWhere((o) => o['mundo'] > m.distancia);
        final salto =
            m.altura == 0 && o['mundo'] - m.distancia < m.velocidad * .36;
        m.avanzar(1 / 60, orden, salto: salto);
      }
      expect(m.fin, false, reason: '${m.nivel}, ${m.distancia}, $orden');
      expect(m.nivel, 8);
    }
  });
  test('Ptero web llega al nivel 10 con controles discretos', () {
    final m = Motor('vuelo', web: true);
    for (int i = 0; i < 6000 && !m.fin && m.nivel < 10; i++) {
      final o = m.obstaculos
          .firstWhere((o) => o['mundo'] + o['ancho'] + 25 >= m.distancia);
      final d = (o['centro'] as num) - m.altura;
      m.avanzar(1 / 60, d.abs() < 5 ? 0 : d.sign.toDouble());
    }
    expect(m.fin, false, reason: '${m.avance}');
    expect(m.nivel, 10);
  });
  test('Viborita web no permite cruzar el cuerpo', () {
    final m = Motor('vibora', web: true)..cola = [125, 105, 106, 126, 146];
    m.paso();
    expect(m.fin, true);
  });
}
