// El canal kinex32/postura recibe puntos de MediaPipe desde MainActivity y filtra movimientos.
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';

class Postura {
  static const canal = MethodChannel('kinex32/postura');
  final String modo;
  Postura(this.modo);
  double orden = 0;
  bool salto = false, agachado = false, pendiente = false;

  int ultima = 0;
  Offset? filtro;
  final base = <List<double>>[];
  Map<String, dynamic> dibujo = {};
  bool listo = false;
  String mensaje = 'Buscando postura…';
  Future<void> prepararMano() async {
    if (modo == 'dino') return;
    try {
      await canal.invokeMethod<void>('prepararMano');
    } on PlatformException {
      // El primer cuadro reintenta la carga y muestra el error si persiste.
    } on MissingPluginException {
      return;
    }
  }

  Future<void> detectar(CameraImage imagen, CameraDescription sensor) async {
    final rot = sensor.sensorOrientation;
    final puntos = await canal.invokeListMethod<dynamic>('detectar', {
      'mano': modo != 'dino',
      'w': imagen.width,
      'h': imagen.height,
      'rot': rot,
      'front': sensor.lensDirection == CameraLensDirection.front,
      'planes': [for (final p in imagen.planes) p.bytes],
      'rows': [for (final p in imagen.planes) p.bytesPerRow],
      'pixels': [for (final p in imagen.planes) p.bytesPerPixel ?? 1],
    });
    procesar(
        {for (final p in puntos!) (p[0] as num).toInt(): Offset(p[1], p[2])},
        rot % 180 == 0
            ? imagen.width / imagen.height
            : imagen.height / imagen.width);
  }

  void procesar(Map<int, Offset> p, double aspecto) {
    List<double>? xy(Offset? o) => o == null ? null : [o.dx, o.dy];
    dibujo = {
      for (final e in {
        'hombros': 11,
        'codos': 13,
        'manos': 15,
        'caderas': 23,
        'rodillas': 25,
        'tobillos': 27
      }.entries)
        e.key: [xy(p[e.value]), xy(p[e.value + 1])]
    };
    final previa = orden;
    orden = 0;
    salto = false;
    listo = false;
    if (modo != 'dino') {
      dibujo = {
        'modo': modo,
        'centro': [.5, .5],
        'radio': modo == 'vuelo' ? .048 : .074 * aspecto,
        'dedos': [for (int i = 0; i < 21; i++) xy(p[i])]
      };
      final palma = [
        for (final i in [0, 5, 9, 13, 17])
          if (p[i] != null) p[i]!
      ];
      if (palma.length < 3) {
        filtro = null;
        ultima = 0;
        mensaje = 'Mostrá la mano o el puño';
        return;
      }
      final mano = palma.reduce((a, b) => a + b) / palma.length.toDouble();
      // Las puntas de los dedos cambian al cerrar la mano. El control solo usa
      // la muñeca y las articulaciones de la base de los dedos.
      final delta = mano - (filtro ?? mano);
      final distancia = max(delta.dx.abs(), delta.dy.abs() / aspecto);
      filtro = Offset.lerp(filtro ?? mano, mano, distancia > .025 ? 1 : .62);
      dibujo['palma'] = xy(filtro);
      final x = filtro!.dx - .5;
      final y = .5 - filtro!.dy;
      listo = true;
      if (modo == 'vuelo') {
        final umbral = previa == 0 ? .048 : .029;
        dibujo['radio'] = .048;
        orden = y.abs() < umbral ? 0 : (y * 4.8).clamp(-1, 1);
        mensaje = orden > 0
            ? '↑ Subir'
            : orden < 0
                ? '↓ Bajar'
                : '● Altura estable';
      } else {
        final vertical = y / aspecto;
        final fuerza = max(x.abs(), vertical.abs());
        final diferencia = x.abs() - vertical.abs();
        if (fuerza < .048) {
          ultima = 0;
        } else if (fuerza >= .074 &&
            (diferencia.abs() > .018 || ultima == 0 && fuerza > .11)) {
          ultima = diferencia > 0 ? (x > 0 ? 1 : -1) : (vertical > 0 ? 2 : -2);
        } else if ((ultima.abs() == 1 && x * ultima <= 0) ||
            (ultima.abs() == 2 && vertical * ultima <= 0)) {
          ultima = 0;
        }
        orden = ultima.toDouble();
        mensaje = {
          1: '→ Derecha',
          -1: '← Izquierda',
          2: '↑ Arriba',
          -2: '↓ Abajo',
          0: '● Seguir'
        }[orden.toInt()]!;
      }
      return;
    }
    if (![11, 12, 23, 24, 27, 28].every(p.containsKey) && base.length < 10) {
      base.clear();
    }
    if (p[11] == null || p[12] == null) {
      mensaje = 'Mostrá ambos hombros';
      return;
    }
    if (modo == 'dino') {
      if (![23, 24, 27, 28].every(p.containsKey)) {
        mensaje = 'Mostrá caderas y pies';
        return;
      }
      final centro = (p[11]! + p[12]!) / 2;
      final cadera = (p[23]! + p[24]!) / 2;
      if (base.length < 10) {
        base.add([cadera.dy, p[27]!.dy, p[28]!.dy, cadera.dx, centro.dy]);
        mensaje = 'Quedate de pie';
        return;
      }
      double ref(int i) =>
          base.fold<double>(0, (a, b) => a + b[i]) / base.length;
      final alto = max(.2, (ref(1) + ref(2)) / 2 - ref(4));
      final subida = (ref(0) - cadera.dy) / alto;
      final pies = min(ref(1) - p[27]!.dy, ref(2) - p[28]!.dy) / alto;
      salto = !pendiente && pies > .038 && subida > .04;
      if (salto) pendiente = true;
      if (pies < .018 && subida < .035) pendiente = false;
      agachado = subida < -.08;
      final x = cadera.dx - ref(3);
      orden = x.abs() < .045 ? 0 : (x * 5).clamp(-1, 1);
      mensaje = pendiente
          ? 'Salto'
          : agachado
              ? 'Agachado'
              : orden > 0
                  ? 'Derecha'
                  : orden < 0
                      ? 'Izquierda'
                      : 'De pie';
      listo = true;
      return;
    }
  }
}
