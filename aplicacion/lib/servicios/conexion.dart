// Conexión confirmada: salud, sala asignada y detector preparado antes de capturar.
import 'dart:collection';
import 'dart:async'; // Espera de inicialización con tiempo límite.
import 'dart:convert'; // Mensajes JSON pequeños.
import 'dart:io'; // WebSocket Android.
import 'package:flutter/foundation.dart'; // Estado observable y Uint8List.
import 'package:http/http.dart' as http; // Diagnóstico antes de abrir cámara.

const esperaConexion = Duration(seconds: 8);

class Conexion extends ChangeNotifier {
  final silueta = ValueNotifier<Map<String, dynamic>>({});

  void limpiarVision() {
    vision.value = {};
    silueta.value = {};
  }

  WebSocket? canal; // Transporte activo.
  StreamSubscription<dynamic>? suscripcion; // Escucha única.
  Map<String, dynamic> estado = {}; // Juego autoritativo.
  final vision = ValueNotifier<Map<String, dynamic>>(
      {}); // Pose: no reconstruye toda la pantalla.
  String identificador = '',
      sala = '',
      administrador = ''; // Identidad de sala.
  String mensaje = 'Comprobando servidor Python…',
      error = ''; // Estado visible.
  bool conectado = false, detectorListo = false;
  final _cuadros = Queue<DateTime>();
  double _latencia = 0;
  bool get ocupado => _cuadros.length >= (_latencia >= 85 ? 2 : 1);
  Timer? vigilancia; // Tiempo máximo de una imagen pendiente.
  bool cerrado = false; // Bloquea eventos tras cerrar.
  Completer<void>? preparacion; // Espera explícita a detector_listo.

  void avisar() {
    if (!cerrado) notifyListeners(); // Notifica solo a una pantalla viva.
  }

  void fallar(String detalle) {
    error = detalle; // Conserva error completo, no solo dos líneas.
    mensaje = detalle; // Estado principal también explica fallo.
    if (!conectado) _cuadros.clear();
    if (preparacion != null && !preparacion!.isCompleted) {
      preparacion!.completeError(StateError(detalle)); // Desbloquea apertura.
    }
    avisar();
  }

