// Juego arriba; cámara nativa fluida y pose Python abajo.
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
  final String nombre, servidor, identidad, codigo;
  const Partida({super.key, required this.nombre, required this.servidor, required this.identidad, required this.codigo});
  @override
  State<Partida> createState() => _EstadoPartida();
}

class _EstadoPartida extends State<Partida> with WidgetsBindingObserver {
  final enlace = Conexion(); // Red de esta sala.
  final conversor = ConversorCamara(); // Un solo hilo para toda la sesión.
  CameraController? camara;
  List<CameraDescription> dispositivos = [];
  Future<void> operaciones = Future.value(); // Abrir, cerrar y cambiar nunca se superponen.
  bool visible = true, convirtiendo = false, cambiando = false, invitando = false;
  bool preparado = false; // No reabre por el diálogo de permisos durante la primera carga.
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
        enlace.abrir(widget.servidor, widget.nombre, widget.identidad, widget.codigo),
        prepararCamara(),
      ], eagerError: true);
    } catch (error) {
      if (mounted) setState(() => errorCamara = 'No se pudo preparar: $error');
    }
  }

  Future<void> prepararCamara() async {
    await Future.wait<void>([
      conversor.iniciar(),
      availableCameras().then((camaras) => dispositivos = camaras),
    ]);
    if (!mounted) return;
    if (dispositivos.isEmpty) throw StateError('No hay cámara disponible.');
    final frontal = dispositivos.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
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
      if (!mounted || !visible || turno != generacion || dispositivos.isEmpty) return;
      final controlador = CameraController(dispositivos[seleccion], ResolutionPreset.medium,
        enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420); // El encuadre usa una textura nativa y el análisis recibe un JPEG pequeño.
      try {
        await controlador.initialize();
        await controlador.lockCaptureOrientation(DeviceOrientation.portraitUp);
        if (!mounted || !visible || turno != generacion) { await controlador.dispose(); return; }
        camara = controlador;
        await controlador.startImageStream((cuadro) => recibirCuadro(cuadro, controlador, turno));
        if (mounted) setState(() => errorCamara = '');
      } catch (error) {
        if (identical(camara, controlador)) camara = null;
        await controlador.dispose();
        rethrow;
      }
    }).catchError((Object error) {
      if (mounted) setState(() => errorCamara = 'Cámara: $error. Revisá el permiso de cámara en Android.');
    });
    return operaciones;
  }

  Future<void> recibirCuadro(CameraImage cuadro, CameraController origen, int turno) async {
    if (!mounted || !visible || invitando || convirtiendo || enlace.ocupado ||
        !enlace.detectorListo || !enlace.conectado || !identical(camara, origen) || turno != generacion) { return; }
    final ahora = DateTime.now();
    const intervalo = 33; // Mantiene el ritmo de la cámara sin acumular cuadros.
    if (ahora.difference(ultimoCuadro).inMilliseconds < intervalo) return;
    ultimoCuadro = ahora;
    convirtiendo = true; // Un cuadro en conversión y como máximo uno en red.
    try {
      final bytes = await conversor.convertir(cuadro, origen.description.sensorOrientation,
        origen.description.lensDirection == CameraLensDirection.front); // Android vertical bloqueado.
      if (mounted && visible && turno == generacion && !invitando) enlace.enviarImagen(bytes);
    } catch (error) {
      if (mounted && turno == generacion) setState(() => errorCamara = '$error');
    } finally {
      convirtiendo = false;
    }
  }

  Future<void> cambiarCamara() async {
    if (cambiando || dispositivos.length < 2) return;
    setState(() => cambiando = true);
    seleccion = (seleccion + 1) % dispositivos.length;
    enlace.accion('calibrar'); // La distancia corporal puede cambiar entre sensores.
    enlace.limpiarVision(); // Descarta el estado de la cámara anterior.
    await programarCamara();
    if (mounted) setState(() => cambiando = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.inactive || estado == AppLifecycleState.paused) {
      visible = false;
      programarCamara(); // Cierre en la misma cola que cualquier apertura pendiente.
    } else if (estado == AppLifecycleState.resumed) {
      visible = true;
      if (preparado) programarCamara();
    }
  }

  Future<void> compartir() async {
    invitando = enlace.estado['estado'] != 'jugando';
    await showDialog<void>(context: context, builder: (_) => Invitacion(servidor: widget.servidor, sala: enlace.sala));
    invitando = false;
  }

  Widget panelCamara() {
    final controlador = camara;
    if (controlador == null || !controlador.value.isInitialized) {
      return Center(
        child: Text(errorCamara.isEmpty ? 'Preparando cámara…' : errorCamara),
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
                  IgnorePointer(child: CustomPaint(painter: Encuadre(enlace.silueta))),
                ]),
              ),
            );
          }),
          Positioned(
            left: 8, right: 8, bottom: 8,
            child: Center(
              child: ValueListenableBuilder<Map<String, dynamic>>(
                valueListenable: enlace.vision,
                builder: (_, pose, __) {
                  final estado = pose['estado_corporal'];
                  final (icono, etiqueta, color) = switch (estado) {
                    'agachado' => (Icons.arrow_downward, 'Agachado', const Color(0xFFFFCF83)),
                    'aire' => (Icons.arrow_upward, 'En el aire', const Color(0xFFFFCF83)),
                    'piso' => (Icons.check_circle_outline, 'En el piso', const Color(0xFFCEF083)),
                    'calibrando' => (Icons.hourglass_top, 'Quedate de pie', Colors.white),
                    _ => (
                      Icons.center_focus_weak,
                      pose['listo'] == true ? 'Cuerpo visible' : pose['mensaje'] as String? ?? 'Mostrá torso y piernas',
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
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icono, size: 16, color: color),
                        const SizedBox(width: 6),
                        Flexible(child: Text(etiqueta, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: color, fontWeight: FontWeight.w700))),
                        if (lado != 0) ...[
                          const SizedBox(width: 6),
                          Icon(lado < 0 ? Icons.west : Icons.east, size: 16, color: color),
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
  Widget build(BuildContext context) => AnimatedBuilder(animation: enlace, builder: (_, __) {
    final jugadores = enlace.estado['jugadores'] as List? ?? [];
    Map? propio;
    for (final jugador in jugadores) {
      if (jugador['identificador'] == enlace.identificador) propio = jugador as Map;
    }
    final administrador = enlace.identificador.isNotEmpty && enlace.administrador == enlace.identificador;
    final fase = enlace.estado['estado'];
    final espera = fase == 'espera';
    final reintento = propio?['vivo'] == false && (fase == 'jugando' || fase == 'terminada');
    final puedeCalibrar = espera || reintento;
    final todosListos = jugadores.isNotEmpty && jugadores.every((j) => j['listo'] == true && j['rastreado'] == true);
    return Scaffold(
      appBar: AppBar(title: Text(widget.nombre, overflow: TextOverflow.ellipsis), actions: [
        if (administrador) IconButton(onPressed: enlace.sala.isNotEmpty && fase != 'cuenta' ? compartir : null,
          icon: const Icon(Icons.qr_code_2), tooltip: 'Invitar'),
        IconButton(onPressed: cambiando || dispositivos.length < 2 ? null : cambiarCamara,
          icon: const Icon(Icons.cameraswitch_outlined), tooltip: 'Cambiar cámara'),
        IconButton(onPressed: enlace.detectorListo && puedeCalibrar ? () {
          enlace.limpiarVision();
          enlace.accion('calibrar');
        } : null, icon: const Icon(Icons.center_focus_weak), tooltip: 'Calibrar de nuevo'),
      ]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Column(children: [
            Expanded(flex: 4, child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: Escenario(estado: enlace.estado, propio: enlace.identificador)),
              Positioned(top: 12, right: 12, child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xEE11231D),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text('${propio?['puntos'] ?? 0} pts',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFFCEF083))),
                ),
              )),
            ])),
            if (jugadores.length > 1)
              SizedBox(height: 32, child: ListView(
                scrollDirection: Axis.horizontal,
                children: jugadores.map<Widget>((j) {
                  final diferencia = (j['distancia'] as num? ?? 140) - (propio?['distancia'] as num? ?? 140);
                  final orden = diferencia.abs() < 60 ? '·' : diferencia > 0 ? '→' : '←';
                  return Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: Center(child: Text(
                      "${j['nombre']} ${j['puntos']}  $orden",
                      style: TextStyle(color: j['vivo'] == true ? null : Colors.white54),
                    )),
                  );
                }).toList(),
              )),
            if (espera)
              const Padding(
                padding: EdgeInsets.only(top: 5, bottom: 2),
                child: Text('Movete a los lados para dirigir', style: TextStyle(color: Colors.white70)),
              ),
            const SizedBox(height: 8),
            Expanded(flex: 6, child: RepaintBoundary(child: panelCamara())),
            if (enlace.error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(enlace.error, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            if (espera || reintento) ...[
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: ValueListenableBuilder<Map<String, dynamic>>(
                valueListenable: enlace.vision,
                builder: (_, pose, __) {
                  if (reintento) {
                    return FilledButton(
                      onPressed: enlace.conectado && pose['listo'] == true ? () => enlace.accion('reintentar') : null,
                      child: const Text('Reintentar'),
                    );
                  }
                  final listo = propio?['listo'] == true;
                  final puedeConfirmar = enlace.conectado && pose['listo'] == true && !listo;
                  final puedeJugar = administrador && todosListos;
                  return FilledButton(
                    onPressed: puedeJugar ? () => enlace.accion('iniciar') : puedeConfirmar ? () {
                      enlace.accion('listo');
                      if (administrador && jugadores.length == 1) enlace.accion('iniciar');
                    } : null,
                    child: Text(puedeJugar || administrador && jugadores.length == 1
                        ? 'Empezar'
                        : listo ? 'En espera' : 'Estoy listo'),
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
    conversor.cerrar();
    enlace.dispose();
    // Espera la operación ya iniciada: no cierra el hardware durante initialize.
    unawaited(operaciones.then((_) async {
      final anterior = camara; camara = null;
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
    final marco = Rect.fromLTWH(size.width * .12, size.height * .07, size.width * .76, size.height * .8);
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
      final punto = par != null && par.length > lado ? par[lado] as List? : null;
      if (punto == null || punto.length != 2) return null;
      return Offset((punto[0] as num) * size.width, (punto[1] as num) * size.height);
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

    unir(posicion('hombros', 0), posicion('hombros', 1));
    unir(posicion('caderas', 0), posicion('caderas', 1));
    for (var lado = 0; lado < 2; lado++) {
      final hombro = posicion('hombros', lado);
      final cadera = posicion('caderas', lado);
      final rodilla = posicion('rodillas', lado);
      unir(hombro, posicion('codos', lado));
      unir(hombro, cadera);
      unir(cadera, rodilla);
      unir(rodilla, posicion('tobillos', lado));
    }
  }

  @override
  bool shouldRepaint(covariant Encuadre anterior) => anterior.silueta != silueta;
}
