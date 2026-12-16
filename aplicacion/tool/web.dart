// index.html llama a kinex por cuadro. Un modo nuevo inicializa la partida.
import 'dart:js_interop';
import 'dart:math';
import 'dart:convert';
import 'package:kinex32/juego/motor.dart';

@JS('kinex')
external set kinex(JSFunction value);
late Motor motor;

String frame(String mode, double dt, int order, bool jump, int level) {
  if (mode.isNotEmpty) motor = Motor(mode, nivel: level, web: true);
  if (motor.modo == 'vibora' && order != 0) motor.girar(order);
  final before = motor.nivel;
  while (dt > 0 && !motor.fin && before == motor.nivel) {
    final step = min(dt, 1 / 60);
    motor.avanzar(step, order.toDouble(), salto: jump);
    jump = false;
    dt -= step;
  }
  return jsonEncode({
    ...motor.datos(),
    'muros': motor.muros.toList(),
    'obstaculos': motor.obstaculos
  });
}

void main() {
  kinex = frame.toJS;
}
