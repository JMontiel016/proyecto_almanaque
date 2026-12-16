// Dibuja dinosaurios originales con formas; sin imágenes ni recursos externos.
import 'dart:math'; // Interpolación y escala.
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart'; // Lienzo y colores.
import 'package:flutter/scheduler.dart'; // Animación al ritmo de la pantalla.

import 'fauna_espera.dart';
import 'arcade.dart';
import 'clima.dart' show ClimaCinematica, EstadoClima, ubicacionesCharcos;

class Escenario extends StatefulWidget {
  final Map<String, dynamic> estado; // Instantánea autoritativa del servidor.
  final String propio; // Dinosaurio del jugador local.
  const Escenario({super.key, required this.estado, required this.propio});
  @override
  State<Escenario> createState() => _EstadoEscenario();
}

class _EstadoEscenario extends State<Escenario>
    with SingleTickerProviderStateMixin {
  late final Ticker reloj;
  final pulsos = ValueNotifier<double>(0);
  FaunaEspera fauna = FaunaEspera();
  ClimaCinematica climaCarrera = ClimaCinematica(0);
  DateTime recibido = DateTime.now();
  double inicioEspera = 0;
  double ultimoToque = double.negativeInfinity;
  int ultimoCuadro = -34;
  int tiempoActual = 0;
  int tiempoAcumulado = 0;

  bool esEspera(Map<String, dynamic> estado) =>
      estado['estado'] == null ||
      estado['estado'] == 'espera' ||
      estado['estado'] == 'cuenta';

  @override
  void initState() {
    super.initState();
    reloj = createTicker((transcurrido) {
      final ms = tiempoActual = tiempoAcumulado + transcurrido.inMilliseconds;
      if (esEspera(widget.estado) && ms - ultimoCuadro < 32) return;
      ultimoCuadro = ms;
      if (widget.estado['estado'] != 'cuenta' && esEspera(widget.estado)) {
        fauna.actualizar(max(0.0, ms / 1000 - inicioEspera));
      }
      pulsos.value = ms / 1000;
    });
    ajustarReloj();
  }

  void ajustarReloj() {
    final estado = widget.estado;
    final animar = esEspera(estado) ||
        estado['estado'] == 'jugando' && estado['pausada'] != true;
    if (animar && !reloj.isActive) reloj.start();
    if (!animar && reloj.isActive) {
      tiempoAcumulado = tiempoActual;
      reloj.stop();
    }
  }

  @override
  void didUpdateWidget(covariant Escenario anterior) {
    super.didUpdateWidget(anterior);
    if (widget.estado['sala'] != anterior.estado['sala']) {
      climaCarrera = ClimaCinematica(
          int.tryParse(widget.estado['sala']?.toString() ?? '', radix: 16) ??
              0);
    }
    if (esEspera(widget.estado) && !esEspera(anterior.estado)) {
      inicioEspera = tiempoActual / 1000;
      ultimoToque = double.negativeInfinity;
      fauna = FaunaEspera();
    }
    ajustarReloj();
    if (!identical(anterior.estado, widget.estado)) recibido = DateTime.now();
  }

  void saludar() {
    setState(() {
      fauna.despertar();
      ultimoToque = tiempoActual / 1000 - inicioEspera;
    });
  }

  @override
  Widget build(BuildContext context) {
    final estado = widget.estado;
    final etiqueta = switch (estado['estado']) {
      'cuenta' when estado['pausada'] != true =>
        '${(estado['cuenta'] as num).ceil()}',
      'terminada' =>
        (estado['jugadores'] as List?)?.firstOrNull?['completo'] == true
            ? '¡100 niveles!'
            : 'Fin de la ronda',
      'jugando' || 'cuenta' when estado['pausada'] == true => 'En pausa',
      _ => '',
    };
    final esperando = esEspera(estado);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(fit: StackFit.expand, children: [
        CustomPaint(
            painter: _Dibujo(
                estado, widget.propio, recibido, pulsos, fauna, climaCarrera,
                esperando: esperando,
                inicioEspera: inicioEspera,
                ultimoToque: ultimoToque)),
        if (esperando &&
            estado['estado'] == 'espera' &&
            estado['modo'] == 'vuelo')
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: saludar),
        if (esperando &&
            estado['modo'] != 'vuelo' &&
            estado['modo'] != 'vibora' &&
            estado['estado'] != 'cuenta')
          LayoutBuilder(builder: (_, limites) {
            final size = Size(limites.maxWidth, limites.maxHeight);
            return ValueListenableBuilder<double>(
              valueListenable: pulsos,
              child: Semantics(
                label: 'Acariciar al dinosaurio',
                button: true,
                child: GestureDetector(
                    behavior: HitTestBehavior.opaque, onTap: saludar),
              ),
              builder: (_, tiempo, mascota) {
                final pose = fauna;
                final boca = pose.derecha ? 1 : -1;
                final centro = Offset(
                  (pose.x + boca * .035) * size.width,
                  _suelo(size) -
                      _elevacion(size) * pose.salto -
                      size.width * .085,
                );
                final zona = Rect.fromCenter(
                    center: centro,
                    width: max(58.0, size.width * .22),
                    height: max(54.0, size.width * .19));
                return Stack(children: [
                  Positioned.fromRect(rect: zona, child: mascota!)
                ]);
              },
            );
          }),
        if (etiqueta.isNotEmpty)
          Center(
              child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xE711231D),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
              child: Text(etiqueta,
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: estado['estado'] == 'cuenta' &&
                              estado['pausada'] != true
                          ? 44
                          : 22,
                      color: const Color(0xFFF5EBCA))),
            ),
          )),
      ]),
    );
  }

  @override
  void dispose() {
    reloj.dispose();
    pulsos.dispose(); // No sigue dibujando fuera de partida.
    super.dispose();
  }
}

double _suelo(Size size) => size.height - min(32.0, size.height * .17);
double _elevacion(Size size) => min(49.0, size.height * .23);

