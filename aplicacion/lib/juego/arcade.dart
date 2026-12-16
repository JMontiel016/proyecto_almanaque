import 'dart:math';
import 'package:flutter/material.dart';

void ptero(Canvas c, Offset centro, double escala, double t, bool susto,
    {bool posado = false}) {
  c.save();
  c.translate(centro.dx, centro.dy);
  c.scale(escala);
  final pincel = Paint();
  void forma(Color tono, List<double> pts) {
    final ruta = Path()..moveTo(pts[0], pts[1]);
    for (int i = 2; i < pts.length; i += 2) {
      ruta.lineTo(pts[i], pts[i + 1]);
    }
    c.drawPath(ruta..close(), pincel..color = tono);
  }

  const miel = Color(0xffffbd56),
      coral = Color(0xffe96239),
      sombra = Color(0xff863b31);
  final ala = posado ? 9 + sin(t * 3) * 1.6 : sin(t * (susto ? 22 : 12)) * 24;
  if (posado) {
    for (final x in [-9.0, 3.0]) {
      c.drawLine(
          Offset(x, 6),
          Offset(x, 15),
          Paint()
            ..color = sombra
            ..strokeWidth = 3);
      c.drawLine(
          Offset(x - 2, 15),
          Offset(x + 6, 15),
          Paint()
            ..color = miel
            ..strokeWidth = 3);
    }
  }
  forma(sombra, [0, 0, 12, ala - 9, 34, ala - 15, 16, ala + 2, 9, 5]);
  forma(miel, [-30, 6, 6, -8, 16, 3, 3, 10, -13, 8]);
  forma(coral, [-8, -24, 13, -15, 21, -6, 8, 1]);
  c.drawCircle(const Offset(13, -7), 10, pincel);
  forma(miel, [17, -11, 40, -3, 16, -2]);
  forma(sombra, [16, -2, 36, -2, 16, susto ? 7 : 1]);
  forma(coral,
      [6, 2, -14, ala - 9, -43, ala - 15, -25, ala + 1, -18, ala, -9, 8]);
  forma(miel, [6, 2, -14, ala - 9, -43, ala - 15, -15, ala - 5]);
  if (posado && t % 3.4 < .14) {
    c.drawLine(
        const Offset(11, -9),
        const Offset(19, -9),
        Paint()
          ..color = sombra
          ..strokeWidth = 2);
    c.restore();
    return;
  }
  c.drawCircle(
      const Offset(15, -9), susto ? 6 : 4, pincel..color = Colors.white);
  c.drawCircle(const Offset(16, -9), 2.6, pincel..color = Colors.black87);
  c.restore();
}

void serpiente(Canvas c, Offset centro, double r, bool cabeza) {
  c.drawCircle(centro, r, Paint()..color = const Color(0xff21553f));
  c.drawCircle(centro.translate(0, -r * .12), r * .91,
      Paint()..color = Color(cabeza ? 0xffe2fa76 : 0xff77d784));
  if (cabeza) {
    for (final x in [-.38, .38]) {
      final ojo = centro.translate(x * r, -r * .27);
      c.drawCircle(ojo, r * .3, Paint()..color = Colors.white);
      c.drawCircle(ojo, r * .17, Paint()..color = Colors.black);
    }
  }
}

class Portada extends CustomPainter {
  final int indice;
  Portada(this.indice);
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final centro = Offset(w * .72, h * .39);
    c.drawCircle(centro, w * .195, Paint()..color = const Color(0x33fff2bf));
    if (indice == 1) {
      ptero(c, centro, w / 213, .4, false);
    } else {
      for (int i = 7; i >= 0; i--) {
        serpiente(
            c,
            centro.translate((3 - i) * w * .043, sin(i * .85) * h * .11),
            w * (i == 0 ? .071 : .042),
            i == 0);
      }
    }
  }

  @override
  bool shouldRepaint(Portada old) => old.indice != indice;
}

