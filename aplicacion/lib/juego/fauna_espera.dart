import 'dart:math';

import 'clima.dart';
export 'clima.dart' show duracionCiclo, esDeDia, segundosPorFase;

// La persecución del fondo y la reacción de la mascota usan el mismo reloj.
({double x, bool derecha, double avance})? rastroNocturno(double tiempo) {
  if (esDeDia(tiempo)) return null;
  final noche = tiempo % duracionCiclo - segundosPorFase;
  final vuelta = tiempo ~/ duracionCiclo;
  final inicio = 43 + ((vuelta * 17 + 3) % 27);
  final fase = (noche - inicio) / 7.5;
  if (fase < 0 || fase > 1) return null;
  final avance = fase * fase * (3 - 2 * fase);
  final derecha = vuelta.isEven;
  final x = -.28 + avance * 1.61;
  return (x: derecha ? x : 1 - x, derecha: derecha, avance: avance);
}

enum Indicio { huellas, charco, rana, rastro }

const ubicacionesHuellas = [.37, .57, .82];

enum _Accion {
  mirar,
  buscar,
  olfatear,
  beber,
  pasear,
  correr,
  mariposa,
  rugir,
  huir,
  esconderse,
  rascar
}

class FaunaEspera {
  FaunaEspera({Random? azar, ClimaCinematica? clima})
      : _azar = azar ?? Random(),
        clima = clima ?? ClimaCinematica(Random().nextInt(1 << 30));

  final Random _azar;
  final ClimaCinematica clima;
  EstadoClima ambiente = (lluvia: 0.0, nubes: 0.0, agua: 0.0);
  double vueloVisible = 1;
  double entradaRana = 1;
  double _ultimoTrago = double.negativeInfinity;
  bool _refugioPorLluvia = false;
  double tiempo = 0;
  double x = .15;
  double salto = 0;
  double boca = 0;
  double fasePatas = 0;
  double ritmo = 0;
  double olfateo = 0;
  double susto = 0;
  bool derecha = true;
  bool dormido = false;
  Point<double>? mariposa;
  ({Indicio clase, double x})? indicio;
  double ondas = 0;
  double brincoRana = 0;
  double rascado = 0;
  double escondido = 0;
  double? refugio;
  double _toque = double.negativeInfinity;

  double get coletazo {
    final demora = tiempo - _toque;
    return demora < 1.3 ? sin(demora * 19) * (1 - demora / 1.3) : 0;
  }

  double _horaRana = double.negativeInfinity;
  double _haciaRana = 1;
  double get sentidoRana => _haciaRana;
  double get ranaVisible =>
      1 - ((tiempo - _horaRana - .71) / .45).clamp(0.0, 1.0);
  bool _primerPaseo = true;
  bool _primerRascado = true;
  bool _mirarAtras = false;
  bool _mordida = false;
  Indicio? _ultimoIndicio;

  double _despiertoDesde = 0;
  double _impulso = -10;
  double _siguienteSalto = 0;
  double _velocidad = 0;
  double _meta = .15;
  double _inicioAccion = 0;
  double _finAccion = 1.65;
  double _huidaHasta = 0;
  int _nocheReaccionada = -1;
  _Accion _accion = _Accion.mirar;
  int _dia = -1;
  bool _entradaIzquierda = true;
  double _variacionAltura = 0;
  double _variacionCurva = 0;

  double get _pulsoMirada {
    if (_accion != _Accion.mirar || dormido) return 0;
    final avance = ((tiempo - _inicioAccion) / (_finAccion - _inicioAccion))
        .clamp(0.0, 1.0);
    return sin(pi * avance);
  }

  double get mirandoAlFrente => _mirarAtras ? 0 : _pulsoMirada;
  double get mirandoAtras => _mirarAtras ? _pulsoMirada : 0;

  bool get parpadeo => (tiempo + .7) % 4.6 < .105;

  void despertar() {
    dormido = false;
    _despiertoDesde = _toque = tiempo;
    refugio = null;
    _refugioPorLluvia = false;
    escondido = 0;
    rascado = 0;
    _mirarAtras = false;
    indicio = null;
    _empezar(_Accion.mirar, 1.65);
  }