double _transicion(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

double _noche(double t) {
  final momento = t % duracionCiclo;
  if (momento >= segundosPorFase) return 1;
  return 1 - _transicion(momento / 8) + _transicion((momento - 112) / 8);
}

class _Dibujo extends CustomPainter {
  final Map<String, dynamic> estado; // Estado común.
  final String propio; // Prioriza visibilidad local.
  final DateTime recibido; // Momento del estado recibido.
  final ValueListenable<double> pulsos;
  final FaunaEspera fauna;
  final ClimaCinematica climaCarrera;
  final bool esperando;
  final double inicioEspera, ultimoToque;
  _Dibujo(
    this.estado,
    this.propio,
    this.recibido,
    this.pulsos,
    this.fauna,
    this.climaCarrera, {
    required this.esperando,
    required this.inicioEspera,
    required this.ultimoToque,
  }) : super(repaint: pulsos);
  static const colores = [
    Color(0xFFBFE26C),
    Color(0xFF7DDADE),
    Color(0xFFF9B967),
    Color(0xFFF0A9C4),
  ];

  void paisaje(Canvas canvas, Size size, double suelo, double recorrido,
      double? espera, EstadoClima clima) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final noche = espera == null ? 0.0 : _noche(espera);
    Color cielo(int dia, int oscuro) {
      final base = Color.lerp(Color(dia), Color(oscuro), noche)!;
      final tormenta =
          Color.lerp(const Color(0xFF53666B), const Color(0xFF212D45), noche)!;
      return Color.lerp(base, tormenta, clima.nubes * .51)!;
    }

    final pintura = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          cielo(0xFF123A3D, 0xFF11162D),
          cielo(0xFF568675, 0xFF232E4A),
          cielo(0xFFE2B071, 0xFF465571),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, pintura);
    pintura.shader = null;
    if (espera == null) {
      canvas.drawCircle(Offset(w * .73, h * .28), min(w, h) * .115,
          pintura..color = const Color(0xFFF8CB80));
    } else {
      cieloEnMovimiento(canvas, size, espera, noche, pintura, clima);
    }
    for (var capa = 0; capa < 2; capa++) {
      final base = suelo - h * (.30 - capa * .11);
      final paso = w / (capa == 0 ? 4 : 3);
      final inicio = -(recorrido * w / 1000 * (.1 + capa * .16) % paso);
      final montes = Path()..moveTo(inicio, suelo);
      for (var i = 0; i <= (capa == 0 ? 5 : 4); i++) {
        final x = inicio + i * paso;
        montes
          ..lineTo(x, base)
          ..quadraticBezierTo(
              x + paso * .52, base - h * (.25 - capa * .05), x + paso, base);
      }
      montes
        ..lineTo(w + paso, suelo)
        ..close();
      canvas.drawPath(
          montes,
          pintura
            ..color = capa == 0
                ? cielo(0xFF356158, 0xFF294053)
                : cielo(0xFF254940, 0xFF1D2F42));
    }
    if (espera != null) {
      pantano(canvas, size, suelo, espera, noche);
      if (esDeDia(espera)) {
        cuelloLargo(canvas, size, suelo, espera, noche);
        sucesosDiurnos(canvas, size, suelo, espera);
      } else {
        faunaNocturna(canvas, size, suelo, espera);
      }
      juncos(canvas, size, suelo, espera, noche);
      if (!esDeDia(espera)) luciernagas(canvas, size, suelo, espera);
    }
    final separacion = w / 4;
    final desplazamiento = (recorrido * w / 1000 * .38) % separacion;
    for (var i = 0; i < 6; i++) {
      final x = i * separacion - desplazamiento;
      final alto = h * (.21 + (i % 3) * .06);
      final copa = Offset(x - alto * .14, suelo - alto);
      pintura.color = const Color(0xFF17382E);
      canvas.drawPath(
          Path()
            ..moveTo(x - 4, suelo)
            ..quadraticBezierTo(x + 4, suelo - alto * .5, copa.dx, copa.dy)
            ..lineTo(copa.dx + 4, copa.dy)
            ..quadraticBezierTo(x + 13, suelo - alto * .5, x + 5, suelo)
            ..close(),
          pintura);
      canvas.drawOval(
          Rect.fromCenter(center: copa, width: alto * .75, height: alto * .22),
          pintura);
      canvas.drawOval(
          Rect.fromCenter(
              center: copa.translate(-alto * .22, 5),
              width: alto * .56,
              height: alto * .17),
          pintura);
    }
    canvas.drawRect(Rect.fromLTRB(0, suelo, w, h),
        pintura..color = const Color(0xFF1D2F24));
    canvas.drawRect(Rect.fromLTWH(0, suelo, w, 3),
        pintura..color = const Color(0xFFB4C268));
    for (var i = 0; i < 11; i++) {
      final x = ((i * 104 - recorrido) % 1120) * w / 1000;
      canvas.drawOval(
          Rect.fromLTWH(x, suelo + 11 + (i % 3) * 5, 7.0 + i % 3, 2),
          pintura..color = const Color(0xFF506342));
    }
  }

  void aguaDelSuelo(Canvas canvas, Size size, double suelo, double camara,
      EstadoClima clima, double tiempo) {
    if (clima.agua <= .005) return;
    final pintura = Paint();
    for (var i = 0; i < ubicacionesCharcos.length; i++) {
      final nivel = clima.agua * (i == 0 ? 1 : .89);
      // La posición es del terreno, por eso pasa junto al corredor.
      final x =
          ((ubicacionesCharcos[i] * 1000 - camara) % 1000) * size.width / 1000;
      final lugar = Offset(x, suelo + 3);
      final ancho = (.035 + sqrt(nivel) * .115) * size.width;
      final alto = 3 + nivel * 8;
      final opacidad = (nivel * 3.2).clamp(0.0, 1.0);
      final charco = Rect.fromCenter(center: lugar, width: ancho, height: alto);
      canvas.drawOval(
          charco.inflate(1.6),
          pintura
            ..color =
                const Color(0xFF263E34).withValues(alpha: opacidad * .63));
      canvas.drawOval(
          charco,
          pintura
            ..color = const Color(0xFF598C86).withValues(alpha: opacidad * .9));
      canvas.drawOval(
          Rect.fromCenter(
              center: lugar.translate(-ancho * .16, -alto * .14),
              width: ancho * .55,
              height: 1.5),
          pintura
            ..color =
                const Color(0xFFA1C5AA).withValues(alpha: opacidad * .62));

      if (clima.lluvia > .04) {
        pintura
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
        for (var toque = 0; toque < 3; toque++) {
          final onda = (tiempo * 1.8 + toque * .38 + i * .24) % 1;
          pintura.color = const Color(0xFFD3E8D6)
              .withValues(alpha: clima.lluvia * (1 - onda) * .66);
          canvas.drawOval(
              Rect.fromCenter(
                  center: lugar.translate((toque - 1) * ancho * .25, 0),
                  width: 3 + onda * 13,
                  height: 1 + onda * 4),
              pintura);
        }
        pintura.style = PaintingStyle.fill;
      }
    }
  }

  void huellasDelSuelo(
      Canvas canvas, Size size, double suelo, EstadoClima clima) {
    final pintura = Paint()
      ..color =
          const Color(0xFF82906A).withValues(alpha: .79 - clima.agua * .53);
    for (final marca in ubicacionesHuellas) {
      final lugar = Offset(marca * size.width, suelo);
      for (var i = 0; i < 3; i++) {
        final pie = lugar.translate(i * 9.0 - 5, 3 + (i % 2) * 2);
        canvas.drawOval(
            Rect.fromCenter(center: pie, width: 4.7, height: 3.7), pintura);
        for (final dedo in [-1, 0, 1]) {
          canvas.drawCircle(
              pie.translate(2 + dedo * .9, -2.1 + dedo * 1.2), .85, pintura);
        }
      }
    }
  }

  void gotas(Canvas canvas, Size size, double suelo, double tiempo,
      EstadoClima clima) {
    if (clima.lluvia < .015) return;
    final pintura = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 66; i++) {
      final fase = (tiempo * (1.0 + (i % 4) * .14) + i * .618) % 1;
      final x = ((i * 73.13 - fase * 29 + tiempo * 13) % (size.width + 18)) - 9;
      final y = fase * suelo;
      final largo = 6.0 + i % 6;
      pintura
        ..strokeWidth = i % 5 == 0 ? 1.15 : .65
        ..color = const Color(0xFFD1E7EB)
            .withValues(alpha: clima.lluvia * (i % 5 == 0 ? .38 : .21));
      canvas.drawLine(
          Offset(x, y), Offset(x - largo * .31, y + largo), pintura);
    }
  }

  void pantano(Canvas canvas, Size size, double suelo, double t, double noche) {
    final w = size.width;
    final borde = suelo - size.height * .145;
    final pintura = Paint()
      ..color =
          Color.lerp(const Color(0xFF45756B), const Color(0xFF182B3E), noche)!;
    canvas.drawPath(
        Path()
          ..moveTo(0, borde)
          ..cubicTo(w * .31, borde - 14, w * .66, borde + 20, w, borde - 4)
          ..lineTo(w, borde + 25)
          ..quadraticBezierTo(w * .58, borde + 8, 0, borde + 23)
          ..close(),
        pintura);
    pintura.color =
        Color.lerp(const Color(0x557CCAAB), const Color(0x555B7897), noche)!;
    for (var i = 0; i < 9; i++) {
      final x = (w * i / 8 + sin(t * .7 + i) * 10) % w;
      final y = borde + 4 + i % 3 * 5;
      canvas.drawOval(Rect.fromLTWH(x, y, 5.0 + i % 4 * 6, 1.5), pintura);
    }
  }

  void sucesosDiurnos(Canvas canvas, Size size, double suelo, double tiempo) {
    final dia = tiempo % duracionCiclo;
    final vuelta = tiempo ~/ duracionCiclo;
    final salto = (dia - (17 + vuelta % 8)) / 1.35;
    if (salto >= 0 && salto <= 1) {
      final x = size.width * (.28 + vuelta % 4 * .14);
      final base = suelo - size.height * .146;
      final arco = 4 * salto * (1 - salto);
      final y = base - arco * size.height * .105;
      final pintura = Paint()..color = const Color(0xFFCD9466);
      canvas.save();
      canvas.translate(x + salto * 24, y);
      canvas.rotate((salto - .5) * 1.7);
      canvas.drawOval(const Rect.fromLTWH(-8, -3, 17, 6), pintura);
      canvas.drawPath(
          Path()
            ..moveTo(-7, 0)
            ..lineTo(-14, -5)
            ..lineTo(-13, 4)
            ..close(),
          pintura);
      canvas.restore();
      pintura
        ..color = const Color(0x779DDBC7)
        ..style = PaintingStyle.stroke;
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x + salto * 24, base),
              width: 9 + salto * 33,
              height: 2 + salto * 6),
          pintura);
    }

    final cruce = (dia - (97 + vuelta % 6)) / 10;
    if (cruce < 0 || cruce > 1) return;
    final frente = vuelta.isEven ? 1.0 : -1.0;
    final pintura = Paint()
      ..color = const Color(0xFFE5D6A6)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2;
    for (var i = 0; i < 4; i++) {
      final fase = (cruce * 1.3 - .1 * i);
      final x = size.width * (frente > 0 ? fase : 1 - fase);
      final y = suelo - size.height * (.24 + fase * .36) + i * 5;
      final aleteo = sin(tiempo * 17 + i) * 5;
      canvas.drawPath(
          Path()
            ..moveTo(x - 7, y - aleteo)
            ..quadraticBezierTo(x - 3, y - 3, x, y)
            ..quadraticBezierTo(x + 3, y - 3, x + 7, y - aleteo),
          pintura);
    }
  }

  void juncos(Canvas canvas, Size size, double suelo, double t, double noche) {
    final w = size.width;
    final orilla = suelo - size.height * .096;
    final pintura = Paint()
      ..color =
          Color.lerp(const Color(0xFF244839), const Color(0xFF182C35), noche)!;
    final perfil = Path()..moveTo(0, orilla + 3);
    for (var i = 0; i <= 10; i++) {
      final x = i * w / 10;
      final desnivel = (i * 7 % 11) * .6;
      perfil.quadraticBezierTo(
          x - w / 20, orilla - 11 - desnivel, x, orilla - desnivel);
    }
    perfil
      ..lineTo(w, orilla + 6)
      ..lineTo(0, orilla + 6)
      ..close();
    canvas.drawPath(perfil, pintura);
    for (var i = 0; i < 47; i++) {
      final x = i * w / 46;
      final h = size.height * (.045 + (i * 11 % 19) / 290);
      final viento = sin(t * 1.55 + i * .38) * 3;
      canvas.drawPath(
          Path()
            ..moveTo(x - 2, orilla)
            ..quadraticBezierTo(
                x - 3, orilla - h * .62, x + viento - 5, orilla - h)
            ..quadraticBezierTo(x + 4, orilla - h * .64, x + 3, orilla)
            ..close(),
          pintura);
    }
  }

  void luciernagas(Canvas canvas, Size size, double suelo, double t) {
    final noche = t % duracionCiclo - segundosPorFase;
    final episodio = (noche + (t ~/ duracionCiclo) * 9) % 43;
    if (episodio < 22 || episodio > 31) return;
    final entrada = sin(pi * (episodio - 22) / 9);
    final pintura = Paint();
    for (var i = 0; i < 5; i++) {
      final x = size.width * (.27 + i * .108 + sin(t * .8 + i) * .024);
      final y = suelo - size.height * (.15 + i % 3 * .041 + cos(t + i) * .016);
      final brillo = entrada * (.55 + .45 * sin(t * 3.4 + i * 2));
      pintura.color = const Color(0xFFD2F89C).withValues(alpha: brillo * .18);
      canvas.drawCircle(Offset(x, y), 4, pintura);
      pintura.color = const Color(0xFFE7FFAE).withValues(alpha: brillo);
      canvas.drawCircle(Offset(x, y), 1.25, pintura);
    }
  }

  void faunaNocturna(Canvas canvas, Size size, double suelo, double t) {
    final noche = t % duracionCiclo - segundosPorFase;
    final vuelta = t ~/ duracionCiclo;
    final rastro = rastroNocturno(t);
    final base = suelo - size.height * .125;
    final escala = min(size.width, size.height) * .0025;
    if (rastro == null) {
      final inicioMirada = 26 + (vuelta * 7) % 12;
      if (noche > inicioMirada && noche < inicioMirada + 4) {
        depredador(
            canvas,
            Offset(size.width * (vuelta.isEven ? .76 : .24), base),
            escala,
            vuelta.isOdd ? 1.0 : -1.0,
            0,
            observando: true);
      }
      return;
    }
    final sentido = rastro.derecha ? 1.0 : -1.0;
    for (final (distancia, tamano, vertical) in [
      (0.0, 1.0, 0.0),
      (.21, .67, -7.0)
    ]) {
      final x = size.width * (rastro.x + distancia * sentido);
      final baseAnimal = base + vertical - 2.4 * sin(t * 18 + distancia).abs();
      depredador(canvas, Offset(x, baseAnimal), escala * tamano, sentido,
          sin(t * (18 + distancia * 15)) * 12);
    }
  }

  void depredador(Canvas canvas, Offset posicion, double escala, double sentido,
      double paso,
      {bool observando = false}) {
    final pintura = Paint()..color = const Color(0xFF141F2D);
    canvas.save();
    canvas.translate(posicion.dx, posicion.dy);
    canvas.scale(escala * sentido, escala);
    canvas.drawPath(
        Path()
          ..moveTo(-6, -25)
          ..cubicTo(-29, -33, -42, -28, -64, -42)
          ..quadraticBezierTo(-45, -16, -9, -14)
          ..close(),
        pintura);
    canvas.drawOval(const Rect.fromLTRB(-18, -37, 31, -13), pintura);
    for (final (x, fase) in [(-9.0, paso), (15.0, -paso)]) {
      canvas.drawPath(
          Path()
            ..moveTo(x, -21)
            ..lineTo(x + 12 + fase, -13)
            ..lineTo(x - fase + 9, -3)
            ..lineTo(x - fase + 17, 0)
            ..lineTo(x - fase + 2, 0)
            ..lineTo(x + fase + 3, -13)
            ..close(),
          pintura);
    }
    final cabeza = observando ? -44.0 : -36.0;
    canvas.drawPath(
        Path()
          ..moveTo(11, -29)
          ..quadraticBezierTo(29, cabeza - 12, 39, cabeza - 7)
          ..lineTo(57, cabeza - 3)
          ..quadraticBezierTo(63, cabeza + 3, 55, cabeza + 8)
          ..lineTo(37, cabeza + 8)
          ..quadraticBezierTo(29, -27, 25, -20)
          ..close(),
        pintura);
    final ojo = Offset(45, cabeza);
    pintura.shader =
        const RadialGradient(colors: [Color(0x88FFAB66), Color(0x00FFAB66)])
            .createShader(Rect.fromCircle(center: ojo, radius: 9));
    canvas.drawCircle(ojo, 9, pintura);
    pintura.shader = null;
    canvas.drawCircle(ojo, 1.9, pintura..color = const Color(0xFFFFC078));
    canvas.restore();
  }

  void cuelloLargo(
      Canvas canvas, Size size, double suelo, double t, double noche) {
    final momento = t % duracionCiclo;
    if (momento < 39 || momento > 116) return;
    final tamano = min(size.width, size.height) / 365;
    final x = -size.width * .25 + (momento - 39) / 77 * size.width * 1.55;
    final sueloLejos = suelo - size.height * .165;
    final zancada = sin(t * 2.15) * 8;
    final cuello = sin(t * .93) * 4;
    final dorso =
        Color.lerp(const Color(0xFF63927D), const Color(0xFF141B30), noche)!;
    final sombra =
        Color.lerp(const Color(0xFF466D62), const Color(0xFF111728), noche)!;
    final luz =
        Color.lerp(const Color(0xFF78A18B), const Color(0xFF27324A), noche)!;
    final pintura = Paint();

    canvas.save();
    canvas.translate(x, sueloLejos);
    canvas.scale(tamano);
    for (final (pata, paso) in [(0.0, zancada), (34.0, -zancada)]) {
      canvas.drawPath(
          Path()
            ..moveTo(pata - 9, -38)
            ..lineTo(pata + 6, -37)
            ..quadraticBezierTo(pata + paso + 8, -18, pata + paso + 6, -2)
            ..lineTo(pata + paso - 4, -2)
            ..lineTo(pata - 10, -29)
            ..close(),
          pintura..color = sombra);
    }
    canvas.drawPath(
        Path()
          ..moveTo(8, -45)
          ..cubicTo(-9, -51, -45, -38, -65, -44)
          ..cubicTo(-47, -28, -19, -35, 6, -28)
          ..close(),
        pintura..color = dorso);
    canvas.drawOval(
        const Rect.fromLTRB(-13, -55, 49, -24), pintura..color = dorso);
    for (final (pata, paso) in [(1.0, -zancada), (38.0, zancada)]) {
      canvas.drawPath(
          Path()
            ..moveTo(pata - 7, -34)
            ..lineTo(pata + 8, -34)
            ..quadraticBezierTo(pata + paso + 7, -16, pata + paso + 5, 0)
            ..lineTo(pata + paso - 5, 0)
            ..lineTo(pata - 6, -18)
            ..close(),
          pintura..color = dorso);
    }

    canvas.drawPath(
        Path()
          ..moveTo(23, -38)
          ..cubicTo(34, -52, 38, -82, 50 + cuello, -101)
          ..quadraticBezierTo(57 + cuello, -112, 67 + cuello, -106)
          ..lineTo(67 + cuello, -98)
          ..cubicTo(54 + cuello, -91, 55, -48, 45, -35)
          ..close(),
        pintura..color = dorso);
    canvas.drawPath(
        Path()
          ..moveTo(35, -46)
          ..quadraticBezierTo(45, -83, 57 + cuello, -99)
          ..lineTo(66 + cuello, -99)
          ..quadraticBezierTo(55, -90, 52, -63)
          ..lineTo(44, -43)
          ..close(),
        pintura..color = luz);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(55 + cuello, -111, 24, 14), const Radius.circular(6)),
        pintura..color = dorso);
    final ojo = Offset(72 + cuello, -106);
    canvas.drawCircle(ojo, 1.3, pintura..color = const Color(0xFF243B33));
    canvas.restore();
  }

  void cieloEnMovimiento(Canvas canvas, Size size, double t, double noche,
      Paint pintura, EstadoClima clima) {
    final w = size.width;
    final h = size.height;
    final radio = min(w, h) * .09;
    final fase = t % duracionCiclo;
    final avanceSol = (fase / segundosPorFase).clamp(0.0, 1.0);
    final avanceLuna =
        ((fase - segundosPorFase) / segundosPorFase).clamp(0.0, 1.0);
    if (noche > .25) {
      pintura.color = const Color(0xFFFFEDC9)
          .withValues(alpha: (noche - .25) * .86 * (1 - clima.nubes));
      for (var i = 0; i < 17; i++) {
        final x = w * ((i * 37 + 17) % 97) / 97;
        final y = h * (.06 + ((i * 23) % 37) / 100);
        canvas.drawCircle(Offset(x, y), i % 4 == 0 ? 1.3 : .65, pintura);
      }
    }
    if (!esDeDia(t)) {
      final nocheLocal = fase - segundosPorFase;
      final vuelta = t ~/ duracionCiclo;
      for (final (instante, alto, sentido) in [
        (11.0 + (vuelta * 11) % 16, .15, 1.0),
        (73.0 + (vuelta * 23) % 18, .10, -1.0),
      ]) {
        final paso = (nocheLocal - instante) / 1.05;
        if (paso < 0 || paso > 1) continue;
        final punta = Offset(
            w * ((sentido > 0 ? .26 : .80) + paso * .52 * sentido),
            h * (alto + paso * .22));
        final cola = punta.translate(-sentido * w * .21, -h * .09);
        final brillo = sin(pi * paso) * (1 - clima.nubes * .92);
        pintura
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.7
          ..shader = LinearGradient(
            colors: [
              const Color(0x00E2FAFF),
              const Color(0xFFE2FAFF).withValues(alpha: brillo),
            ],
            begin: sentido > 0 ? Alignment.topLeft : Alignment.topRight,
            end: sentido > 0 ? Alignment.bottomRight : Alignment.bottomLeft,
          ).createShader(Rect.fromPoints(cola, punta));
        canvas.drawLine(cola, punta, pintura);
        pintura
          ..shader = null
          ..style = PaintingStyle.fill;
        canvas.drawCircle(punta, 1.9 * brillo,
            pintura..color = const Color(0xFFF1FCFF).withValues(alpha: brillo));
      }
    }
    final sol = Offset(
        w * (.10 + .80 * avanceSol), h * (.48 - .30 * sin(pi * avanceSol)));
    final luna = Offset(
        w * (.10 + .80 * avanceLuna), h * (.47 - .28 * sin(pi * avanceLuna)));
    canvas.drawCircle(
        sol,
        radio,
        pintura
          ..color = const Color(0xFFFFCC79)
              .withValues(alpha: (1 - noche) * (1 - clima.nubes)));
    canvas.drawCircle(
        luna,
        radio * .64,
        pintura
          ..color = const Color(0xFFDCE8FF)
              .withValues(alpha: noche * (1 - clima.nubes)));

    pintura.color = Color.lerp(
        Color.lerp(const Color(0x6FFFE6B3), const Color(0x447E90BA), noche),
        const Color(0xAA536572),
        clima.nubes)!;
    for (var i = 0; i < 3; i++) {
      final x = (w * (.15 + i * .36) + t * (6 + i * 2)) % (w + 120) - 58;
      final y = h * (.15 + i * .10);
      final ancho = w * (.16 + i * .03);
      canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: ancho, height: 13),
          pintura);
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x - ancho * .16, y - 4),
              width: ancho * .46,
              height: 16),
          pintura);
    }

    pintura
      ..color = const Color(0xFF182D31)
          .withValues(alpha: (1 - noche) * (1 - clima.lluvia) * .78)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3;
    for (var i = 0; i < 4; i++) {
      final x = (t * 27 + i * 17) % (w + 115) - 54;
      final y = h * .29 + sin(t * 2 + i) * 5 + i * 4;
      final ala = sin(t * 12 - i) * 4;
      canvas.drawPath(
          Path()
            ..moveTo(x - 5, y + ala)
            ..quadraticBezierTo(x - 2, y - 2, x, y)
            ..quadraticBezierTo(x + 2, y - 2, x + 5, y + ala),
          pintura);
    }
    pintura.style = PaintingStyle.fill;
  }

  void mariposa(Canvas canvas, Offset lugar, double t, double opacidad) {
    final alas = 2.1 + 4 * sin(t * 24).abs();
    final pintura = Paint()
      ..color = const Color(0xFFF8AD65).withValues(alpha: opacidad);
    for (final lado in [-1, 1]) {
      canvas.drawOval(
          Rect.fromCenter(
              center: lugar.translate(lado * alas * .5, -2),
              width: alas,
              height: 8),
          pintura);
      pintura.color = const Color(0xFFFFD88E).withValues(alpha: opacidad);
      canvas.drawOval(
          Rect.fromCenter(
              center: lugar.translate(lado * alas * .4, 3),
              width: alas * .75,
              height: 5),
          pintura);
      pintura.color = const Color(0xFFF8AD65).withValues(alpha: opacidad);
    }
    canvas.drawOval(Rect.fromCenter(center: lugar, width: 2, height: 7),
        pintura..color = const Color(0xFF472C34).withValues(alpha: opacidad));
  }

  void corazon(Canvas canvas, Offset lugar, double opacidad) {
    canvas.save();
    canvas.translate(lugar.dx, lugar.dy);
    canvas.drawPath(
        Path()
          ..moveTo(0, 6)
          ..cubicTo(-15, -3, -8, -12, 0, -6)
          ..cubicTo(8, -12, 15, -3, 0, 6)
          ..close(),
        Paint()..color = const Color(0xFFF8A9AB).withValues(alpha: opacidad));
    canvas.restore();
  }

  void raptorEnEspera(
      Canvas canvas, Size size, double suelo, double t, Color color) {
    final escala = size.width / 1000;
    final cuenta = estado['estado'] == 'cuenta';
    final cierre =
        cuenta ? _transicion(1 - (estado['cuenta'] as num) / 1.5) : 0.0;
    final pose = fauna;
    final x = size.width * (pose.x + (.104 - pose.x) * cierre);
    final salto = pose.salto * (1 - cierre);
    final rebote =
        sin(pose.fasePatas * 2).abs() * pose.ritmo * size.width * .009;
    final y = suelo - salto * _elevacion(size) - rebote;
    final frente = pose.derecha ? 1.0 : -1.0;
    final duerme = pose.dormido && !cuenta;
    final desdeToque = t - ultimoToque;

    if (!cuenta) {
      helechoRefugio(canvas, size, suelo, .135, t, frente: false);
      helechoRefugio(canvas, size, suelo, .865, t, frente: false);
    }
    if (pose.indicio case final pista? when !cuenta) {
      final lugar = Offset(pista.x * size.width, suelo - 2);
      dibujarIndicio(canvas, lugar, pista.clase, t, pose);
    }

    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(x + (duerme ? 0 : 8 * frente), suelo + 1),
            width: size.width * (duerme ? .19 : .14 - salto * .025),
            height: 7),
        Paint()..color = const Color(0x5213201C));
    canvas.save();
    canvas.translate(x, y);
    final respiracion = (1 - pose.ritmo) * sin(t * 3.1) * .018;
    canvas.scale(frente * escala * 1.44,
        escala * (1.48 + respiracion - pose.escondido * .48));
    if (duerme) {
      raptorRecostado(canvas, color, sin(t * 2.3));
    } else {
      raptor(canvas, color, pose.fasePatas,
          ritmo: pose.ritmo * (1 - cierre),
          enAire: salto,
          boca: pose.boca * (1 - cierre),
          mirada: pose.mirandoAlFrente,
          mirarAtras: pose.mirandoAtras,
          olfateo: pose.olfateo,
          coletazo: pose.coletazo,
          rascado: pose.rascado,
          parpadeo: pose.parpadeo);
    }
    canvas.restore();
    if (pose.refugio case final lugar? when !cuenta && pose.escondido > .05) {
      helechoRefugio(canvas, size, suelo, lugar, t, frente: true);
    }

    if (pose.susto > .12 && !cuenta) {
      final rugido = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.5
        ..color = const Color(0xFFFFDEA1).withValues(alpha: pose.susto * .8);
      final hocico =
          Offset(x + frente * size.width * .13, y - size.width * .085);
      for (final angulo in [-.48, 0.0, .48]) {
        final inicio = hocico.translate(frente * 7, sin(angulo) * 12);
        canvas.drawLine(
            inicio, inicio.translate(frente * 9, sin(angulo) * 9), rugido);
      }
    }
    final insecto = pose.mariposa;
    if (!cuenta && insecto != null && pose.vueloVisible > .01) {
      mariposa(
          canvas,
          Offset(insecto.x * size.width,
              suelo - insecto.y * min(size.height * .87, size.width * .66)),
          t,
          pose.vueloVisible);
    }
    if (!cuenta && desdeToque >= 0 && desdeToque < 1.15) {
      corazon(
          canvas,
          Offset(x + frente * size.width * .085,
              y - size.width * .135 - desdeToque * 21),
          1 - desdeToque / 1.15);
    }
  }

  void helechoRefugio(
      Canvas canvas, Size size, double suelo, double lugar, double t,
      {required bool frente}) {
    final x = size.width * lugar;
    final cicloNocturno = _noche(t);
    final pintura = Paint();
    final ancho = size.width * .12;
    final alto = size.width * .122;
    final contorno = Path()..moveTo(x - ancho, suelo + 1);
    for (var i = 0; i <= 9; i++) {
      final izquierda = x + ancho * (i / 4.5 - 1);
      final copa = alto * (.38 + .63 * sin(pi * i / 9));
      final viento = 2 * sin(t * 1.7 + i * .7);
      contorno.quadraticBezierTo(izquierda - ancho * .12, suelo - copa,
          izquierda + viento, suelo - copa * .56);
    }
    contorno
      ..lineTo(x + ancho, suelo + 1)
      ..close();
    pintura.color = Color.lerp(
        frente ? const Color(0xFF365842) : const Color(0xFF2F5141),
        const Color(0xFF243A37),
        cicloNocturno)!;
    canvas.drawPath(contorno, pintura);
    for (var i = -2; i <= 2; i++) {
      final origen = Offset(x + i * ancho * .28, suelo);
      final pico = origen.translate(i * ancho * .27 + sin(t + i) * 2,
          -alto * (.64 + (2 - i.abs()) * .14));
      final nervio = Path()
        ..moveTo(origen.dx, origen.dy)
        ..quadraticBezierTo(origen.dx, pico.dy + alto * .44, pico.dx, pico.dy);
      pintura
        ..color = Color.lerp(
            const Color(0xFF648158), const Color(0xFF405751), cicloNocturno)!
        ..strokeWidth = 1.05
        ..style = PaintingStyle.stroke;
      canvas.drawPath(nervio, pintura);
      for (var hoja = 1; hoja < 5; hoja++) {
        final paso = hoja / 5;
        final rama = Offset.lerp(origen, pico, paso)!;
        final largo = (1 - paso) * ancho * .29;
        pintura.style = PaintingStyle.fill;
        for (final lado in [-1, 1]) {
          canvas.drawPath(
              Path()
                ..moveTo(rama.dx, rama.dy)
                ..quadraticBezierTo(rama.dx + lado * largo * .7, rama.dy - 5,
                    rama.dx + lado * largo, rama.dy - 6 - hoja * .5)
                ..quadraticBezierTo(
                    rama.dx + lado * largo * .55, rama.dy - 1, rama.dx, rama.dy)
                ..close(),
              pintura);
        }
      }
    }
  }

  void dibujarIndicio(
      Canvas canvas, Offset lugar, Indicio clase, double t, FaunaEspera pose) {
    final pintura = Paint();
    switch (clase) {
      case Indicio.huellas:
      case Indicio.rastro:
        if (pose.olfateo > .65) {
          pintura.color = const Color(0xFFCAD49E)
              .withValues(alpha: (pose.olfateo - .65) * .85);
          for (var i = 0; i < 4; i++) {
            final movimiento = (t * 1.6 + i * .24) % 1;
            canvas.drawCircle(
                lugar.translate(-2 - movimiento * 8, -2 - movimiento * 12),
                .8,
                pintura);
          }
        }
      case Indicio.charco:
        final agua = lugar.translate(0, 5);
        if (pose.ondas > 0) {
          pintura
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0xFFD1E5B4).withValues(alpha: 1 - pose.ondas);
          canvas.drawOval(
              Rect.fromCenter(
                  center: agua.translate(-7, 0),
                  width: 5 + pose.ondas * 18,
                  height: 2 + pose.ondas * 5),
              pintura);
        }
      case Indicio.rana:
        final opacidad = pose.ranaVisible * pose.entradaRana;
        final progreso = pose.brincoRana;
        final salto = sin(pi * progreso);
        final entrada = 1 - pose.entradaRana;
        final rana = lugar.translate(
            progreso * pose.sentidoRana * 50 +
                entrada * (lugar.dx > 200 ? 52 : -52),
            -4 - salto * 29 - sin(pi * entrada) * 12);
        canvas.drawOval(
            Rect.fromCenter(center: rana.translate(0, 3), width: 13, height: 4),
            pintura
              ..color = const Color(0xFF416936).withValues(alpha: opacidad));
        canvas.drawOval(
            Rect.fromCenter(center: rana, width: 13, height: 7),
            pintura
              ..color = const Color(0xFF8BBE61).withValues(alpha: opacidad));
        canvas.drawCircle(rana.translate(3, -3), 2.7, pintura);
        canvas.drawCircle(
            rana.translate(4, -3),
            1,
            pintura
              ..color = const Color(0xFF253B26).withValues(alpha: opacidad));
    }
  }

  void raptorRecostado(Canvas canvas, Color color, double respiracion) {
    final sombra = Color.lerp(color, const Color(0xFF132F21), .32)!;
    final crema = Color.lerp(color, const Color(0xFFF7E9B8), .72)!;
    final pintura = Paint()..color = sombra;

    // Cola curvada y barriga horizontales, con el hocico tocando el suelo.
    canvas.drawPath(
        Path()
          ..moveTo(-1, -21)
          ..cubicTo(-17, -26, -35, -19, -42, -9)
          ..cubicTo(-48, 1, -17, 2, 0, -7)
          ..cubicTo(-32, 0, -34, -10, -18, -12)
          ..lineTo(3, -11)
          ..close(),
        pintura);
    canvas.drawOval(
        Rect.fromLTRB(-15, -35 - respiracion, 45, -3), pintura..color = color);
    canvas.drawOval(
        const Rect.fromLTRB(5, -19, 53, -2), pintura..color = crema);

    // Muslo doblado y garras juntas debajo del cuello.
    canvas.drawPath(
        Path()
          ..moveTo(-8, -11)
          ..cubicTo(-4, -29, 27, -32, 28, -16)
          ..quadraticBezierTo(25, -6, 11, -5)
          ..lineTo(26, -4)
          ..quadraticBezierTo(34, 0, 23, 0)
          ..lineTo(0, 0)
          ..close(),
        pintura..color = sombra);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(35, -6, 26, 6), const Radius.circular(3)),
        pintura..color = sombra);

    canvas.drawPath(
        Path()
          ..moveTo(30, -23)
          ..quadraticBezierTo(43, -33, 55, -25)
          ..quadraticBezierTo(65, -22, 67, -17)
          ..lineTo(83, -14)
          ..quadraticBezierTo(88, -11, 85, -5)
          ..quadraticBezierTo(81, 0, 62, -1)
          ..quadraticBezierTo(39, -1, 30, -16)
          ..close(),
        pintura..color = color);
    canvas.drawPath(
        Path()
          ..moveTo(44, -10)
          ..quadraticBezierTo(58, -6, 82, -7)
          ..quadraticBezierTo(83, -1, 70, -1)
          ..quadraticBezierTo(54, -1, 44, -10)
          ..close(),
        pintura..color = crema);
    canvas.drawPath(
        Path()
          ..moveTo(38, -25)
          ..quadraticBezierTo(29, -34, 20, -33)
          ..quadraticBezierTo(41, -37, 49, -28)
          ..lineTo(58, -24)
          ..close(),
        pintura..color = const Color(0xFFFFCB73));
    pintura
      ..color = const Color(0xFF233A29)
      ..strokeWidth = 2.3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(53, -17)
          ..quadraticBezierTo(57, -13, 62, -17),
        pintura);
  }

  void roca(Canvas canvas, double x, double suelo, double ancho, double alto) {
    final contorno = Path()
      ..moveTo(x, suelo)
      ..lineTo(x + ancho * .12, suelo - alto * .64)
      ..lineTo(x + ancho * .56, suelo - alto)
      ..lineTo(x + ancho * .89, suelo - alto * .72)
      ..lineTo(x + ancho, suelo)
      ..close();
    final pintura = Paint()..color = const Color(0xFFE8B979);
    canvas.drawPath(contorno, pintura);
    canvas.drawPath(
        Path()
          ..moveTo(x + ancho * .45, suelo)
          ..lineTo(x + ancho * .56, suelo - alto)
          ..lineTo(x + ancho * .89, suelo - alto * .72)
          ..lineTo(x + ancho, suelo)
          ..close(),
        pintura..color = const Color(0xFFB97B51));
  }

  void raptor(
    Canvas canvas,
    Color color,
    double fase, {
    double ritmo = 0,
    double enAire = 0,
    double boca = 0,
    double mirada = 0,
    double mirarAtras = 0,
    double olfateo = 0,
    double coletazo = 0,
    double rascado = 0,
    bool parpadeo = false,
  }) {
    final pintura = Paint()..color = color;
    final sombra = Color.lerp(color, const Color(0xFF132F21), .36)!;
    final crema = Color.lerp(color, const Color(0xFFF7E9B8), .68)!;
    final descenso = olfateo * 41;
    final nuca = Offset(53 - mirarAtras * 13 - rascado * 5, -68 + descenso);
    final vaiven = sin(fase - .8) * 10 * ritmo + 24 * coletazo;
    final cola = Path()
      ..moveTo(25, -45)
      ..cubicTo(0, -37, -24, -41 + vaiven, -43, -60 + vaiven)
      ..cubicTo(-35, -36 + vaiven, -8, -18, 23, -27)
      ..close();
    canvas.drawPath(cola, pintura..color = sombra);

    void pata(double cadera, double tiempo, Color tono,
        {double elevacionRascado = 0}) {
      final avance = cos(tiempo) * 18 * ritmo;
      final altura = max(0.0, -sin(tiempo)) * ritmo * 12 + enAire * 12;
      final pie = Offset.lerp(Offset(cadera + avance + 3, -altura - 3),
          nuca.translate(-8, 7), elevacionRascado)!;
      final rodilla = Offset.lerp(
          Offset(cadera + 10 + avance * .45, -20 - altura * .38),
          const Offset(20, -26),
          elevacionRascado)!;
      pintura
        ..color = tono
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 10;
      canvas.drawLine(Offset(cadera - 2, -35), rodilla, pintura);
      pintura.strokeWidth = 6;
      canvas.drawLine(rodilla, pie, pintura);
      pintura.strokeWidth = 4;
      final dedos = Offset.lerp(
          const Offset(10, 1), const Offset(7, -6), elevacionRascado)!;
      canvas.drawLine(pie, pie + dedos, pintura);
      pintura.style = PaintingStyle.fill;
    }

    pata(29, fase + pi, sombra);
    canvas.drawOval(
        const Rect.fromLTWH(0, -50, 47, 27), pintura..color = color);
    canvas.drawPath(
        Path()
          ..moveTo(22, -30)
          ..quadraticBezierTo(
              41, -39 + descenso * .5, nuca.dx + 11, nuca.dy + 11)
          ..quadraticBezierTo(
              nuca.dx + 2, nuca.dy - 13, nuca.dx - 10, nuca.dy - 5)
          ..quadraticBezierTo(28, -55 + descenso * .45, 25, -47)
          ..close(),
        pintura);
    canvas.drawPath(
        Path()
          ..moveTo(31, -35)
          ..quadraticBezierTo(
              48, -45 + descenso * .52, nuca.dx + 3, nuca.dy + 9)
          ..lineTo(nuca.dx + 12, nuca.dy + 6)
          ..quadraticBezierTo(52, -38 + descenso * .46, 31, -35)
          ..close(),
        pintura..color = crema);
    pata(13, fase, color, elevacionRascado: rascado);

    pintura
      ..color = sombra
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(40, -43)
          ..lineTo(50, -35)
          ..lineTo(57, -39),
        pintura);

    final giro = (mirada * pi / 2 + mirarAtras * pi).clamp(0.0, pi);
    canvas.save();
    canvas.translate(nuca.dx, nuca.dy);
    canvas.rotate(olfateo * .34 - rascado * .16);
    cabeza(canvas, color, crema, sombra, giro, boca, parpadeo);
    canvas.restore();
  }

  void cabeza(Canvas canvas, Color color, Color crema, Color sombra,
      double giro, double boca, bool parpadeo) {
    final perfil = cos(giro);
    final frente = sin(giro);
    final distancia = 19 * perfil;
    final apertura = 13 * boca;
    final pintura = Paint();

    canvas.drawPath(
        Path()
          ..moveTo(-10 - perfil * 3, -8)
          ..quadraticBezierTo(-8 - perfil * 12, -22, -1 - perfil * 7, -15)
          ..quadraticBezierTo(4 - perfil * 5, -25, 9 - perfil, -16)
          ..lineTo(12, -8)
          ..close(),
        pintura..color = const Color(0xFFFFCB73));
    canvas.drawOval(
        Rect.fromCenter(center: Offset(3 * perfil, -1), width: 34, height: 30),
        pintura..color = color);

    final hocico = Offset(distancia, 4 + 4 * frente);
    final ancho = 23 + frente * 3;
    final mandibula = hocico.translate(-perfil * apertura * .32, 3 + apertura);
    canvas.drawOval(
        Rect.fromCenter(center: mandibula, width: ancho - 2, height: 12),
        pintura..color = crema);
    if (apertura > .25) {
      canvas.drawPath(
          Path()
            ..moveTo(hocico.dx - ancho * .40, hocico.dy + 2)
            ..lineTo(hocico.dx + ancho * .40, hocico.dy + 2)
            ..quadraticBezierTo(mandibula.dx + ancho * .48, mandibula.dy + 3,
                mandibula.dx, mandibula.dy + 5)
            ..quadraticBezierTo(mandibula.dx - ancho * .46, mandibula.dy + 3,
                hocico.dx - ancho * .40, hocico.dy + 2)
            ..close(),
          pintura..color = const Color(0xFF502C35));
    }
    canvas.drawOval(Rect.fromCenter(center: hocico, width: ancho, height: 14),
        pintura..color = Color.lerp(color, crema, .32)!);

    final ojoCercano = Offset(5.5 * perfil - 8 * frente, -5);
    ojoMascota(canvas, ojoCercano, parpadeo);
    final ojoLejano = Offset(5.5 * perfil + 8 * frente, -5);
    ojoMascota(canvas, ojoLejano, parpadeo,
        visibilidad: ((frente - .32) / .53).clamp(0.0, 1.0));
    pintura.color = sombra;
    canvas.drawCircle(
        hocico.translate(7 * perfil - 3.3 * frente, -1.5), 1.33, pintura);
    pintura.color = sombra.withValues(alpha: frente);
    canvas.drawCircle(
        hocico.translate(7 * perfil + 3.3 * frente, -1.5), 1.28, pintura);
  }

  void ojoMascota(Canvas canvas, Offset centro, bool parpadeo,
      {double visibilidad = 1}) {
    if (visibilidad <= 0) return;
    final pintura = Paint();
    if (parpadeo) {
      canvas.drawLine(
          centro.translate(-3.6, 0),
          centro.translate(3.6, 0),
          pintura
            ..color = const Color(0xFF263D28).withValues(alpha: visibilidad)
            ..strokeWidth = 2);
      return;
    }
    canvas.drawOval(
        Rect.fromCenter(center: centro, width: 9, height: 10),
        pintura
          ..color = const Color(0xFFFFE4A1).withValues(alpha: visibilidad));
    canvas.drawOval(
        Rect.fromCenter(
            center: centro.translate(.3, .45), width: 3.9, height: 6),
        pintura
          ..color = const Color(0xFF152920).withValues(alpha: visibilidad));
    canvas.drawCircle(centro.translate(-.8, -1.1), .92,
        pintura..color = Colors.white.withValues(alpha: visibilidad));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final demora = estado["local"] == true
        ? 0.0
        : min(.12, DateTime.now().difference(recibido).inMilliseconds / 1000);
    final escala = size.width / 1000;
    final suelo = _suelo(size);
    final activo = estado['estado'] == 'jugando' && estado['pausada'] != true;
    final jugadores = estado['jugadores'] as List? ?? [];
    final indicePropio =
        jugadores.indexWhere((j) => j['identificador'] == propio);
    final espera = esperando ? max(0.0, pulsos.value - inicioEspera) : null;
    if (estado['modo'] == 'vuelo' || estado['modo'] == 'vibora') {
      final j = indicePropio < 0 ? null : jugadores[indicePropio] as Map;
      final t = espera ??
          (estado['tiempo_carrera'] as num).toDouble() + (activo ? demora : 0);
      final mundo = (j?['distancia'] as num? ?? 140).toDouble();
      if (j == null) return;
      if (estado['modo'] == 'vibora') {
        tablero(canvas, size, j);
        return;
      }
      cieloPtero(canvas, size, mundo, t);
      final zoom = size.width / 805;
      final u = size.height / 300;
      final reposo = estado['estado'] == 'espera';
      final salida = reposo
          ? 0.0
          : estado['estado'] == 'cuenta'
              ? (1 - (estado['cuenta'] as num) / 3).clamp(0.0, 1.0)
              : 1.0;
      final x = size.width * (.5 - .28 * salida);
      final base = size.height * .69;
      if (salida < 1) {
        final cx = size.width * (.5 - salida * .76);
        roca(canvas, cx - 105 * escala, base + size.height * .34, 210 * escala,
            size.height * .34);
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset(cx, base),
                width: 165 * escala,
                height: 17 * escala),
            Paint()..color = const Color(0xff769860));
      }
      var alerta = false;
      for (final o in estado['obstaculos']) {
        if (esperando) continue;
        final dx = (o['mundo'] as num) - mundo;
        if (dx > 0 && dx < 125) alerta = true;
        final px = x + dx * zoom;
        final ancho = (o["ancho"] as num? ?? 28) * zoom;
        final y = (300 - (o['centro'] as num)) * u;
        final radio = (o['radio'] as num? ?? 70) * u;
        if (o['cristal'] == true) {
          for (final lado in [-1, 1]) {
            final punta = y + lado * (radio + 1);
            final extremo = lado < 0 ? -10.0 : size.height + 10;
            canvas.drawRect(
                Rect.fromLTRB(px, min(extremo, punta + lado * 20), px + ancho,
                    max(extremo, punta + lado * 20)),
                Paint()..color = const Color(0xff934d71));
            canvas.drawPath(
                Path()
                  ..moveTo(px - 4, punta + lado * 22)
                  ..lineTo(px + ancho / 2, punta)
                  ..lineTo(px + ancho + 4, punta + lado * 22)
                  ..close(),
                Paint()..color = const Color(0xffffdc8b));
          }
          continue;
        }
        risco(canvas, Rect.fromLTRB(px, -10, px + ancho, y - radio),
            o['movil'] == true);
        risco(
            canvas,
            Rect.fromLTRB(px, y + radio, px + ancho, size.height + 10),
            o['movil'] == true);
      }
      final toque = t - ultimoToque;
      final asustado = esperando && toque >= 0 && toque < 1.4;
      final salto = asustado ? sin(pi * toque / 1.4) * 90 : 0;
      final escalaAve =
          1.65 * escala * (1 - salida) + min(zoom * 1.14, u * 1.16) * salida;
      final y = (base - 15 * escalaAve + sin(t * 3) * escala) * (1 - salida) +
          (300 - (j['altura'] as num)) * u * salida -
          salto * u -
          34 * escala * sin(pi * salida);
      ptero(canvas, Offset(x, y), escalaAve, t, asustado || alerta,
          posado: reposo && !asustado);
      if (asustado) corazon(canvas, Offset(x + 27, y - 22), 1 - toque / 1.4);
      return;
    }
    if (espera != null) {
      final ambiente = fauna.clima.en(espera);
      paisaje(canvas, size, suelo, 0, espera, ambiente);
      huellasDelSuelo(canvas, size, suelo, ambiente);
      aguaDelSuelo(canvas, size, suelo, 0, ambiente, espera);
      raptorEnEspera(canvas, size, suelo, espera,
          colores[max(0, indicePropio) % colores.length]);
      gotas(canvas, size, suelo, espera, ambiente);
      return;
    }

    double velocidad(Map jugador) => activo && jugador['vivo'] == true
        ? (jugador['velocidad_x'] as num? ?? 0).toDouble()
        : 0;
    double posicion(Map jugador) => max(
        0.0,
        (jugador['distancia'] as num? ?? 140).toDouble() +
            demora * velocidad(jugador));

    final miJugador = indicePropio < 0 ? null : jugadores[indicePropio] as Map;
    final mundo = miJugador == null ? 140.0 : posicion(miJugador);
    final foco = miJugador == null
        ? 250.0
        : (253 + velocidad(miJugador) * .25).clamp(170.0, 365.0);
    final camara = mundo - foco;
    final tiempoCarrera = (estado['tiempo_carrera'] as num? ?? 0).toDouble();
    final t = tiempoCarrera + (activo ? demora : 0);
    final ambiente = climaCarrera.en(t);
    paisaje(canvas, size, suelo, camara, t, ambiente);
    aguaDelSuelo(canvas, size, suelo, camara, ambiente, t);

    final obstaculos = estado['obstaculos'] as List? ?? [];
    for (final obstaculo in obstaculos) {
      final x =
          ((obstaculo['mundo'] as num? ?? obstaculo['x'] as num) - camara) *
              escala;
      if (x < -42 * escala || x > size.width) continue;
      roca(canvas, x, suelo, (obstaculo['ancho'] as num) * escala,
          (obstaculo['alto'] as num) * escala);
    }
    if (jugadores.isEmpty) {
      canvas.save();
      canvas.translate(foco * escala, suelo);
      canvas.scale(escala * 1.09, escala * 1.15);
      raptor(canvas, colores.first, 0);
      canvas.restore();
    }
    for (final local in [false, true]) {
      for (var i = 0; i < jugadores.length; i++) {
        final jugador = jugadores[i] as Map;
        if ((i == indicePropio) != local) continue;
        final lugar = (posicion(jugador) - camara) * escala;
        if (lugar < -100 * escala || lugar > size.width + 100 * escala) {
          continue;
        }
        final vivo = jugador['vivo'] == true;
        var altura = (jugador['altura'] as num? ?? 0).toDouble();
        final impulso = (jugador['impulso'] as num? ?? 0).toDouble();
        final seMueve = vivo && jugador['en_pausa'] != true && activo;
        if (seMueve && (altura > 0 || impulso > 0)) {
          altura = max(0, altura + impulso * demora - 540 * demora * demora);
        }
        final color =
            vivo ? colores[i % colores.length] : const Color(0xFF909286);
        final frente = jugador['hacia_derecha'] == false ? -1.0 : 1.0;
        final piso = suelo - altura * escala - (local ? 0 : 3 + i % 3 * 4);
        final sombra = Paint()..color = const Color(0x4D11201A);
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset(lugar, suelo - 1),
                width: 68 * escala,
                height: 5),
            sombra);
        canvas.save();
        canvas.translate(lugar - frente * 24 * escala, piso);
        final agachado = vivo && altura == 0 && jugador['agachado'] == true;
        canvas.scale(frente * escala * 1.09, escala * (agachado ? .68 : 1.15));
        raptor(canvas, color, posicion(jugador) / 12 + i,
            ritmo: seMueve && altura == 0
                ? min(1.0, velocidad(jugador).abs() / 215)
                : 0,
            enAire: vivo ? min(1.0, altura / 62) : 0);
        canvas.restore();
        if (jugadores.length > 1) {
          final nombre = TextPainter(
            text: TextSpan(
                text: jugador['nombre'] as String?,
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: vivo ? color : Colors.white60,
                    shadows: const [Shadow(blurRadius: 5)])),
            maxLines: 1,
            ellipsis: '…',
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 78);
          nombre.paint(canvas,
              Offset(lugar - nombre.width / 2, piso - 106 * escala - 9));
          nombre.dispose();
        }
      }
    }
    gotas(canvas, size, suelo, t, ambiente);
  }

  @override
  bool shouldRepaint(covariant _Dibujo anterior) =>
      !identical(estado, anterior.estado) ||
      propio != anterior.propio ||
      esperando != anterior.esperando ||
      inicioEspera != anterior.inicioEspera ||
      ultimoToque != anterior.ultimoToque;
}
