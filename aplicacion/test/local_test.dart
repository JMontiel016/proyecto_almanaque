import 'package:kinex32/pantallas/inicio.dart';
import 'dart:collection';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/motor.dart';
import 'package:kinex32/servicios/postura.dart';

// Busca una secuencia de giros teniendo en cuenta el largo y la cola móvil.
List<int> camino(Motor motor) {
  final fila = Queue<(List<int>, List<int>)>()..add((motor.cola, []));
  final vistos = <String>{};
  while (fila.isNotEmpty) {
    final (cola, ordenes) = fila.removeFirst();
    final pos = cola.first;
    if (pos == motor.fruta) return ordenes;
    if (!vistos.add(cola.join(','))) continue;
    for (final giro in [1, -1, 2, -2]) {
      final next = giro.abs() == 1
          ? pos ~/ 20 * 20 + (pos % 20 + giro) % 20
          : pos - giro * 10;
      if (next < 0 ||
          next >= 260 ||
          motor.muros.contains(next) ||
          cola.take(cola.length - 1).contains(next)) {
        continue;
      }
      fila.add(([next, ...cola.take(cola.length - 1)], [...ordenes, giro]));
    }
  }
  throw StateError('Nivel ${motor.nivel}: fruta inaccesible');
}

void main() {
  test('QR acepta servidores LAN y excluye instaladores', () {
    expect(
        servidorDeQR('HTTP://192.168.4.250:8011'), 'http://192.168.4.250:8011');
    expect(servidorDeQR('http://192.168.100.154:8011/'),
        'http://192.168.100.154:8011');
    expect(servidorDeQR('http://192.168.4.250:8011/Kinex32.apk'), isNull);
    expect(servidorDeQR('http://example.org:8011'), isNull);
  });
  test('Los cuatro bordes están libres en los 100 mapas', () {
    for (int n = 1; n <= 100; n++) {
      final m = Motor('vibora', nivel: n);
      for (final (inicio, rumbo, fin) in [
        (0, -1, 19),
        (19, 1, 0),
        (0, 2, 240),
        (240, -2, 0)
      ]) {
        m.cola = [inicio, 103, 104];
        m.rumbo = rumbo;
        m.paso();
        expect(m.fin, isFalse);
        expect(m.cola.first, fin);
      }
      expect(
          m.muros.any((b) => b < 20 || b >= 240 || b % 20 == 0 || b % 20 == 19),
          isFalse);
      m.cola = [m.muros.first - 1];
      m.rumbo = 1;
      m.paso();
      expect(m.fin, isTrue);
      expect(m.intervalo, greaterThanOrEqualTo(.29));
    }
  });
  for (final web in [false, true]) {
    test(
        '100 niveles completos, una ruta real para las 300 manzanas · web $web',
        () {
      final m = Motor('vibora', web: web);
      for (int i = 0; i < 300; i++) {
        expect(m.muros.length, greaterThanOrEqualTo(19));
        for (final giro in camino(m)) {
          m.girar(giro);
          m.paso();
        }
        expect(m.avance, i + 1);
      }
      expect(m.puntos, 3000);
      expect(m.completo, isTrue);
    });
  }
  test('Cruzar ambos laterales y bloquear el giro inverso', () {
    final m = Motor('vibora');
    m.cola = [139, 138, 137];
    m.girar(-1);
    m.paso();
    expect(m.cola.first, 120);
    m.cola = [120, 121, 122];
    m.rumbo = -1;
    m.paso();
    expect(m.cola.first, 139);
  });
  test('Ptero detecta la palma sin cara ni hombros', () {
    final p = Postura('vuelo');
    final marco = <int, Offset>{};
    for (final y in [.15, .5, .75]) {
      for (int i = 0; i < 4; i++) {
        p.procesar({
          for (final k in [0, 5, 9, 13, 17]) k: Offset(.5, y)
        }, .75);
      }
      expect(p.orden.sign, (.5 - y).sign);
    }
    p.procesar(marco, .75);
    expect(p.listo, isFalse);
    expect(p.orden, 0);
  });
  test('Cuatro direcciones con una mano', () {
    final p = Postura('vibora');
    for (final e in {
      1: const Offset(.85, .4),
      -1: const Offset(.15, .4),
      2: const Offset(.5, .12),
      -2: const Offset(.5, .7)
    }.entries) {
      for (int i = 0; i < 4; i++) {
        p.procesar({
          for (final k in [0, 5, 9, 13, 17]) k: e.value
        }, .75);
      }
      expect(p.orden, e.key);
    }
  });
}
