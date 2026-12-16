import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/motor.dart';
import 'package:kinex32/servicios/local.dart';
import 'package:kinex32/servicios/postura.dart';

Map<int, Offset> gesto(double x, double y, {bool cerrado = false}) => {
      for (final i in [0, 5, 9, 13, 17]) i: Offset(x, y),
      for (final i in [4, 8, 12, 16, 20]) i: Offset(x, cerrado ? y : y - .14),
    };

void main() {
  for (final modo in ['vibora', 'vuelo']) {
    test('$modo responde a la primera muestra con dedos abiertos o cerrados',
        () {
      final p = Postura(modo);
      for (final cerrado in [false, true]) {
        p.procesar(gesto(.5, .5, cerrado: cerrado), .75);
        expect(p.orden, 0);
        p.procesar(gesto(.5, .43, cerrado: cerrado), .75);
        expect(p.orden, greaterThan(0));
        p.procesar(gesto(.5, .57, cerrado: cerrado), .75);
        expect(p.orden, lessThan(0));
        p.procesar({}, .75);
        expect(p.listo, false);
        expect(p.orden, 0);
      }
    });
    test('$modo pausa al perder la mano y descarta datos viejos', () {
      final l = Local()
        ..modo = modo
        ..postura = Postura(modo)
        ..ultimaPose = 100;
      l.postura.procesar(gesto(.5, .5), .75);
      expect(l.sinSeguimiento(120), false);
      expect(l.sinSeguimiento(301), true);
      l.postura.procesar({}, .75);
      expect(l.sinSeguimiento(130), true);
    });
  }
  test('Viborita gira en 5 cuadros a 60 Hz sin acelerar en línea recta', () {
    final m = Motor('vibora')..muros.clear();
    m.avanzar(.1, 0);
    expect(m.cola.first, 125);
    m.girar(2);
    m.avanzar(1 / 60, 0);
    expect(m.rumbo, 2);
    m.girar(-1);
    for (int i = 0; i < 5; i++) {
      m.avanzar(1 / 60, 0);
    }
    expect(m.rumbo, -1);
    final celda = m.cola.first;
    m.avanzar(.25, 0);
    expect(m.cola.first, celda);
  });
  test('Ptero cambia de sentido y se detiene en el primer cuadro', () {
    final m = Motor('vuelo');
    m.avanzar(1 / 60, 1);
    expect(m.altura, greaterThan(150));
    final arriba = m.altura;
    m.avanzar(1 / 60, -1);
    expect(m.altura, lessThan(arriba));
    m.avanzar(1 / 60, 0);
    expect(m.impulso, 0);
  });
}
