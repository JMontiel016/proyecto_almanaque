import 'dart:math';
import 'package:http/http.dart' as http;
// Presencia por Wi-Fi local. Nunca circulan imágenes ni órdenes de movimiento.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

class Vecinos {
  static final instancia = Vecinos();
  final Map<String, Map> activos = {};
  final Map<String, DateTime> vistos = {};
  RawDatagramSocket? socket;
  String id = '';
  InternetAddress? destino;
  Map? actual;
  String sesion = '';
  void Function(String)? control;
  final recibidos = <int>{};
  void iniciarPanel(void Function(String) callback) {
    final rng = Random.secure();
    sesion = List.generate(
        8, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    recibidos.clear();
    control = callback;
  }

  void alPanel(Map datos) {
    if (destino == null || control == null) return;
    try {
      socket?.send(
          utf8.encode(
              jsonEncode({...datos, 'app': 'kinex32', 'sesion': sesion})),
          InternetAddress('192.168.4.1'),
          18018);
    } on SocketException {
      return;
    }
  }

  void cerrarPanel() {
    alPanel({'salir': true});
    control = null;
    actual = null;
  }

  String servidor = '';
  bool informando = false;
  Future<void> presencia() async {
    final datos = actual;
    if (datos == null || informando || servidor.isEmpty) {
      return;
    }
    informando = true;
    try {
      await http
          .post(Uri.parse('$servidor/presencia'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({...datos, 'id': id}))
          .timeout(const Duration(milliseconds: 1500));
    } catch (_) {
      return;
    } finally {
      informando = false;
    }
  }

  Timer? pulso;
  static const puerto = 18017;
  static const modos = ['dino', 'vuelo', 'vibora'];
  List<Map> get presentes => [
        for (final k in activos.keys)
          if (DateTime.now().difference(vistos[k]!).inSeconds < 5) activos[k]!
      ];
  void cerrar() {
    pulso?.cancel();
    socket?.close();
    socket = null;
    id = "";
  }

  Future<void> abrir(String identidad) async {
    id = identidad.substring(0, 8);
    if (socket != null) return;
    try {
      final s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, puerto);
      if (id.isEmpty) {
        s.close();
        return;
      }
      socket = s;
      s.broadcastEnabled = true;
      s.listen((event) {
        if (event != RawSocketEvent.read) return;
        final d = s.receive();
        if (d == null ||
            d.data.length > 1400 ||
            !d.address.address.startsWith('192.168.4.')) {
          return;
        }
        try {
          final m = jsonDecode(utf8.decode(d.data)) as Map;
          final seq = m['seq'];
          if (d.address.address == '192.168.4.1' &&
              d.port == 18018 &&
              control != null &&
              m['sesion'] == sesion &&
              seq is int &&
              ['alternar', 'reiniciar'].contains(m['accion'])) {
            alPanel({'ack': seq});
            if (recibidos.add(seq)) {
              if (recibidos.length > 64) {
                recibidos.remove(recibidos.first);
              }
              control!(m['accion']);
            }
            return;
          }
          final k = m['id'];
          if (k is! String ||
              k == id ||
              m['app'] != 'kinex32' ||
              !modos.contains(m['modo']) ||
              m['nombre'] is! String ||
              m['puntos'] is! int ||
              m['segundos'] is! num ||
              m['avance'] is! int) {
            return;
          }
          if (activos.length >= 128 && !activos.containsKey(k)) return;
          activos[k] = m;
          vistos[k] = DateTime.now();
          if (m['estado'] == 'terminó') guardar(m);
        } catch (_) {}
      }, onError: (_) {});
      pulso = Timer.periodic(const Duration(seconds: 1), (_) async {
        activos.removeWhere(
            (k, v) => DateTime.now().difference(vistos[k]!).inSeconds >= 5);
        vistos.removeWhere((k, v) => !activos.containsKey(k));
        if (actual == null) return;
        unawaited(presencia());
        try {
          final redes =
              await NetworkInterface.list(type: InternetAddressType.IPv4);
          destino = redes
                  .expand((r) => r.addresses)
                  .any((a) => a.address.startsWith('192.168.4.'))
              ? InternetAddress('192.168.4.255')
              : null;
          enviar();
        } catch (_) {}
      });
    } on SocketException {/* El juego funciona sin Wi-Fi. */}
  }

  void enviar() {
    final m = actual;
    if (m == null || destino == null) return;
    alPanel(m);
    try {
      socket?.send(utf8.encode(jsonEncode({...m, 'app': 'kinex32', 'id': id})),
          destino!, puerto);
    } on SocketException {
      return;
    }
  }

  Future<List<Map>?> sincronizar(String servidor) async {
    try {
      final base = servidor.trim().replaceAll(RegExp(r'/$'), '');
      final datos = <Map>[];
      for (final modo in modos) {
        datos.addAll((await marcas(modo))
            .cast<Map>()
            .where((j) => j['propio'] == true)
            .take(50));
      }
      final r = await http
          .post(Uri.parse('$base/clasificacion'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(datos))
          .timeout(const Duration(seconds: 2));
      if (r.statusCode != 200) return null;
      final remoto = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      return [
        for (final modo in modos)
          for (final m in remoto[modo]) {...m as Map, 'modo': modo}
      ];
    } catch (_) {
      return null;
    }
  }

  Future<List> marcas(String modo) async {
    final prefs = await SharedPreferences.getInstance();
    return jsonDecode(prefs.getString('marcas.$modo') ?? '[]') as List;
  }

  Future<void> guardar(Map registro, {bool propio = false}) async {
    final m = {...registro, "propio": propio};
    final prefs = await SharedPreferences.getInstance();
    final key = "marcas.${m['modo']}";
    final filas = jsonDecode(prefs.getString(key) ?? '[]') as List;
    final pos = filas.indexWhere(
        (j) => j['nombre'].toLowerCase() == m['nombre'].toLowerCase());
    if (pos >= 0) {
      final old = filas[pos];
      if (old['puntos'] > m['puntos'] ||
          old['puntos'] == m['puntos'] && old['segundos'] >= m['segundos']) {
        return;
      }
      filas.removeAt(pos);
    }
    filas.add(m);
    filas.sort(comparar);
    await prefs.setString(key, jsonEncode(filas));
    if (propio) {
      final url = prefs.getString('servidor');
      if (url != null) sincronizar(url);
    }
  }

  static int comparar(dynamic a, dynamic b) {
    final int puntos = b['puntos'].compareTo(a['puntos']);
    return puntos != 0 ? puntos : b['segundos'].compareTo(a['segundos']);
  }
}