void tablero(Canvas c, Size size, Map j) {
  c.drawRect(Offset.zero & size, Paint()..color = const Color(0xff081614));
  final w = j['ancho'] as int? ?? 18, h = j['alto'] as int? ?? 12;
  final u = min(size.width / (w + 1), size.height / (h + 1));
  c.save();
  c.translate((size.width - u * w) / 2, (size.height - u * h) / 2);
  final borde = Rect.fromLTWH(-2, -2, w * u + 4, h * u + 4);
  c.drawRect(borde, Paint()..color = const Color(0xff48d7f7));
  final celda = Paint();
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      c.drawRect(Rect.fromLTWH(x * u, y * u, u + .2, u + .2),
          celda..color = Color((x + y).isEven ? 0xff102922 : 0xff132f28));
    }
  }
  final cabeza = j['cola'][0] as List;
  final rumbo = j['rumbo'] as int? ?? 1;
  final siguiente =
      ((cabeza[1] - (rumbo.abs() == 2 ? rumbo ~/ 2 : 0)) % h) * w +
          (cabeza[0] + (rumbo.abs() == 1 ? rumbo : 0)) % w;
  for (final n in j['muros'] ?? []) {
    final r = Rect.fromLTWH((n % w) * u, (n ~/ w) * u, u, u).deflate(.6);
    final alerta = siguiente == n;
    final borde = alerta ? Colors.white : const Color(0xffff8b43);
    c.drawRect(r, celda..color = borde);
    c.drawRect(
        r.deflate(.10 * u),
        celda
          ..color = alerta ? const Color(0xffd23026) : const Color(0xff491e21));
    c.drawLine(
        r.bottomLeft.translate(.18 * u, -.18 * u),
        r.topRight.translate(-.18 * u, .18 * u),
        Paint()
          ..color = borde
          ..strokeWidth = u * .16);
    if (alerta) {
      c.drawRect(
          r.inflate(1),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke);
    }
  }
  if (j['muros'] != null) {
    for (final x in [-1.0, w * u + 1]) {
      c.drawLine(
          Offset(x, 0),
          Offset(x, h * u),
          Paint()
            ..strokeWidth = 3
            ..color = const Color(0xff48d7f7));
    }
  }
  Offset centro(List celda) => Offset((celda[0] + .5) * u, (celda[1] + .5) * u);
  final fruta = centro(j['fruta']);
  c.drawCircle(fruta, u * .62, Paint()..color = const Color(0x55ff6655));
  for (final x in [-.13, .13]) {
    c.drawOval(
        Rect.fromCenter(
            center: fruta.translate(u * x, u * .05),
            width: u * .57,
            height: u * .72),
        Paint()..color = const Color(0xffff494a));
  }
  c.drawCircle(fruta.translate(-u * .18, -u * .1), u * .078,
      Paint()..color = Colors.white70);
  c.drawCircle(fruta.translate(u * .15, -u * .35), u * .14,
      Paint()..color = Colors.lime);
  final cola = j['cola'] as List;
  final anterior = j['anterior'] as List? ?? cola;
  final fase = (j['fraccion'] as num? ?? 1).toDouble();
  c.clipRect(Rect.fromLTWH(0, 0, w * u, h * u));
  for (int i = cola.length - 1; i >= 0; i--) {
    final fin = centro(cola[i]);
    var inicio = centro(anterior[min(i, anterior.length - 1)]);
    if ((fin.dx - inicio.dx).abs() > 2 * u) {
      inicio = inicio.translate(fin.dx > inicio.dx ? w * u : -w * u, 0);
    }
    if ((fin.dy - inicio.dy).abs() > 2 * u) {
      inicio = inicio.translate(0, fin.dy > inicio.dy ? h * u : -h * u);
    }
    final punto = Offset.lerp(inicio, fin, fase)!;
    final radio = u * (i == 0 ? .57 : .51);
    serpiente(c, punto, radio, i == 0);
    if (punto.dy < u) {
      serpiente(c, punto.translate(0, h * u), radio, i == 0);
    }
    if (punto.dy > (h - 1) * u) {
      serpiente(c, punto.translate(0, -h * u), radio, i == 0);
    }
    if (punto.dx < u) serpiente(c, punto.translate(w * u, 0), radio, i == 0);
    if (punto.dx > (w - 1) * u) {
      serpiente(c, punto.translate(-w * u, 0), radio, i == 0);
    }
  }
  c.restore();
}

void cieloPtero(Canvas c, Size s, double mundo, double t) {
  final w = s.width, h = s.height;
  c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xff284878),
              Color(0xffde8276),
              Color(0xffffcb83)
            ]).createShader(Offset.zero & s));
  c.drawCircle(Offset(w * .76, h * .32), h * .16,
      Paint()..color = const Color(0xffffdfa1));
  for (int i = 0; i < 5; i++) {
    final x = ((i * .27 - mundo / 18000 - t * .009) % 1.3 - .15) * w;
    final y = (.15 + .08 * (i % 3)) * h;
    c.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w * .21, height: h * .039),
        Paint()..color = Colors.white24);
    c.drawCircle(
        Offset(x, y - h * .02), h * .038, Paint()..color = Colors.white24);
  }
  for (int i = 0; i < 3; i++) {
    final p = Path()..moveTo(0, h);
    for (int k = 0; k <= 80; k++) {
      final phase = k * .21 + mundo * (i + 1) * .001;
      p.lineTo(w * k / 80,
          h * (.68 + i * .11 - .11 * sin(phase + i) - .055 * cos(phase * 2.4)));
    }
    p.lineTo(w, h);
    c.drawPath(
        p..close(),
        Paint()
          ..color = [
            const Color(0xffad6361),
            const Color(0xff69435b),
            const Color(0xff302f4a)
          ][i]);
  }
}

void risco(Canvas c, Rect r, bool movil) {
  final color = movil ? const Color(0xfffb8953) : const Color(0xff68ded4);
  final borde = r.top < 0 ? r.bottom : r.top;
  final ancho = r.width;
  c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)),
      Paint()..color = const Color(0xff192d43));
  c.drawPath(
      Path()
        ..moveTo(r.left, r.bottom)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.bottom)
        ..close(),
      Paint()..color = const Color(0xff355772));
  c.drawRect(Rect.fromLTWH(r.left + ancho * .18, r.top, ancho * .24, r.height),
      Paint()..color = Colors.white24);
  c.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(r.center.dx, borde), width: ancho + 5, height: 6),
          const Radius.circular(3)),
      Paint()..color = color);
}