  void _empezar(_Accion accion, double duracion) {
    _accion = accion;
    _inicioAccion = tiempo;
    _finAccion = tiempo + duracion;
  }

  void _investigar(Indicio clase, double lugar) {
    _ultimoIndicio = clase;
    indicio = (clase: clase, x: lugar);
    _horaRana = double.negativeInfinity;
    entradaRana = clase == Indicio.rana ? 0 : 1;
    _meta = lugar + (lugar > x ? -.112 : .112);
    _empezar(_Accion.buscar, 5);
  }

  void _elegirAccion() {
    indicio = null;
    if (_primerPaseo) {
      _primerPaseo = false;
      _investigar(Indicio.huellas, ubicacionesHuellas.first);
      return;
    }
    if (ambiente.lluvia > .72 && tiempo - _despiertoDesde > 3) {
      _refugioPorLluvia = true;
      refugio = x <= .5 ? .135 : .865;
      _meta = refugio!;
      _empezar(_Accion.huir, 2.6);
      return;
    }
    final gusto = _azar.nextDouble();
    final hayAgua = ambiente.agua > .24 && tiempo - _ultimoTrago > 28;
    if (hayAgua && ambiente.lluvia < .52 && gusto < .42) {
      final charco = x < .5 ? ubicacionesCharcos.first : ubicacionesCharcos.last;
      _investigar(Indicio.charco, charco);
    } else if (gusto < .22) {
      _mirarAtras = _azar.nextBool();
      _empezar(_Accion.mirar, 1.5 + _azar.nextDouble());
    } else if (gusto < .30) {
      _empezar(_Accion.rascar, 1.8);
    } else if (gusto < .69) {
      final clase = _ultimoIndicio == Indicio.huellas ||
          _ultimoIndicio != Indicio.rana && _azar.nextBool() ? Indicio.rana : Indicio.huellas;
      final centro = clase == Indicio.huellas
          ? ubicacionesHuellas.where((marca) => (marca - x).abs() > .12).first
          : (x < .5 ? .70 : .28) + (_azar.nextDouble() - .5) * .13;
      _investigar(clase, centro);
    } else if (gusto < .85 && esDeDia(tiempo) && mariposa != null && vueloVisible > .45) {
      _empezar(_Accion.mariposa, 2.4 + _azar.nextDouble() * 4);
    } else {
      _meta = x < .5 ? .73 : .24;
      final veloz = gusto > .94;
      _empezar(veloz ? _Accion.correr : _Accion.pasear, veloz ? 2.5 : 4.0);
    }
  }

  void _terminarInspeccion() {
    final pista = indicio;
    if (pista?.clase != Indicio.rana) {
      indicio = null;
      if (_primerRascado) {
        _primerRascado = false;
        _empezar(_Accion.rascar, 1.9);
      } else {
        _mirarAtras = _azar.nextBool();
        _empezar(_Accion.mirar, 1.2);
      }
      return;
    }
    _horaRana = tiempo;
    _haciaRana = pista!.x > x ? 1 : -1;
    _meta = (pista.x + _haciaRana * .23).clamp(.08, .92);
    _impulso = tiempo;
    _mordida = false;
    _empezar(_Accion.correr, 1.2);
  }

  void actualizar(double hasta) {
    while (tiempo < hasta) {
      final dt = min(.045, hasta - tiempo);
      // En un cuadro pequeño el resto puede ser inferior a la precisión del reloj.
      final siguiente = tiempo + dt;
      if (siguiente == tiempo) break;
      tiempo = siguiente;
      ambiente = clima.en(tiempo);
      _volar();
      _actuar(dt);
    }
  }

  double _envolver(double posicion) => (posicion + .17) % 1.34 - .17;