  Future<void> abrir(
      String servidor, String nombre, String identidad, String codigo,
      [String modo = "dino"]) async {
    preparacion = Completer<void>(); // Nuevo intento de sala.
    final confirmado =
        preparacion!.future; // Instala espera antes de cualquier callback.
    unawaited(confirmado.catchError((Object
        _) {})); // Consume errores aun si la pantalla cierra durante preparación.
    try {
      final salud = await http
          .get(Uri.parse('$servidor/salud'))
          .timeout(esperaConexion); // Confirma API correcta.
      if (salud.statusCode != 200) {
        throw StateError(
            'Ese puerto no es el servidor Kinex32 (/salud: HTTP ${salud.statusCode}).');
      }
      final datos = jsonDecode(salud.body)
          as Map<String, dynamic>; // Datos de versión/modelo.
      if (datos['juego'] != 'Kinex32') {
        throw StateError('La dirección pertenece a otro servicio.');
      }
      if (datos['version'] != '0.6.0') {
        throw StateError(
            'Actualizá y reiniciá el servidor Python con los archivos v0.6.');
      }
      if (datos['modelo'] != true) {
        throw StateError(
            'Falta modelo corporal: ejecutá python descargar_modelo.py en la computadora.');
      }
      if (cerrado) return; // Usuario ya salió.
      mensaje = 'Servidor correcto. Creando o entrando a sala…';
      avisar();
      if (modo != 'dino' && datos['modos'] == null) {
        throw StateError('Actualizá el servidor para jugar este modo.');
      }
      final direccion = Uri.parse(servidor); // Base validada.
      final destino = direccion.replace(
          scheme: direccion.scheme == 'https' ? 'wss' : 'ws',
          path: '/conexion',
          query: null); // Canal correcto.
      canal = await WebSocket.connect(destino.toString())
          .timeout(esperaConexion); // Handshake con límite.
      if (cerrado) {
        await canal?.close();
        return;
      }
      vigilancia = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!cerrado &&
            _cuadros.isNotEmpty &&
            DateTime.now().difference(_cuadros.first).inSeconds >= 8) {
          conectado = detectorListo = false;
          fallar(
              'Python no respondió a la cámara en 8 s. Volvé al inicio y comprobá el servidor.');
          vigilancia?.cancel();
          canal
              ?.close(); // No libera el bloqueo para enviar imágenes duplicadas.
        }
      });
      canal!.pingInterval = const Duration(seconds: 10); // Detecta desconexión.
      suscripcion = canal!.listen((dynamic datos) {
        if (cerrado) return;
        try {
          final respuesta = Map<String, dynamic>.from(
              jsonDecode(datos as String) as Map); // Contrato de red.
          switch (respuesta['tipo']) {
            case 'bienvenida':
              if (codigo.isEmpty && respuesta['modo'] != modo) {
                fallar(
                    'La sala no coincide con el juego elegido. Volvé a entrar.');
                return;
              }
              identificador =
                  respuesta['identificador'] as String; // Identidad confirmada.
              sala = respuesta['sala']
                  as String; // Código disponible antes de inferencia.
              administrador = respuesta['administrador']
                  as String; // Botón de invitar visible de inmediato.
              conectado = true;
              mensaje = 'Sala conectada. Preparando detector…';
              break;
            case 'preparando':
              mensaje = respuesta['mensaje'] as String;
              break;
            case 'detector_listo':
              detectorListo = true; // Captura habilitada recién aquí.
              mensaje = 'Detector conectado. Mostrá el cuerpo completo.';
              if (!preparacion!.isCompleted) preparacion!.complete();
              break;
            case 'estado':
              if (codigo.isEmpty && respuesta['modo'] != modo) {
                fallar('El servidor está enviando otro juego.');
                return;
              }
              estado = respuesta; // Separa física de cámara.
              administrador =
                  respuesta['administrador'] as String; // Transferencia de rol.
              break;
            case 'vision':
              if (_cuadros.isNotEmpty) {
                final demora = DateTime.now()
                    .difference(_cuadros.removeFirst())
                    .inMilliseconds;
                _latencia = _latencia == 0
                    ? demora.toDouble()
                    : _latencia * .75 + demora * .25;
              }
              final listo = respuesta['listo'] == true;
              final estadoCorporal = respuesta['estado_corporal'];
              final regiones = respuesta['silueta'];
              silueta.value = regiones is Map<String, dynamic> ? regiones : {};
              mensaje = respuesta['mensaje'] as String? ?? 'Esperando cuerpo';
              final direccion = (respuesta['direccion'] as num?) ?? 0;
              final lado = estadoCorporal == 'gesto' || direccion.abs() < .14
                  ? 0
                  : direccion.sign.toInt();
              final anterior = vision.value;
              if (anterior['estado_corporal'] != estadoCorporal ||
                  anterior['listo'] != listo ||
                  anterior['mensaje'] != mensaje ||
                  anterior['lado'] != lado) {
                vision.value = {
                  'estado_corporal': estadoCorporal,
                  'listo': listo,
                  'mensaje': mensaje,
                  'lado': lado
                };
              }
              return;
            case 'error':
              fallar(respuesta['mensaje'] as String? ??
                  'Falló el detector Python.');
              break;
          }
          avisar();
        } catch (problema) {
          fallar(
              'Respuesta inválida del servidor: $problema'); // No queda cámara muda.
        }
      }, onError: (Object problema) {
        vigilancia?.cancel();
        conectado = detectorListo = false;
        fallar('Conexión perdida: $problema');
      }, onDone: () {
        vigilancia?.cancel();
        conectado = detectorListo = false;
        if (!cerrado) {
          fallar(error.isNotEmpty
              ? error
              : 'Servidor desconectado. Volvé al inicio y reconectá.');
        }
      });
      canal!.add(jsonEncode({
        'nombre': nombre,
        'identidad': identidad,
        'sala': codigo,
        'modo': modo
      })); // Saludo después de escuchar.
      await confirmado.timeout(
          const Duration(seconds: 35)); // Detector nunca espera infinito.
    } catch (problema) {
      // No completa con error sin consumidor: los errores previos al WebSocket se propagan directamente.
      error = problema is TimeoutException
          ? (conectado
              ? 'El modelo Python tardó demasiado en prepararse. Revisá la terminal del servidor.'
              : 'No se pudo conectar. Revisá el Wi-Fi y escaneá el QR actual.')
          : 'No se pudo conectar: $problema';
      mensaje = error;
      conectado = detectorListo = false;
      vigilancia?.cancel();
      await canal?.close();
      avisar();
      rethrow;
    }
  }

  void enviarImagen(Uint8List bytes) {
    if (!conectado || !detectorListo || ocupado || identificador.isEmpty) {
      return;
    }
    _cuadros.addLast(DateTime.now());
    canal?.add(bytes); // Python recibe JPEG, no puntos ni saltos falsificados.
  }

  void accion(String nombre) {
    if (conectado && detectorListo) canal?.add(jsonEncode({'accion': nombre}));
  }

  @override
  void dispose() {
    cerrado = true;
    vigilancia?.cancel();
    suscripcion?.cancel();
    canal?.close();
    vision.dispose();
    silueta.dispose();
    super.dispose();
  }
}
