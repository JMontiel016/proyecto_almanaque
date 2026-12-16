import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/juego/clima.dart';

void main() {
  test('el suelo empieza seco, acumula agua y se seca después de la lluvia', () {
    var comprobado = false;
    for (var semilla = 0; semilla < 12 && !comprobado; semilla++) {
      final clima = ClimaCinematica(semilla);
      expect(clima.en(0).agua, 0);
      final tiempos = List<int>.generate(240, (t) => t);
      final despues = tiempos.firstWhere(
        (t) => clima.en(t.toDouble()).lluvia == 0 && clima.en(t.toDouble()).agua > .32,
        orElse: () => -1,
      );
      if (despues < 0) continue;
      final quedanCharcos = clima.en(despues.toDouble()).agua;
      final evaporado = clima.en(despues + 16.0).agua;
      if (evaporado >= quedanCharcos) continue;
      expect(clima.en(despues - 9.0).lluvia, greaterThan(0));
      expect(evaporado, greaterThan(0));
      comprobado = true;
    }
    expect(comprobado, isTrue);
  });

  test('puede llover de día y de noche, con tramos secos y horas diferentes', () {
    var lluviaDeDia = false;
    var lluviaDeNoche = false;
    final comienzos = <int>{};
    for (var semilla = 0; semilla < 12; semilla++) {
      final clima = ClimaCinematica(semilla);
      var seco = true;
      for (var t = 0; t < 600; t++) {
        final llueve = clima.en(t.toDouble()).lluvia > .1;
        if (llueve && seco) comienzos.add(t % 240);
        if (llueve) {
          lluviaDeDia |= esDeDia(t.toDouble());
          lluviaDeNoche |= !esDeDia(t.toDouble());
        }
        seco = !llueve;
      }
    }
    expect(lluviaDeDia, isTrue);
    expect(lluviaDeNoche, isTrue);
    expect(comienzos.length, greaterThan(10));
  });
}