  void _volar() {
    if (!esDeDia(tiempo)) {
      vueloVisible = 0;
      mariposa = null;
      return;
    }
    final dia = tiempo ~/ duracionCiclo;
    if (_dia != dia) {
      _dia = dia;
      _entradaIzquierda = _azar.nextBool();
      _variacionAltura = (_azar.nextDouble() - .5) * .12;
      _variacionCurva = _azar.nextDouble() * 2 * pi;
    }
    const trayecto = [
      (0.0, -.12, .52),
      (8.0, .24, .31),
      (18.0, .38, .34),
      (33.0, -.12, .43),
      (43.0, .17, .34),
      (57.0, .49, .29),
      (72.0, .80, .39),
      (86.0, 1.11, .48),
      (98.0, .75, .45),
      (110.0, .96, .69),
      (120.0, 1.13, .97),
    ];
    final segundo = tiempo % duracionCiclo;
    final destino = trayecto.indexWhere((punto) => punto.$1 > segundo);
    final (inicio, x1, y1) = trayecto[destino - 1];
    final (fin, x2, y2) = trayecto[destino];
    final fase = (segundo - inicio) / (fin - inicio);
    final giro = fase * fase * (3 - 2 * fase);
    final horizontal = x1 +
        (x2 - x1) * giro +
        .028 * sin(pi * fase) * sin(segundo * 1.35 + _variacionCurva);
    final cobertura = ((ambiente.lluvia - .34) / .38).clamp(0.0, 1.0);
    vueloVisible = 1 - cobertura;
    mariposa = Point(
      (_entradaIzquierda ? horizontal : 1 - horizontal) * (1 - cobertura * .22),
      y1 +
          (y2 - y1) * giro +
          _variacionAltura +
          .055 * sin(segundo * 2.7 + _variacionCurva) - cobertura * .19,
    );
  }

