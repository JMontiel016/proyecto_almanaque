import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/servicios/local.dart';
import 'package:kinex32/servicios/postura.dart';
import 'package:kinex32/juego/motor.dart';

void main() {
  test(
      'La partida se congela al vencer la conexión y descarta el salto pendiente',
      () {
    final l = Local()
      ..modo = 'dino'
      ..nombre = 'Prueba'
      ..motor = Motor('dino')
      ..postura = Postura('dino')
      ..conectado = true
      ..fase = 'jugando'
      ..salto = true
      ..ultimaPose = 0
      ..contacto = -5000;
    l.pulso(const Duration(milliseconds: 30));
    expect(l.pausa, true);
    expect(l.conectado, false);
    expect(l.salto, false);
    expect(l.motor.tiempo, 0);
    l.accion('iniciar');
    expect(l.fase, 'jugando');
  });
  test('Dino exige despegar ambos pies y no repite un salto en el aire', () {
    final pose = Postura('dino');
    void mover(double dy, double pie) => pose.procesar({
          11: const Offset(.3, .2),
          12: const Offset(.7, .2),
          23: Offset(.4, .5 - dy),
          24: Offset(.6, .5 - dy),
          27: Offset(.4, .9 - dy),
          28: Offset(.6, .9 - pie)
        }, .6);
    for (int i = 0; i < 11; i++) {
      mover(0, 0);
    }
    mover(.06, 0);
    expect(pose.salto, false);
    mover(.06, .06);
    expect(pose.salto, true);
    mover(.07, .06);
    expect(pose.salto, false);
    mover(0, 0);
    mover(.06, .06);
    expect(pose.salto, true);
  });
  test('Ptero alcanza el último nivel con correcciones progresivas', () {
    final m = Motor('vuelo');
    for (int i = 0; i < 6000 && !m.fin && m.nivel < 10; i++) {
      final proxima = m.obstaculos
          .firstWhere((o) => o['mundo'] + o['ancho'] + 25 >= m.distancia);
      final delta = (proxima['centro'] as num) - m.altura;
      m.avanzar(1 / 60, (delta / 45).clamp(-1.0, 1.0));
    }
    expect(m.fin, false);
    expect(m.nivel, 10);
  });
}
