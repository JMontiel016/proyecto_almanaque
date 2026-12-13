import 'dart:math';

const segundosPorFase = 120.0;
const duracionCiclo = 2 * segundosPorFase;
const ubicacionesCharcos = [.31, .70];

bool esDeDia(double tiempo) => tiempo % duracionCiclo < segundosPorFase;

typedef EstadoClima = ({double lluvia, double nubes, double agua});
typedef _Chubasco = ({double inicio, double duracion, double fuerza});

class ClimaCinematica {
  ClimaCinematica(this.semilla);

  final int semilla;
  final _planes = <int, List<_Chubasco>>{};

  List<_Chubasco> _plan(int ciclo) {
    final existente = _planes[ciclo];
    if (existente != null) return existente;
    final azar = Random(semilla ^ (ciclo * 0x45D9F3B));
    final deNoche = azar.nextBool();
    _Chubasco chubasco(bool noche) => (
      inicio: ciclo * duracionCiclo + (noche ? segundosPorFase : 0) +
          12 + azar.nextDouble() * 76,
      duracion: 15 + azar.nextDouble() * 17,
      fuerza: .51 + azar.nextDouble() * .49,
    );
    final tormentas = [
      if (ciclo == 0 || azar.nextDouble() > .22) chubasco(deNoche),
      if (azar.nextDouble() < .32) chubasco(!deNoche),
    ];
    if (_planes.length >= 4) _planes.remove(_planes.keys.first);
    _planes[ciclo] = tormentas;
    return tormentas;
  }

  EstadoClima en(double tiempo) {
    final ciclo = tiempo ~/ duracionCiclo;
    var lluvia = 0.0;
    var nubes = 0.0;
    var agua = 0.0;
    for (var periodo = max(0, ciclo - 1); periodo <= ciclo; periodo++) {
      for (final tormenta in _plan(periodo)) {
        final edad = tiempo - tormenta.inicio;
        final hastaFin = tormenta.duracion - edad;
        final intensidad = min(edad / 2.4, hastaFin / 3.6).clamp(0.0, 1.0);
        lluvia = max(lluvia, intensidad * tormenta.fuerza);
        final cubierto = min((edad + 6) / 6, (hastaFin + 7) / 7).clamp(0.0, 1.0);
        nubes = max(nubes, cubierto * tormenta.fuerza);
        final acumulada = edad.clamp(0.0, tormenta.duracion) * tormenta.fuerza / 22;
        final evaporada = max(0.0, -hastaFin) / 82;
        agua = max(agua, (acumulada - evaporada).clamp(0.0, 1.0));
      }
    }
    return (lluvia: lluvia, nubes: nubes, agua: agua);
  }
}
