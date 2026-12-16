import 'dart:math';
import 'package:flutter/material.dart';

const acentos = [Color(0xffc0fa69), Color(0xffffad64), Color(0xff61f0d1)];
const sprites = [
  [
    '                  #########  ',
    '                ############ ',
    '               ###  #########',
    '               ###  #########',
    '              ###############',
    '              ###### # # # # ',
    '             ######          ',
    '            ######### # # #  ',
    '           ################  ',
    '          ############       ',
    '         ###########         ',
    '#       ###############      ',
    '##    ##############  #      ',
    ' ##################          ',
    '  ###############            ',
    '    #############            ',
    '      ###########            ',
    '       ####  ####            ',
    '       ###    ###            ',
    '      ###     ##             ',
    '      ##      ##             ',
    '      ####    ####           ',
  ],
  [
    '####                            ',
    ' #######                        ',
    '  ##########          ##        ',
    '    ##########         ####     ',
    '      ##########       ## ##    ',
    '        #########     #######   ',
    '         #########   ###########',
    '            #############       ',
    '        ###############         ',
    '   #################            ',
    '#########   #######             ',
    '           ######               ',
    '         ######                 ',
    '        ####                    ',
    '       ##                       ',
  ],
  [
    '     #############     ',
    '   #################   ',
    '  ###################  ',
    '  ####           ####  ',
    '  ####    ###### ####  ',
    '  ####   ###  ## ####  ',
    '  ####   ###  ## ####  ',
    '  ####   ####### ####  ',
    '  ####    #####  ####  ',
    '  ####      #    ####  ',
    '  ####     # #   ####  ',
    '  ####           ####  ',
    '  ###################  ',
    '   #################   ',
    '     #############     ',
  ]
];

class Cartel extends StatefulWidget {
  final int indice;
  final bool animar;
  const Cartel(this.indice, {super.key, required this.animar});
  @override
  State<Cartel> createState() => _Cartel();
}

class _Cartel extends State<Cartel> with SingleTickerProviderStateMixin {
  late final AnimationController tiempo =
      AnimationController(vsync: this, duration: const Duration(seconds: 30));
  @override
  void initState() {
    super.initState();
    if (widget.animar) tiempo.repeat();
  }

  @override
  void dispose() {
    tiempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(painter: _Paisaje(widget.indice, tiempo)));
}

class _Paisaje extends CustomPainter {
  final int indice;
  final Animation<double> tiempo;
  _Paisaje(this.indice, this.tiempo) : super(repaint: tiempo);
  @override
  bool shouldRepaint(_Paisaje old) =>
      old.indice != indice || old.tiempo != tiempo;
  @override
  void paint(Canvas c, Size size) {
    final t = tiempo.value * 30;
    final color = acentos[indice];
    final p = Paint()..isAntiAlias = false;
    c.save();
    c.scale(size.width / 400, size.height / 200);
    void bloque(double x, double y, double w, double h, Color col) =>
        c.drawRect(Rect.fromLTWH(x, y, w, h), p..color = col);
    const fondo = Color(0xff0b1415);
    const caja = Rect.fromLTWH(0, 0, 400, 200);
    c.drawRect(
        caja,
        Paint()
          ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0xff101d25),
                [
                  const Color(0xff60855a),
                  const Color(0xffb45c44),
                  const Color(0xff16746e)
                ][indice],
                fondo
              ]).createShader(caja));
    for (int k = 0; k < 36; k++) {
      bloque((k * 199 - t * 4) % 400, (k * 41 % 94).toDouble(), 1.5, 1.5,
          Colors.white38);
    }
    for (int y = -60; y < 60; y++) {
      if (y > 0 && y % 9 < 1 + y ~/ 18) continue;
      final r = sqrt(3600 - y * y);
      bloque(298 - r, 92.0 + y, r * 2, 1.1, color.withValues(alpha: .48));
    }
    for (int j = 0; j < 3; j++) {
      for (int x = 0; x < 400; x += 4) {
        final a = (x + t * 8 * (1 + j)) / 25;
        final h = 97 +
            j * 25 +
            sin(a * .63 + 2 * j) * 19 +
            sin(a * 1.82) * 10 +
            sin(a * 4) * 4;
        bloque(x.toDouble(), h, 4.1, 200 - h,
            Color.lerp(fondo, color, .19 - j * .07)!);
      }
    }
    bloque(0, 157, 400, 43, fondo);
    for (int k = 0; k < 5; k++) {
      bloque(0, 157.0 + k * k * 2.6, 400, 1, color.withValues(alpha: .35));
    }
    for (int k = -14; k <= 14; k++) {
      final x = 200 + (k - t % 1) * 18;
      c.drawLine(
          Offset(x, 157),
          Offset(200 + (x - 200) * 2.8, 200),
          p
            ..color = color.withValues(alpha: .18)
            ..strokeWidth = 1);
    }
    final sprite = sprites[indice];
    final paso = indice == 1
        ? 4.4
        : indice == 0
            ? 4.35
            : 5.0;
    final dy = indice == 0 ? sin(t * 9).abs() * 4 : sin(t * 3) * 7;
    for (int y = 0; y < sprite.length; y++) {
      for (int x = 0; x < sprite[y].length; x++) {
        if (sprite[y][x] == ' ') continue;
        final pie =
            indice == 0 && y > 17 ? (x < 12 ? 1 : -1) * sin(t * 9) * 6 : 0;
        final ala = indice == 1 && x < 16 ? (16 - x) * sin(t * 6) * 1.25 : 0;
        final xx = 293 + (x - sprite[y].length / 2) * paso + pie;
        final yy =
            (indice == 0 ? 157 : 132) - (sprite.length - y) * paso - dy + ala;
        bloque(xx + 3, yy + 4, paso + .3, paso + 1, fondo);
        bloque(xx, yy, paso + .4, paso + 1,
            Color.lerp(Colors.white, color, .52 + y * .022)!);
      }
    }
    c.drawRect(
        caja,
        Paint()
          ..shader = const LinearGradient(colors: [
            Color(0xfa06100f),
            Color(0xb907110f),
            Colors.transparent
          ], stops: [
            0,
            .34,
            .68
          ]).createShader(caja));
    for (int y = 0; y < 200; y += 4) {
      bloque(0, y.toDouble(), 400, .8, Colors.black12);
    }
    c.restore();
  }
}
