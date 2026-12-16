// Convierte el seguimiento de cámara en entradas del motor y sincroniza la sala con el ESP32.
import 'dart:async';
import 'dart:math';
import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart';
import 'package:camera/camera.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../juego/motor.dart';
import 'conexion.dart';
import 'postura.dart';
import 'kinex.dart' as red;

class Local extends Conexion {
  final escena = ValueNotifier<Map<String, dynamic>>({});
  late Motor motor;
  late Postura postura;
  late String modo, nombre;
  late Ticker reloj;
  final cronometro = Stopwatch()..start();
  String fase = 'espera';
  double cuenta = 3;
  int ultimo = 0, ultimoPanel = 0, ultimaPose = -1000;
  bool pausa = false, salto = false, finalizado = false;
  bool get mano => modo != 'dino';
  bool sinSeguimiento(int ahora) => mano
      ? !postura.listo || ahora - ultimaPose > 200
      : ahora - ultimaPose > 450;
  String get clave => 'nivel.${nombre.toLowerCase()}';
  @override
  Future<void> abrir(
      String servidor, String nombre, String identidad, String codigo,
      [String modo = 'dino']) async {
    this.modo = modo;
    this.nombre = nombre;
    identificador = administrador = 'yo';
    postura = Postura(modo);
    unawaited(postura.prepararMano());
    motor = Motor(modo);
    reloj = Ticker(pulso);
    final prefs = await SharedPreferences.getInstance();
    if (cerrado) return;
    if (modo == 'vibora') motor = Motor(modo, nivel: prefs.getInt(clave) ?? 1);
    unawaited(verificar());
    monitor = Timer.periodic(const Duration(seconds: 2), (_) => verificar());
    detectorListo = true;
    publicar(true);
    reloj.start();
  }

  Timer? monitor;
  int contacto = -5000;
  Future<void> verificar() async {
    final ok = await red.sala(modo, {
          ...marca,
          'estado': pausa && fase == 'jugando' ? 'pausa' : fase
        }) !=
        null;
    if (cerrado) return;
    if (ok) contacto = cronometro.elapsedMilliseconds;
    actualizarRed();
  }

  void actualizarRed() {
    final activa = cronometro.elapsedMilliseconds - contacto < 3800;
    if (activa == conectado) return;
    conectado = activa;
    ultimaPose = -1000;
    salto = false;
    motor.giros.clear();
    limpiarVision();
    publicar(true);
  }

  Future<void> cuadro(CameraImage imagen, CameraDescription sensor) async {
    final p = postura;
    await p.detectar(imagen, sensor);
    if (cerrado || !conectado || p != postura) return;
    silueta.value = p.dibujo;
    if (mano && !p.listo) {
      motor.giros.clear();
      motor.impulso = 0;
    }
    if (p.listo) {
      ultimaPose = cronometro.elapsedMilliseconds;
      if (fase == 'jugando' && !pausa) {
        salto |= p.salto;
        if (modo == 'vibora') motor.girar(p.orden.toInt());
      }
    }
    if (vision.value['mensaje'] != p.mensaje ||
        vision.value['listo'] != p.listo) {
      vision.value = {
        'listo': p.listo,
        'mensaje': p.mensaje,
        'estado_corporal': p.listo ? 'seguido' : 'fuera'
      };
    }
  }

  @override
  void accion(String nombre) {
    if (nombre == 'calibrar') {
      postura = Postura(modo);
      ultimaPose = -1000;
      limpiarVision();
      return;
    }
    if (nombre != 'iniciar' && nombre != 'reintentar') return;
    if (!conectado || sinSeguimiento(cronometro.elapsedMilliseconds)) return;
    motor = Motor(modo,
        nivel: modo == 'vibora' && !motor.completo ? motor.nivel : 1);

    error = '';
    fase = 'cuenta';
    cuenta = 3;
    finalizado = false;
    salto = false;
    publicar(true);
  }

  void pulso(Duration tiempo) {
    final ahora = cronometro.elapsedMilliseconds;
    double dt = min(.06, (tiempo.inMicroseconds - ultimo) / 1e6);
    ultimo = tiempo.inMicroseconds;
    actualizarRed();
    final perdida = !conectado || sinSeguimiento(ahora);
    if (perdida) salto = false;
    if (perdida && mano) {
      motor.giros.clear();
      motor.impulso = 0;
    }
    if (perdida && vision.value['listo'] == true) {
      vision.value = {'listo': false, 'mensaje': 'Volvé al encuadre'};
      silueta.value = {};
    }
    final cambio = pausa != perdida;
    pausa = perdida;
    if (fase == 'espera' || fase == 'terminada' || pausa) {
      if (cambio) publicar(true);
      return;
    }
    if (fase == 'cuenta') {
      cuenta -= dt;
      if (cuenta <= 0) {
        fase = 'jugando';
        if (modo == 'vibora') {
          motor.girar(postura.orden.toInt());
        }
        cuenta = 0;
      }
      publicar(cuenta == 0 || cambio);
      return;
    }
    final nivel = motor.nivel;
    motor.agachado = postura.agachado;
    while (dt > 0 && !motor.fin) {
      final paso = min(dt, 1 / 60);
      motor.avanzar(paso, postura.orden, salto: salto);
      salto = false;
      dt -= paso;
    }
    if (motor.fin) {
      fase = 'terminada';
    }
    if (modo == 'vibora' && (nivel != motor.nivel || motor.completo)) {
      final siguiente = motor.completo ? 1 : motor.nivel;
      SharedPreferences.getInstance()
          .then((prefs) => prefs.setInt(clave, siguiente));
      if (!motor.fin) {
        fase = 'cuenta';
        cuenta = 2;
      }
    }
    publicar(cambio || motor.fin || nivel != motor.nivel);
    if (motor.fin) guardar();
  }

  void publicar(bool forzar) {
    final j = {
      ...motor.datos(),
      'identificador': 'yo',
      'nombre': nombre,
      'rastreado': !pausa,
      'listo': false
    };
    estado = {
      'local': true,
      'modo': modo,
      'estado': fase,
      'cuenta': cuenta,
      'jugadores': [j],
      'tiempo_carrera': motor.tiempo,
      'pausada': pausa && fase != 'espera',
      'obstaculos': motor.obstaculos
    };
    escena.value = estado;
    if (forzar || cronometro.elapsedMilliseconds - ultimoPanel >= 150) {
      ultimoPanel = cronometro.elapsedMilliseconds;
      avisar();
    }
  }

  Map<String, dynamic> get marca => {
        'nombre': nombre,
        'puntos': motor.puntos,
        'avance': motor.avance,
        'nivel': motor.nivel
      };
  void guardar() {
    if (finalizado || motor.puntos <= 0) return;
    finalizado = true;
    unawaited(registrar(marca));
  }

  Future<void> registrar(Map resultado) async {
    for (int i = 0; i < 3; i++) {
      try {
        await red.consulta('marca/app/$modo', resultado);
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    if (!cerrado && fase == 'terminada') {
      error = 'No se pudo guardar el puntaje. Revisá el Wi-Fi.';
      avisar();
    }
  }

  @override
  void dispose() {
    guardar();
    monitor?.cancel();
    reloj.dispose();
    escena.dispose();
    super.dispose();
  }
}
