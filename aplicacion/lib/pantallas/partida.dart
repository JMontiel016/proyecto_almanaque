import 'red.dart';
import '../servicios/local.dart';
// La partida de Kinex32 usa Local para analizar movimientos en el teléfono.
import 'dart:async'; // Operaciones de cámara serializadas.
import 'dart:math'; // Frecuencia adaptable a la latencia.
import 'package:flutter/material.dart'; // Controles y lienzo.
import 'package:flutter/services.dart'; // Orientación vertical del sensor.
import 'package:camera/camera.dart'; // Preview y flujo de cuadros.
import 'invitacion.dart'; // Única forma de invitar: QR propio.
import '../servicios/conexion.dart'; // Red autoritativa Python.
import '../servicios/conversor_camara.dart'; // Compresión fuera de la interfaz.
import '../juego/escenario.dart'; // Animación independiente de cámara.

class Partida extends StatefulWidget {
  final String nombre, servidor, identidad, codigo, modo;
  const Partida(
      {super.key,
      required this.nombre,
      required this.servidor,
      required this.identidad,
      required this.codigo,
      this.modo = 'dino'});
  @override
  State<Partida> createState() => _EstadoPartida();
}

class _EstadoPartida extends State<Partida> with WidgetsBindingObserver {
  late final Conexion enlace = widget.codigo.isEmpty ? Local() : Conexion();
  late final conversor = ConversorCamara(); // Un solo hilo para toda la sesión.
  CameraController? camara;
  List<CameraDescription> dispositivos = [];
  Future<void> operaciones =
      Future.value(); // Abrir, cerrar y cambiar nunca se superponen.
  String get modo => enlace.estado['modo'] as String? ?? widget.modo;
  bool visible = true,
      convirtiendo = false,
      cambiando = false,
      invitando = false;
  bool preparado =
      false; // No reabre por el diálogo de permisos durante la primera carga.
  int seleccion = 0, generacion = 0;
  DateTime ultimoCuadro = DateTime.fromMillisecondsSinceEpoch(0);
  String errorCamara = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    preparar();
  }

  Future<void> preparar() async {
    try {
      await Future.wait<void>([
        enlace.abrir(widget.servidor, widget.nombre, widget.identidad,
            widget.codigo, widget.modo),
        prepararCamara(),
      ], eagerError: true);
    } catch (error) {
      if (mounted) setState(() => errorCamara = 'No se pudo preparar: $error');
    }
  }

  Future<void> prepararCamara() async {
    await Future.wait<void>([
      if (enlace is! Local) conversor.iniciar(),
      availableCameras().then((camaras) => dispositivos = camaras),
    ]);
    if (!mounted) return;
    if (dispositivos.isEmpty) throw StateError('No hay cámara disponible.');
    final frontal = dispositivos
        .indexWhere((c) => c.lensDirection == CameraLensDirection.front);
    seleccion = frontal < 0 ? 0 : frontal;
    await programarCamara();
    preparado = true;
    if (mounted && visible && camara == null) await programarCamara();
  }

  Future<void> programarCamara() {
    final turno = ++generacion;
    operaciones = operaciones.then((_) async {
      final anterior = camara;
      camara = null; // Retira el preview antes de liberar la textura.
      if (mounted) setState(() {});
      if (anterior != null) {
        if (anterior.value.isStreamingImages) await anterior.stopImageStream();
        await anterior.dispose(); // Cierra antes de abrir otro sensor.
      }
      if (!mounted || !visible || turno != generacion || dispositivos.isEmpty) {
        return;
      }
      final controlador = CameraController(dispositivos[seleccion],
          usaMano ? ResolutionPreset.low : ResolutionPreset.medium,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup
              .yuv420); // El encuadre usa una textura nativa y el análisis recibe un JPEG pequeño.
      try {
        await controlador.initialize();
        await controlador.lockCaptureOrientation(DeviceOrientation.portraitUp);
        if (!mounted || !visible || turno != generacion) {
          await controlador.dispose();
          return;
        }
        camara = controlador;
        await controlador.startImageStream(
            (cuadro) => recibirCuadro(cuadro, controlador, turno));
        if (mounted) setState(() => errorCamara = '');
      } catch (error) {
        if (identical(camara, controlador)) camara = null;
        await controlador.dispose();
        rethrow;
      }
    }).catchError((Object error) {
      if (mounted) {
        setState(() => errorCamara =
            'Cámara: $error. Revisá el permiso de cámara en Android.');
      }
    });
    return operaciones;
  }

  // Durante una inferencia solo guardamos la imagen más reciente.
  CameraImage? reciente;
  int turnoReciente = -1;
  final edadReciente = Stopwatch();
  bool get usaMano => enlace is Local && widget.modo != 'dino';

  Future<void> recibirCuadro(
      CameraImage cuadro, CameraController origen, int turno) async {
    if (!mounted ||
        !visible ||
        invitando ||
        enlace.ocupado ||
        !enlace.detectorListo ||
        !enlace.conectado ||
        !identical(camara, origen) ||
        turno != generacion) {
      return;
    }
    if (convirtiendo) {
      if (usaMano) {
        reciente = cuadro;
        turnoReciente = turno;
        edadReciente
          ..reset()
          ..start();
      }
      return;
    }
    final ahora = DateTime.now();
    final intervalo = usaMano
        ? 0
        : 33; // Mantiene el ritmo de la cámara sin acumular cuadros.
    if (ahora.difference(ultimoCuadro).inMilliseconds < intervalo) return;
    ultimoCuadro = ahora;
    convirtiendo = true; // Un cuadro en conversión y como máximo uno en red.
    try {
      if (enlace is Local) {
        await (enlace as Local).cuadro(cuadro, origen.description);
        return;
      }
      final bytes = await conversor.convertir(
          cuadro,
          origen.description.sensorOrientation,
          origen.description.lensDirection ==
              CameraLensDirection.front); // Android vertical bloqueado.
      if (mounted && visible && turno == generacion && !invitando) {
        enlace.enviarImagen(bytes);
      }
    } catch (error) {
      if (mounted && turno == generacion) {
        if (enlace is Local) {
          enlace.fallar('Detección: $error');
        } else {
          setState(() => errorCamara = '$error');
        }
      }
    } finally {
      convirtiendo = false;
      final siguiente = reciente;
      reciente = null;
      if (siguiente != null &&
          turnoReciente == turno &&
          edadReciente.elapsedMilliseconds < 40) {
        unawaited(recibirCuadro(siguiente, origen, turno));
      }
    }
  }

  Future<void> cambiarCamara() async {
    if (cambiando || dispositivos.length < 2) return;
    setState(() => cambiando = true);
    seleccion = (seleccion + 1) % dispositivos.length;
    enlace.accion(
        'calibrar'); // La distancia corporal puede cambiar entre sensores.
    enlace.limpiarVision(); // Descarta el estado de la cámara anterior.
    await programarCamara();
    if (mounted) setState(() => cambiando = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.inactive ||
        estado == AppLifecycleState.paused) {
      visible = false;
      programarCamara(); // Cierre en la misma cola que cualquier apertura pendiente.
    } else if (estado == AppLifecycleState.resumed) {
      visible = true;
      if (preparado) programarCamara();
    }
  }

  Future<void> compartir() async {
    invitando = enlace.estado['estado'] != 'jugando';
    await showDialog<void>(
        context: context,
        builder: (_) =>
            Invitacion(servidor: widget.servidor, sala: enlace.sala));
    invitando = false;
  }

  Widget panelCamara() {
    final controlador = camara;
    if (controlador == null || !controlador.value.isInitialized) {
      return Center(
        child: errorCamara.isEmpty
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child:
                        Image.asset('assets/icono.png', height: 76, width: 76)),
                const SizedBox(height: 12),
                const Text('Preparando la cámara…'),
                const SizedBox(height: 12),
                const SizedBox(width: 130, child: LinearProgressIndicator())
              ])
            : Text(errorCamara),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: const Color(0xFF101B17),
        child: Stack(fit: StackFit.expand, children: [
          LayoutBuilder(builder: (_, limites) {
            final proporcion = 1 / controlador.value.aspectRatio;
            final ancho = min(limites.maxWidth, limites.maxHeight * proporcion);
            return Center(
              child: SizedBox(
                width: ancho,
                height: ancho / proporcion,
                child: Stack(fit: StackFit.expand, children: [
                  CameraPreview(controlador),
                  IgnorePointer(
                      child: CustomPaint(painter: Encuadre(enlace.silueta))),
                ]),
              ),
            );
          }),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Center(
              child: ValueListenableBuilder<Map<String, dynamic>>(
                valueListenable: enlace.vision,
                builder: (_, pose, __) {
                  final estado = pose['estado_corporal'];
                  final (icono, etiqueta, color) = switch (estado) {
                    'seguido' => (
                        Icons.check_circle,
                        pose['mensaje'] as String,
                        const Color(0xffbcff83)
                      ),
                    'agachado' => (
                        Icons.arrow_downward,
                        'Agachado',
                        const Color(0xFFFFCF83)
                      ),
                    'aire' => (
                        Icons.arrow_upward,
                        'En el aire',
                        const Color(0xFFFFCF83)
                      ),
                    'piso' => (
                        Icons.check_circle_outline,
                        'En el piso',
                        const Color(0xFFCEF083)
                      ),
                    'calibrando' => (
                        Icons.hourglass_top,
                        'Quedate de pie',
                        Colors.white
                      ),
                    _ => (
                        Icons.center_focus_weak,
                        pose['mensaje'] as String? ??
                            switch (modo) {
                              'vuelo' => 'Mostrá la mano o el puño',
                              'vibora' => 'Mostrá la mano o el puño',
                              _ => 'Mostrá torso y piernas'
                            },
                        Colors.white,
                      ),
                  };
                  final lado = (pose['lado'] as int?) ?? 0;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xEE11231D),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icono, size: 16, color: color),
                        const SizedBox(width: 6),
                        Flexible(
                            child: Text(etiqueta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.w700))),
                        if (lado != 0) ...[
                          const SizedBox(width: 6),
                          Icon(lado < 0 ? Icons.west : Icons.east,
                              size: 16, color: color),
                        ],
                      ]),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: enlace,
      builder: (_, __) {
        final jugadores = enlace.estado['jugadores'] as List? ?? [];
        Map? propio;
        for (final jugador in jugadores) {
          if (jugador['identificador'] == enlace.identificador) {
            propio = jugador as Map;
          }
        }
        final administrador = enlace.identificador.isNotEmpty &&
            enlace.administrador == enlace.identificador;
        final fase = enlace.estado['estado'];
        final espera = fase == 'espera';
        final reintento = propio?['vivo'] == false &&
            (fase == 'jugando' || fase == 'terminada');
        final puedeCalibrar = espera || reintento;
        final todosListos = jugadores.isNotEmpty &&
            jugadores
                .every((j) => j['listo'] == true && j['rastreado'] == true);
        return Scaffold(
          appBar: AppBar(
              title: Text('${juegos[modo]} · ${widget.nombre}',
                  overflow: TextOverflow.ellipsis),
              actions: [
                if (administrador && enlace is! Local)
                  IconButton(
                      onPressed: enlace.sala.isNotEmpty && fase != 'cuenta'
                          ? compartir
                          : null,
                      icon: const Icon(Icons.qr_code_2),
                      tooltip: 'Invitar'),
                IconButton(
                    onPressed: cambiando || dispositivos.length < 2
                        ? null
                        : cambiarCamara,
                    icon: const Icon(Icons.cameraswitch_outlined),
                    tooltip: 'Cambiar cámara'),
                IconButton(
                    onPressed: enlace.detectorListo && puedeCalibrar
                        ? () {
                            enlace.limpiarVision();
                            enlace.accion('calibrar');
                          }
                        : null,
                    icon: const Icon(Icons.center_focus_weak),
                    tooltip: 'Calibrar de nuevo'),
              ]),
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: modo == "dino" ? 14 : 5)
                  .copyWith(bottom: 12),
              child: Column(children: [
                Expanded(
                    flex: modo == "dino" || espera ? 39 : 52,
                    child: Stack(fit: StackFit.expand, children: [
                      RepaintBoundary(
                          child: enlace is Local
                              ? ValueListenableBuilder<Map<String, dynamic>>(
                                  valueListenable: (enlace as Local).escena,
                                  builder: (_, datos, child) => datos.isEmpty
                                      ? const Center(
                                          child: CircularProgressIndicator())
                                      : Escenario(estado: datos, propio: 'yo'))
                              : Escenario(
                                  estado: enlace.estado.isEmpty
                                      ? {
                                          'modo': modo,
                                          'estado': 'espera',
                                          'obstaculos': [],
                                          'jugadores': [
                                            {
                                              'identificador':
                                                  enlace.identificador,
                                              'altura': 150,
                                              'fruta': [12, 6],
                                              'cola': [
                                                [5, 6],
                                                [4, 6],
                                                [3, 6]
                                              ]
                                            }
                                          ]
                                        }
                                      : enlace.estado,
                                  propio: enlace.identificador)),
                      if (modo != 'vibora' && enlace is! Local)
                        Positioned(
                            top: 12,
                            right: 12,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: const Color(0xEE11231D),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                child: Text('${propio?['puntos'] ?? 0} pts',
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFCEF083))),
                              ),
                            )),
                    ])),
                if (enlace is Local && !enlace.conectado)
                  const Text('Esperando la red Wi-Fi Kinex32…',
                      style: TextStyle(color: Colors.amber))
                else if (fase == null)
                  Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                          enlace.error.isEmpty
                              ? 'Conectando a ${widget.servidor}…'
                              : 'Revisá el Wi-Fi de Kinex32',
                          textAlign: TextAlign.center)),
                if (propio != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Text(
                          modo == 'vibora' && enlace is Local
                              ? "${propio['puntos']} pts   ·   ${propio['comidas']}/3 manzanas   ·   Nv. ${propio['nivel']}/100"
                              : "${propio['puntos']} pts   ·   ${(propio['tiempo_intento'] as num).toInt()} s   ·   ${propio['avance']} ${unidad(modo)}   ·   Nv. ${propio['nivel']}",
                          style: const TextStyle(
                              color: Colors.lime,
                              fontWeight: FontWeight.bold))),
                if (jugadores.length > 1)
                  SizedBox(
                      height: 32,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: jugadores.map<Widget>((j) {
                          final diferencia = (j['distancia'] as num? ?? 140) -
                              (propio?['distancia'] as num? ?? 140);
                          final orden = diferencia.abs() < 60
                              ? '·'
                              : diferencia > 0
                                  ? '→'
                                  : '←';
                          return Padding(
                            padding: const EdgeInsets.only(right: 14),
                            child: Center(
                                child: Text(
                              "${j['nombre']} ${j['puntos']}  $orden",
                              style: TextStyle(
                                  color: j['vivo'] == true
                                      ? null
                                      : Colors.white54),
                            )),
                          );
                        }).toList(),
                      )),
                if (espera)
                  Padding(
                    padding: const EdgeInsets.only(top: 5, bottom: 2),
                    child: Text(
                        switch (enlace.estado['modo']) {
                          'vuelo' => 'Ptero · Subí o bajá la mano',
                          'vibora' =>
                            "Viborita · Nivel ${propio?['nivel'] ?? 1}",
                          _ => 'Dino · Saltá y movete de lado'
                        },
                        style: const TextStyle(color: Colors.white70)),
                  ),
                const SizedBox(height: 8),
                Expanded(
                    flex: modo == "dino" || espera ? 61 : 48,
                    child: RepaintBoundary(child: panelCamara())),
                if (enlace.error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(enlace.error,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                if (espera || reintento) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                      width: double.infinity,
                      child: ValueListenableBuilder<Map<String, dynamic>>(
                        valueListenable: enlace.vision,
                        builder: (_, pose, __) {
                          if (reintento) {
                            return FilledButton(
                              onPressed:
                                  enlace.conectado && pose['listo'] == true
                                      ? () => enlace.accion('reintentar')
                                      : null,
                              child: const Text('Reintentar'),
                            );
                          }
                          final listo = propio?['listo'] == true;
                          final puedeConfirmar = enlace.conectado &&
                              pose['listo'] == true &&
                              !listo;
                          final puedeJugar = administrador && todosListos;
                          return FilledButton(
                            onPressed: puedeJugar
                                ? () => enlace.accion('iniciar')
                                : puedeConfirmar
                                    ? () {
                                        enlace.accion('listo');
                                        if (administrador &&
                                            jugadores.length == 1) {
                                          enlace.accion('iniciar');
                                        }
                                      }
                                    : null,
                            child: Text(puedeJugar ||
                                    administrador && jugadores.length == 1
                                ? 'Empezar'
                                : listo
                                    ? 'En espera'
                                    : 'Estoy listo'),
                          );
                        },
                      )),
                ],
              ]),
            ),
          ),
        );
      });

  @override
  void dispose() {
    visible = false;
    generacion++;
    WidgetsBinding.instance.removeObserver(this);
    if (enlace is! Local) conversor.cerrar();
    enlace.dispose();
    // Espera la operación ya iniciada: no cierra el hardware durante initialize.
    unawaited(operaciones.then((_) async {
      final anterior = camara;
      camara = null;
      if (anterior != null) {
        if (anterior.value.isStreamingImages) await anterior.stopImageStream();
        await anterior.dispose();
      }
    }).catchError((Object _) {}));
    super.dispose();
  }
}