  void _actuar(double dt) {
    final aire = (tiempo - _impulso) / .64;
    final aireToque = (tiempo - _toque) / .57;
    final saltoToque =
        aireToque >= 0 && aireToque <= 1 ? .75 * sin(pi * aireToque) : 0.0;
    salto = max(saltoToque, aire >= 0 && aire <= 1 ? 4 * aire * (1 - aire) : 0);
    boca = _mordida && esDeDia(tiempo)
        ? (1 - ((aire - .55) / .32).abs()).clamp(0.0, 1.0)
        : 0;
    if (dormido) return;

    final peligro = rastroNocturno(tiempo);
    final vuelta = tiempo ~/ duracionCiclo;
    if (peligro != null &&
        _nocheReaccionada != vuelta &&
        peligro.x > 0 &&
        peligro.x < 1 &&
        (peligro.x - x).abs() < .23) {
      _nocheReaccionada = vuelta;
      _refugioPorLluvia = false;
      indicio = null;
      derecha = peligro.x > x;
      refugio = x < peligro.x ? .135 : .865;
      _meta = refugio!;
      _huidaHasta = tiempo + 3.1;
      _empezar(_Accion.rugir, .52);
    }

    if (_accion == _Accion.buscar && (x - _meta).abs() < .018) {
      derecha = indicio!.x > x;
      final charco = indicio!.clase == Indicio.charco;
      if (charco) _ultimoTrago = tiempo;
      _empezar(charco ? _Accion.beber : _Accion.olfatear, charco ? 2.65 : 2.2);
    }

    if (_accion == _Accion.huir && (x - _meta).abs() < .030) {
      _empezar(_Accion.esconderse, 4.4);
    }

    if (_accion == _Accion.esconderse && _refugioPorLluvia && ambiente.lluvia > .49) {
      _finAccion = max(_finAccion, tiempo + .85);
    }
    if (tiempo >= _finAccion) {
      if (_accion == _Accion.rugir && tiempo < _huidaHasta) {
        _empezar(_Accion.huir, _huidaHasta - tiempo);
      } else if (_accion == _Accion.huir) {
        _empezar(_Accion.esconderse, 3.4);
      } else if (_accion == _Accion.esconderse) {
        refugio = null;
        _refugioPorLluvia = false;
        _mirarAtras = true;
        _empezar(_Accion.mirar, 1.5);
      } else if (_accion == _Accion.correr && indicio?.clase == Indicio.rana) {
        // Al perderla entre las plantas examina el lugar donde cayó.
        derecha = sentidoRana > 0;
        indicio = (clase: Indicio.rastro, x: (x + sentidoRana * .108).clamp(.06, .94));
        _empezar(_Accion.olfatear, 1.35);
      } else if (_accion == _Accion.olfatear || _accion == _Accion.beber) {
        _terminarInspeccion();
      } else {
        _elegirAccion();
      }
    }

    var velocidadDeseada = 0.0;
    susto = 0;
    olfateo = ondas = rascado = escondido = 0;
    if (_accion == _Accion.buscar && indicio?.clase == Indicio.rana) {
      entradaRana = ((tiempo - _inicioAccion) / .95).clamp(0.0, 1.0);
    }
    brincoRana = ((tiempo - _horaRana) / .72).clamp(0.0, 1.0);
    final cansado = tiempo - _despiertoDesde >= 173;
    if (_accion == _Accion.esconderse) {
      escondido =
          min((tiempo - _inicioAccion) / .38, (_finAccion - tiempo) / .65)
              .clamp(0.0, 1.0);
    } else if (_accion == _Accion.rascar && !cansado) {
      final fase = tiempo - _inicioAccion;
      rascado = min(fase / .30, (_finAccion - tiempo) / .32).clamp(0.0, 1.0) *
          (.79 + .21 * sin(fase * 23));
    } else if (_accion == _Accion.rugir) {
      susto = sin(pi * ((tiempo - _inicioAccion) / .52).clamp(0.0, 1.0));
      boca = max(boca, susto);
    } else if ((_accion == _Accion.olfatear || _accion == _Accion.beber) &&
        !cansado) {
      final transcurrido = tiempo - _inicioAccion;
      final restante = _finAccion - tiempo;
      olfateo = min(transcurrido / .42, restante / .38).clamp(0.0, 1.0) *
          (.93 + .07 * sin(tiempo * 11));
      if (_accion == _Accion.beber && olfateo > .75) {
        ondas = .15 + (transcurrido * 1.45) % .85;
      }
    } else if (_accion == _Accion.huir ||
        !cansado &&
            (_accion == _Accion.buscar ||
                _accion == _Accion.pasear ||
                _accion == _Accion.correr)) {
      final distancia = _meta - x;
      final maximo = switch (_accion) {
        _Accion.huir => .54,
        _Accion.correr => .38,
        _Accion.buscar => .24,
        _ => .18,
      };
      velocidadDeseada = (distancia * 3).clamp(-maximo, maximo);
    } else if (!cansado && _accion == _Accion.mariposa && esDeDia(tiempo)) {
      final insecto = mariposa;
      if (insecto != null && insecto.y < .66 && vueloVisible > .4) {
        final distancia = _envolver(insecto.x - x + .5) - .5;
        final objetivo = distancia.sign * max(0.0, distancia.abs() - .085);
        velocidadDeseada = (objetivo * 4).clamp(-.32, .32);
        if (distancia.abs() < .14 &&
            insecto.y < .44 &&
            tiempo >= _siguienteSalto) {
          _impulso = tiempo;
          _mordida = true;
          _siguienteSalto = tiempo + 1.4 + _azar.nextDouble() * 2;
        }
      }
    }

    _velocidad += (velocidadDeseada - _velocidad) * min(1.0, dt * 8);
    if (_velocidad.abs() > .027) derecha = _velocidad > 0;
    x = _envolver(x + _velocidad * dt);
    fasePatas += _velocidad.abs() * dt * 73;
    ritmo = min(1.0, _velocidad.abs() / .33);

    if (cansado &&
        salto == 0 &&
        _velocidad.abs() < .018 &&
        tiempo > _huidaHasta &&
        _accion != _Accion.esconderse) {
      if (x < .04 || x > .96) x = x.clamp(.07, .93);
      dormido = true;
      indicio = null;
      ritmo = susto = boca = olfateo = 0;
    }
  }
}
