import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'postura.dart';

// Menú y partida usan el mismo servidor para mantener disponible el APK.
final distribuidor = Distribuidor();
const panel = 'http://192.168.4.1';
Future<dynamic> consulta(String path, [Map? datos]) async {
  final url = Uri.parse('$panel/$path');
  final r = await (datos == null
          ? http.get(url)
          : http.post(url, body: utf8.encode(jsonEncode(datos))))
      .timeout(const Duration(milliseconds: 1600));
  if (r.statusCode != 200) throw const HttpException('Sin conexión');
  return jsonDecode(utf8.decode(r.bodyBytes));
}

Future<Map?> sala(String modo, Map datos) async {
  if (Platform.isAndroid) {
    try {
      await Postura.canal.invokeMethod<void>('vincularRed');
    } catch (_) {}
  }
  try {
    final respuesta = await consulta('sala/app/$modo',
        {...datos, 'instalador': distribuidor.server != null});
    if (respuesta['juego'] == 'Kinex32' && Platform.isAndroid) {
      unawaited(distribuidor.asegurar());
    }
    return respuesta['juego'] == 'Kinex32' ? respuesta as Map : null;
  } catch (_) {
    return null;
  }
}

/// Expone exclusivamente el paquete instalado en la interfaz local de Kinex32.
/// El ESP32 comprueba HEAD antes de redirigir una descarga a este teléfono.
class Distribuidor {
  HttpServer? server;
  Timer? aviso;
  bool iniciando = false, terminado = false;
  Future<void> asegurar() async {
    if (iniciando || terminado || server != null) return;
    iniciando = true;
    try {
      await iniciar();
    } catch (_) {
      cerrar();
    } finally {
      iniciando = false;
      if (terminado) cerrar();
    }
  }

  Future<void> iniciar() async {
    final archivo =
        File((await Postura.canal.invokeMethod<String>('instalador'))!);
    final interfaces =
        await NetworkInterface.list(type: InternetAddressType.IPv4);
    final ip = interfaces
        .expand((e) => e.addresses)
        .firstWhere((a) => a.address.startsWith('192.168.4.'));
    server = await HttpServer.bind(ip, 8232);
    if (terminado) {
      cerrar();
      return;
    }
    server!.listen((req) async {
      final r = req.response;
      try {
        if (!['GET', 'HEAD'].contains(req.method) ||
            req.uri.path != '/Kinex32.apk' ||
            req.connectionInfo?.remoteAddress.address
                    .startsWith('192.168.4.') !=
                true) {
          r.statusCode = 404;
          return;
        }
        r.headers
            .set('Content-Disposition', 'attachment; filename="Kinex32.apk"');
        r.headers
            .set('Content-Type', 'application/vnd.android.package-archive');
        r.contentLength = await archivo.length();
        if (req.method == 'GET') {
          await r.addStream(archivo.openRead());
        }
      } catch (_) {
        return;
      } finally {
        try {
          await r.close();
        } catch (_) {}
      }
    });
    int fallos = 0;
    try {
      await consulta('compartir', {});
    } catch (_) {
      fallos++;
    }
    if (terminado) return;
    aviso = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        final lista =
            await NetworkInterface.list(type: InternetAddressType.IPv4);
        if (!lista
            .expand((e) => e.addresses)
            .any((a) => a.address == ip.address)) {
          cerrar();
          return;
        }
        await consulta('compartir', {});
        fallos = 0;
      } catch (_) {
        if (++fallos >= 3) cerrar();
      }
    });
  }

  void cerrar() {
    aviso?.cancel();
    server?.close(force: terminado);
    server = null;
  }
}
