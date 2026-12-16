import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/fauna_espera.dart';
import 'package:kinex32/juego/clima.dart' show ClimaCinematica, EstadoClima;

class _TiempoSeco extends ClimaCinematica {
  _TiempoSeco() : super(0);
  @override
  EstadoClima en(double tiempo) => (lluvia: 0, nubes: 0, agua: 0);
}

void main() {
  test('explora de día y a veces salta con la boca abierta', () {
    var saltoConBocaAbierta = false;
    var corrioPorLaPista = false;
    for (var semilla = 0; semilla < 8; semilla++) {
      final fauna = FaunaEspera(azar: Random(semilla), clima: _TiempoSeco());
      for (var cuadro = 1; cuadro <= 3600; cuadro++) {
        fauna.actualizar(cuadro / 30);
        saltoConBocaAbierta |= fauna.salto > .45 && fauna.boca > .5;
        corrioPorLaPista |= fauna.x > .65;
      }
    }
    expect(saltoConBocaAbierta, isTrue);
    expect(corrioPorLaPista, isTrue);
  });

  test('se acerca a las huellas y olfatea antes de seguir explorando', () {
    final fauna = FaunaEspera(azar: Random(2), clima: _TiempoSeco());
    fauna.actualizar(2.0);
    expect(fauna.indicio?.clase, Indicio.huellas);
    expect(fauna.x, greaterThan(.15));
    fauna.actualizar(3.25);
    expect(fauna.indicio?.clase, Indicio.huellas);
    expect(fauna.olfateo, greaterThan(.70));
    expect(fauna.ritmo, lessThan(.15));
    fauna.actualizar(6.1);
    expect(fauna.olfateo, lessThan(.1));
  });

  test('bebe solo si quedó agua de una lluvia previa', () {
    var bebio = false;
    for (var semilla = 0; semilla < 8; semilla++) {
      final fauna = FaunaEspera(azar: Random(semilla), clima: ClimaCinematica(semilla));
      for (var cuadro = 1; cuadro <= 4050; cuadro++) {
        fauna.actualizar(cuadro / 25);
        if (fauna.ondas > 0) {
          bebio = true;
          expect(fauna.indicio?.clase, Indicio.charco);
          expect(fauna.ambiente.agua, greaterThan(.1));
        }
      }
    }
    expect(bebio, isTrue);
  });

  test('sin lluvia nunca va a beber; puede mirar atrás y seguir una rana', () {
    var saltoRana = false;
    var giroDeCabeza = false;
    for (var semilla = 0; semilla < 5; semilla++) {
      final fauna = FaunaEspera(azar: Random(semilla), clima: _TiempoSeco());
      for (var cuadro = 1; cuadro <= 1500; cuadro++) {
        fauna.actualizar(cuadro / 25);
        expect(fauna.indicio?.clase, isNot(Indicio.charco));
        saltoRana |= fauna.indicio?.clase == Indicio.rana &&
            fauna.brincoRana > .1 && fauna.brincoRana < .9;
        giroDeCabeza |= fauna.mirandoAtras > .8;
      }
    }
    expect(saltoRana, isTrue);
    expect(giroDeCabeza, isTrue);
  });

  test('un toque despierta al dinosaurio y anima salto y cola incluso de noche',
      () {
    final fauna = FaunaEspera(azar: Random(1), clima: _TiempoSeco())..actualizar(192);
    expect(fauna.dormido, isTrue);
    fauna.despertar();
    fauna.actualizar(192.135);
    expect(fauna.dormido, isFalse);
    expect(fauna.salto, greaterThan(.5));
    expect(fauna.coletazo.abs(), greaterThan(.08));
    expect(fauna.boca, 0);
    fauna.actualizar(192.8);
    expect(fauna.salto, 0);
  });

  test('puede rascarse y la amenaza lo lleva a un helecho', () {
    final fauna = FaunaEspera(azar: Random(11), clima: _TiempoSeco());
    var seRasco = false;
    var llegoAlRefugio = false;
    for (var cuadro = 1; cuadro <= 187 * 30; cuadro++) {
      fauna.actualizar(cuadro / 30);
      seRasco |= fauna.rascado > .5;
      if (fauna.refugio case final refugio? when fauna.escondido > .8) {
        llegoAlRefugio |= (fauna.x - refugio).abs() < .045;
      }
    }
    expect(seRasco, isTrue);
    expect(llegoAlRefugio, isTrue);
  });

  test('primero regresa por donde entró y luego cruza y se eleva', () {
    final fauna = FaunaEspera(azar: Random(5), clima: _TiempoSeco())..actualizar(18);
    final primeraPasada = fauna.mariposa!;
    fauna.actualizar(33);
    final regreso = fauna.mariposa!;
    fauna.actualizar(86);
    final ladoOpuesto = fauna.mariposa!;
    expect((primeraPasada.x - regreso.x).abs(), greaterThan(.3));
    expect((ladoOpuesto.x - regreso.x).abs(), greaterThan(1));
    fauna.actualizar(119);
    expect(fauna.mariposa!.y, greaterThan(.83));
    fauna.actualizar(121);
    expect(fauna.mariposa, isNull);
  });

  test('el sueño persiste y de noche no aparece la mariposa', () {
    final fauna = FaunaEspera(azar: Random(7), clima: _TiempoSeco())..actualizar(191);
    expect(fauna.dormido, isTrue);
    final posicion = fauna.x;
    final posicionesDeMariposa = <Point<double>>{};
    for (var segundo = 192; segundo <= 275; segundo++) {
      fauna.actualizar(segundo.toDouble());
      if (fauna.mariposa case final insecto?) posicionesDeMariposa.add(insecto);
      expect(fauna.dormido, isTrue);
      expect(fauna.x, posicion);
      expect(fauna.boca, 0);
    }
    expect(posicionesDeMariposa.length, greaterThan(30));

    fauna.actualizar(365);
    expect(fauna.mariposa, isNull);
    fauna.despertar();
    expect(fauna.dormido, isFalse);
    fauna.actualizar(370);
    expect(fauna.dormido, isFalse);
    expect(fauna.salto, 0);
    expect(fauna.boca, 0);
  });

  test(
      'ignora la mariposa durante parte de la espera y reacciona a una amenaza',
      () {
    final fauna = FaunaEspera(azar: Random(11), clima: _TiempoSeco());
    var pausaConMariposa = false;
    var rugido = false;
    var huyo = false;
    for (var cuadro = 1; cuadro <= 174 * 30; cuadro++) {
      final t = cuadro / 30;
      fauna.actualizar(t);
      if (fauna.mariposa != null && fauna.ritmo < .04 && fauna.salto == 0) {
        pausaConMariposa = true;
      }
      rugido |= fauna.susto > .55;
      huyo |= t > 166 && rugido && fauna.ritmo > .75;
    }
    expect(pausaConMariposa, isTrue);
    expect(rugido, isTrue);
    expect(huyo, isTrue);
  });
}
