// Motor compartido por Local en Android y tool/web.dart en el navegador.
import 'dart:math';

import 'laberintos.dart';

Set<int> murosNivel(int nivel) => laberintos[nivel - 1].toSet();

class Motor {
  Motor(this.modo, {this.nivel = 1, this.web = false}) {
    prepararMapa();
  }
  final String modo;
  final bool web;
  int nivel, puntos = 0, avance = 0, rumbo = 1, comidas = 0;
  double distancia = 140,
      altura = 0,
      impulso = 0,
      velocidad = 0,
      tiempo = 0,
      fraccion = 0;
  bool fin = false, completo = false, agachado = false;
  List<int> cola = [], anterior = [], giros = [];
  Set<int> muros = {};
  int fruta = 0;
  List<int> get ruta => rutasNivel[nivel - 1];
  double get intervalo => web
      ? max(.205,
          .34 - .009 * min(10, nivel - 1) - .0006 * nivel - .008 * comidas)
      : max(.295,
          .445 - .0035 * min(25, nivel - 1) - .0007 * nivel - .007 * comidas);
  void prepararMapa() {
    if (modo == 'vuelo') altura = 150;
    if (modo != 'vibora') return;
    muros = murosNivel(nivel);
    cola = [125, 124, 123];
    anterior = cola;
    giros.clear();
    rumbo = 1;
    fraccion = 0;
    comidas = 0;
    fruta = ruta[0];
  }

  void girar(int orden) {
    final actual = giros.isEmpty ? rumbo : giros.last;
    if (orden == 0 || orden.abs() == actual.abs() || giros.length >= 2) return;
    giros.add(orden);
  }

  void paso() {
    if (giros.isNotEmpty) rumbo = giros.removeAt(0);
    final x = cola.first % 20, y = cola.first ~/ 20;
    final nuevo = rumbo.abs() == 1
        ? y * 20 + (x + rumbo) % 20
        : (cola.first - 10 * rumbo) % 260;
    if (muros.contains(nuevo) || cola.take(cola.length - 1).contains(nuevo)) {
      fin = true;
      return;
    }
    anterior = cola;
    cola = [nuevo, ...cola];
    if (nuevo != fruta) {
      cola.removeLast();
      return;
    }
    comidas++;
    avance++;
    puntos += 10;
    if (comidas == 3) {
      if (nivel == 100) {
        completo = fin = true;
        return;
      }
      nivel++;
      prepararMapa();
      return;
    }
    fruta = ruta[comidas];
  }

  List<Map<String, dynamic>> get obstaculos {
    if (modo == 'vibora') return [];
    final vuelo = modo == 'vuelo';
    final paso = vuelo ? (web ? 380 : 425) : (web ? 575 : 720);
    final inicio = max(0, ((distancia - 950) / paso).floor());
    return [
      for (var i = inicio; i < inicio + 5; i++)
        if (vuelo)
          {
            'mundo': 660 + i * paso,
            'ancho': i % 5 == 3 ? 66 : 40,
            'centro': 150 +
                sin(i * 2.12 + 1.2) * (web ? 60 : 53) +
                (i >= (web ? 4 : 6) && i.isEven
                    ? sin(tiempo * 1.65 + i) * 22
                    : 0),
            'radio':
                (web ? max(49, 68 - i ~/ 3 * 2) : max(57, 76 - i ~/ 3 * 2)) -
                    (i % 5 == 3 ? 5 + 5 * sin(tiempo * 2.4) : 0),
            'movil': i >= (web ? 4 : 6) && i.isEven,
            'compuerta': i % 5 == 3,
            'cristal': i % 5 == 1,
          }
        else
          {
            'mundo': 780 + i * paso + (i * 47) % 83,
            'alto': web ? [38, 55, 47, 66, 42][i % 5] : [34, 42, 50][i % 3],
            'ancho': web ? [34, 45, 65, 32][i % 4] : 28
          }
    ];
  }

  void avanzar(double dt, double orden, {bool salto = false}) {
    if (fin) return;
    tiempo += dt;
    if (modo == 'vibora') {
      // Un giro confirmado completa el tramo pendiente en hasta 75 ms.
      // En recta se mantiene el intervalo del nivel.
      if (giros.isNotEmpty && identical(anterior, cola)) {
        fraccion = 0;
        paso();
        return;
      }
      final duracion = giros.isEmpty ? intervalo : .075;
      fraccion += dt / duracion;
      if (fraccion >= 1) {
        fraccion = (fraccion - 1) * duracion / intervalo;
        paso();
      }
      return;
    }
    final antes = distancia;
    if (modo == 'vuelo') {
      velocidad = web ? 180 + 12.0 * (nivel - 1) : 155 + 10.0 * (nivel - 1);
      // Respuesta independiente del refresco, sin inercia al invertir.
      if (orden == 0 || impulso * orden < 0) {
        impulso = 0;
      }
      impulso += (orden * 205 - impulso) * (1 - exp(-dt * 48));
      altura = (altura + impulso * dt).clamp(17, 283);
    } else {
      if (web) {
        final meta = 274 + 19 * (nivel - 1) + orden * 61;
        velocidad += (meta - velocidad) * min(1, dt * 14);
      } else {
        velocidad += (220 +
                8 * (nivel - 1) +
                (orden < 0 ? 370 : 215) * orden -
                velocidad) *
            min(1, dt * 14);
      }
      if (salto && altura == 0) impulso = web ? 510 : 600;
      // Integración exacta de la parábola, incluso en celulares con menos cuadros.
      altura = max(0, altura + impulso * dt - 540 * dt * dt);
      impulso -= 1080 * dt;
      if (altura == 0) impulso = 0;
    }
    distancia = max(0, antes + velocidad * dt);
    for (final o in obstaculos) {
      final x = o['mundo'] as int;
      if (modo == 'vuelo') {
        final salida = x + (o['ancho'] as int) + 25;
        if (antes <= salida && distancia > salida) avance++;
        if (distancia >= x - 25 &&
            distancia <= salida &&
            (altura - o['centro']).abs() > o['radio'] - 15) {
          fin = true;
        }
      } else if (distancia >= x - 9 &&
          distancia <= x + (o['ancho'] as int) + 7 &&
          altura < o['alto'] - 7) {
        fin = true;
      }
    }
    if (modo == 'vuelo') {
      puntos = 100 * avance + tiempo.floor();
      nivel = min(10, 1 + avance ~/ 3);
    } else {
      puntos = max(puntos, ((distancia - 140) / 9).floor());
      avance = max(avance, (distancia - 140) ~/ 100);
      nivel = min(8, 1 + avance ~/ (web ? 18 : 28));
    }
  }

  List<int> coordenadas(int i) => [i % 20, i ~/ 20];
  Map<String, dynamic> datos() => {
        'puntos': puntos,
        'nivel': nivel,
        'avance': avance,
        'tiempo_intento': tiempo,
        'vivo': !fin,
        'distancia': distancia,
        'velocidad_x': velocidad,
        'altura': altura,
        'impulso': impulso,
        'agachado': agachado,
        'hacia_derecha': velocidad >= 0,
        if (modo == 'vibora') ...{
          'ancho': 20,
          'alto': 13,
          'muros': muros,
          'rumbo': rumbo,
          'cola': cola.map(coordenadas).toList(),
          'fruta': coordenadas(fruta),
          'anterior': anterior.map(coordenadas).toList(),
          'fraccion': fin ? 1 : fraccion,
          'comidas': comidas,
          'completo': completo
        }
      };
}
