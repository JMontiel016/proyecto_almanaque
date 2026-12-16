import 'package:flutter_test/flutter_test.dart';
import 'package:kinex32/pantallas/ranking.dart';

void main() {
  test('Global, sin duplicar intentos, y posición individual', () {
    Map marca(String nombre, String modo, int puntos) =>
        {'nombre': nombre, 'modo': modo, 'puntos': puntos, 'segundos': 1};
    final tabla = clasificar([
      marca('Ana', 'vuelo', 90),
      marca('ANA', 'vuelo', 60),
      marca('Luis', 'vuelo', 100),
      marca('Ana', 'vibora', 20)
    ]);
    expect(tabla['global']!.first['puntos'], 110);
    expect(tabla['global']!.first['marcas']['vuelo']['puesto'], 2);
    expect(tabla['vuelo']!.first['nombre'], 'Luis');
    expect(tabla['global']!.first['marcas']['vibora']['puesto'], 1);
  });
}