class Encuadre extends CustomPainter {
  final ValueNotifier<Map<String, dynamic>> silueta;

  Encuadre(this.silueta) : super(repaint: silueta);

  @override
  void paint(Canvas canvas, Size size) {
    final marco = Rect.fromLTWH(size.width * .035, size.height * .035,
        size.width * .93, size.height * .91);
    final largo = min(marco.width, marco.height) * .16;
    final trazo = Paint()
      ..color = const Color(0xCCDEF5B4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final esquinas = Path()
      ..moveTo(marco.left, marco.top + largo)
      ..lineTo(marco.left, marco.top)
      ..lineTo(marco.left + largo, marco.top)
      ..moveTo(marco.right - largo, marco.top)
      ..lineTo(marco.right, marco.top)
      ..lineTo(marco.right, marco.top + largo)
      ..moveTo(marco.left, marco.bottom - largo)
      ..lineTo(marco.left, marco.bottom)
      ..lineTo(marco.left + largo, marco.bottom)
      ..moveTo(marco.right - largo, marco.bottom)
      ..lineTo(marco.right, marco.bottom)
      ..lineTo(marco.right, marco.bottom - largo);
    canvas.drawPath(esquinas, trazo);

    Offset? posicion(String region, int lado) {
      final par = silueta.value[region] as List?;
      final punto =
          par != null && par.length > lado ? par[lado] as List? : null;
      if (punto == null || punto.length != 2) return null;
      return Offset(
          (punto[0] as num) * size.width, (punto[1] as num) * size.height);
    }

    void unir(Offset? a, Offset? b) {
      if (a == null || b == null) return;
      trazo.color = const Color(0xA011231D);
      trazo.strokeWidth = 7;
      canvas.drawLine(a, b, trazo);
      trazo.color = const Color(0xEECEF083);
      trazo.strokeWidth = 3;
      canvas.drawLine(a, b, trazo);
    }

    final centro = silueta.value['centro'] as List?;
    if (centro != null) {
      final origen = Offset(centro[0] * size.width, centro[1] * size.height);
      final r = (silueta.value['radio'] as double) * size.height;
      final guia = Paint()
        ..color = Colors.amberAccent.withValues(alpha: .8)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke;
      if (silueta.value['modo'] == 'vuelo') {
        for (final y in [-r, r]) {
          canvas.drawLine(Offset(0, origen.dy + y),
              Offset(size.width, origen.dy + y), guia);
        }
      } else {
        canvas.drawCircle(origen, r, guia);
      }
    }
    if (silueta.value['dedos'] != null) {
      for (final rama in const [
        [0, 1, 2, 3, 4],
        [0, 5, 6, 7, 8],
        [5, 9, 10, 11, 12],
        [9, 13, 14, 15, 16],
        [13, 17, 18, 19, 20],
        [17, 0]
      ]) {
        for (int k = 1; k < rama.length; k++) {
          unir(posicion('dedos', rama[k - 1]), posicion('dedos', rama[k]));
        }
      }
      final punto = Paint()..color = const Color(0xfffff4cd);
      for (int i = 0; i < 21; i++) {
        final p = posicion('dedos', i);
        if (p != null) canvas.drawCircle(p, i % 4 == 0 ? 4 : 2.5, punto);
      }
      final palma = silueta.value['palma'] as List?;
      if (palma != null) {
        final pos = Offset(palma[0] * size.width, palma[1] * size.height);
        canvas.drawCircle(pos, 11, Paint()..color = Colors.black54);
        canvas.drawCircle(pos, 8, Paint()..color = Colors.amberAccent);
      }
      return;
    }
    unir(posicion('hombros', 0), posicion('hombros', 1));
    unir(posicion('caderas', 0), posicion('caderas', 1));
    for (var lado = 0; lado < 2; lado++) {
      final hombro = posicion('hombros', lado);
      final cadera = posicion('caderas', lado);
      final rodilla = posicion('rodillas', lado);
      unir(hombro, posicion('codos', lado));
      final mano = posicion('manos', lado);
      unir(posicion('codos', lado), mano);
      if (mano != null) {
        final seleccion = silueta.value['activo'] == lado;
        canvas.drawCircle(
            mano,
            seleccion ? 11 : 5,
            Paint()
              ..color = seleccion ? const Color(0xffffc45d) : Colors.white70);
        if (seleccion) {
          canvas.drawCircle(
              mano,
              16,
              Paint()
                ..color = Colors.white
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2);
        }
      }
      unir(hombro, cadera);
      unir(cadera, rodilla);
      unir(rodilla, posicion('tobillos', lado));
    }
  }

  @override
  bool shouldRepaint(covariant Encuadre anterior) =>
      anterior.silueta != silueta;
}
