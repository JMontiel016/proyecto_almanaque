import 'dart:async';
import '../juego/cartel.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../servicios/kinex.dart';
import 'partida.dart';
import '../servicios/postura.dart';
import 'red.dart';

String? servidorDeQR(String texto) {
  final u = Uri.tryParse(texto.trim());
  if (u == null ||
      u.scheme != 'http' ||
      u.userInfo.isNotEmpty ||
      u.hasQuery ||
      u.hasFragment ||
      !['', '/'].contains(u.path)) {
    return null;
  }
  if (u.origin == panel) return panel;
  if (u.port != 8011) return null;
  final ip = u.host.split('.').map(int.tryParse).toList();
  if (ip.length != 4 || ip.any((n) => n == null || n < 0 || n > 255)) {
    return null;
  }
  return ip[0] == 10 ||
          ip[0] == 192 && ip[1] == 168 ||
          ip[0] == 172 && ip[1]! >= 16 && ip[1]! <= 31
      ? u.origin
      : null;
}

class Inicio extends StatefulWidget {
  final bool animar;
  const Inicio({super.key, this.animar = true});
  @override
  State<Inicio> createState() => _Inicio();
}

class _Inicio extends State<Inicio> {
  final nombre = TextEditingController();

  int indice = 0;
  String get modo => juegos.keys.elementAt(indice);
  String origen = 'app', estado = 'Buscando Kinex32…';
  bool activo = false, ocupado = false;
  Timer? timer;
  List? marcas;
  List vivos = [];
  int solicitud = 0;
  String avance(Map m, String juego) {
    if (m['nivel'] == null) return 'Marca anterior';
    final unidad =
        switch (juego) { 'vuelo' => 'pasos', 'vibora' => 'manzanas', _ => 'm' };
    return "Nv. ${m['nivel']} · ${m['avance']} $unidad";
  }

  @override
  void initState() {
    super.initState();
    distribuidor.terminado = false;
    SharedPreferences.getInstance().then((p) {
      if (mounted && nombre.text.isEmpty) {
        nombre.text = p.getString('nombre') ?? '';
      }
    });
    comprobar();
    timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        comprobar();
      }
    });
  }

  Future<void> comprobar() async {
    final turno = ++solicitud;
    final jugador = nombre.text.trim();
    final datos = await sala(modo, {
      'nombre': jugador.isEmpty ? 'Invitado' : jugador,
      'puntos': 0,
      'estado': 'menu',
      'ver': origen
    });
    if (!mounted || turno != solicitud) return;

    setState(() {
      activo = datos != null;
      estado = activo ? 'Conectado a Kinex32' : 'Conectate al Wi-Fi Kinex32';
      vivos = datos?['vivos'] as List? ?? [];
      marcas = datos?['marcas'] as List?;
    });
  }

  void elegir(int n) {
    if (ocupado) return;
    setState(() {
      indice = n % 3;
      marcas = null;
    });
    comprobar();
  }

  Future<void> abrirWifi() async {
    try {
      await Postura.canal.invokeMethod<void>('abrirWifi');
      if (mounted && !activo) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Aceptá Conectar a Kinex32. La sala funciona sin internet.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Abrí Wi-Fi y elegí Kinex32. Clave jugar321.')));
      }
    }
  }

  Future<void> jugar() async {
    final jugador = nombre.text.trim();
    if (jugador.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Escribí tu nombre para jugar.')));
      return;
    }
    setState(() => ocupado = true);
    await comprobar();
    if (!mounted) return;
    if (activo) {
      await (await SharedPreferences.getInstance())
          .setString('nombre', jugador);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => Partida(
                  nombre: jugador,
                  servidor: panel,
                  identidad: jugador,
                  codigo: '',
                  modo: modo)));
      if (mounted) await comprobar();
    } else {
      await abrirWifi();
    }
    if (mounted) setState(() => ocupado = false);
  }

  @override
  void dispose() {
    timer?.cancel();
    nombre.dispose();
    distribuidor.terminado = true;
    distribuidor.cerrar();
    super.dispose();
  }

  static const wifiQR = 'WIFI:T:WPA;S:Kinex32;P:jugar321;;';
  static const nota =
      TextStyle(color: Color(0xffb2c4ba), height: 1.45, fontSize: 14);
  static const etiqueta = TextStyle(
      fontFamily: 'monospace',
      letterSpacing: 1.2,
      fontSize: 11,
      fontWeight: FontWeight.bold);
  Future<void> escanear() async {
    final qr = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => const Escaner()));
    if (!mounted || qr == null) return;
    if (qr.trim() != wifiQR && servidorDeQR(qr) != panel) {
      setState(() => estado = 'Escaneá WI-FI o WEB');
      return;
    }
    await comprobar();
    if (mounted && !activo) await abrirWifi();
  }

  void informacion() {
    Widget bloque(String titulo, String contenido,
            {Color color = const Color(0xffeef6eb)}) =>
        Padding(
            padding: const EdgeInsets.only(top: 16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo,
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text(contenido, style: nota)
            ]));
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: const Color(0xff14221f),
        builder: (ctx) => FractionallySizedBox(
            heightFactor: .88,
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 21),
                child: Column(children: [
                  Row(children: [
                    const Expanded(
                        child: Text('Acerca de Kinex32',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 22))),
                    IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        tooltip: 'Cerrar',
                        icon: const Icon(Icons.close))
                  ]),
                  const Divider(),
                  Expanded(
                      child: SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 28),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                    'Kinex32 reúne tres desafíos arcade para jugar con el cuerpo o con la pantalla. Corré entre obstáculos, cruzá desfiladeros en vuelo o buscá una ruta en el laberinto. Cada juego tiene su propio récord.',
                                    style: nota),
                                bloque('Antes de empezar',
                                    'Conectate al Wi-Fi Kinex32 y elegí mantener la conexión aunque el celular avise que no hay internet. Escribí tu nombre y elegí un juego. En Android, apoyá el teléfono en vertical, permití el uso de la cámara y buscá buena luz. Para jugar en el navegador, escaneá WEB con la cámara del teléfono. Desde la app, los códigos WI-FI y WEB solicitan la conexión a la placa.'),
                                bloque('Dino  /  Carrera',
                                    'Mostrá el cuerpo entero y quedate quieto un instante. Saltá con los dos pies justo antes de cada barrera. Movete a los lados para cambiar el ritmo. Cuanto más lejos llegues, más puntos sumás.',
                                    color: acentos[0]),
                                bloque('Ptero  /  Vuelo',
                                    'Subí o bajá la mano para pasar por las aberturas. Volvé al centro para mantener la altura. Las torres naranjas se mueven. Ganás 100 puntos por cada cruce y uno por segundo de vuelo.',
                                    color: acentos[1]),
                                bloque('Viborita  /  Laberinto',
                                    'Mové la mano hacia donde querés girar. Podés cruzar un borde y salir por el opuesto. Evitá las barreras naranjas y tu propia cola. Cada manzana vale 10 puntos. Con tres pasás al siguiente de los 100 niveles.',
                                    color: acentos[2]),
                                bloque('Competencia en vivo',
                                    'En línea muestra quién está jugando y cómo va su partida. Mejores marcas guarda tu mejor puntaje y hasta dónde llegaste. Elegí App o Web para ver cada competencia por separado. Usá siempre el mismo nombre y elegí uno distinto al de tus amigos.'),
                                bloque('Creadores',
                                    'Jaime Montiel e Isaias Miranda'),
                                const SizedBox(height: 18),
                                ExpansionTile(
                                    tilePadding: EdgeInsets.zero,
                                    childrenPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.qr_code_2),
                                    title: const Text('Códigos QR',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    children: [
                                      for (final (i, d) in [
                                        wifiQR,
                                        '$panel/apk',
                                        '$panel/'
                                      ].indexed)
                                        Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 10),
                                            child: Row(children: [
                                              QrImageView(
                                                  data: d,
                                                  size: 138,
                                                  backgroundColor: Colors.white,
                                                  padding:
                                                      const EdgeInsets.all(15)),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                    Text(
                                                        [
                                                          '01  Wi-Fi',
                                                          '03  Android',
                                                          '02  Jugar en la web'
                                                        ][i],
                                                        style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: acentos[i])),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                        [
                                                          'Red Kinex32\nClave jugar321',
                                                          'Descargá la app mientras otro Android tenga Kinex32 abierto.',
                                                          'Abrí el juego en tu navegador.'
                                                        ][i],
                                                        style: nota)
                                                  ]))
                                            ]))
                                    ])
                              ])))
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    final tono = acentos[indice];
    final titulo = juegos[modo]!;
    return Scaffold(
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                Text.rich(
                                    TextSpan(text: 'KINEX', children: [
                                      TextSpan(
                                          text: '32',
                                          style: TextStyle(color: tono))
                                    ]),
                                    style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w900,
                                        fontStyle: FontStyle.italic,
                                        letterSpacing: -1)),
                                const Spacer(),
                                IconButton(
                                    onPressed: escanear,
                                    tooltip: 'Conectar al servidor por QR',
                                    icon: const Icon(Icons.qr_code_scanner)),
                                IconButton(
                                    onPressed: activo ? comprobar : abrirWifi,
                                    tooltip: 'Conectar a Kinex32',
                                    icon: Icon(
                                        activo ? Icons.wifi : Icons.wifi_off,
                                        color: activo ? tono : Colors.amber))
                              ]),
                              InkWell(
                                  onTap: activo ? comprobar : abrirWifi,
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      child: Row(children: [
                                        Icon(Icons.circle,
                                            size: 8,
                                            color:
                                                activo ? tono : Colors.amber),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: Text(estado, style: nota)),
                                        if (!activo)
                                          const Icon(Icons.arrow_forward,
                                              size: 18)
                                      ]))),
                              const SizedBox(height: 10),
                              GestureDetector(
                                  onHorizontalDragEnd: (d) => elegir(indice +
                                      (d.velocity.pixelsPerSecond.dx < 0
                                          ? 1
                                          : -1)),
                                  child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: AspectRatio(
                                          aspectRatio: 2,
                                          child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                AnimatedSwitcher(
                                                    duration: const Duration(
                                                        milliseconds: 240),
                                                    layoutBuilder:
                                                        (current, old) => Stack(
                                                                fit: StackFit
                                                                    .expand,
                                                                children: [
                                                                  ...old,
                                                                  if (current !=
                                                                      null)
                                                                    current
                                                                ]),
                                                    child: Cartel(indice,
                                                        key: ValueKey(modo),
                                                        animar: widget.animar &&
                                                            !MediaQuery
                                                                .disableAnimationsOf(
                                                                    context))),
                                                Positioned(
                                                    left: 18,
                                                    top: 20,
                                                    child: Text(
                                                        '0${indice + 1} / 03   ARCADE',
                                                        style:
                                                            etiqueta.copyWith(
                                                                color: tono))),
                                                Positioned(
                                                    left: 16,
                                                    bottom: 24,
                                                    right: 0,
                                                    child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          FractionallySizedBox(
                                                              widthFactor: .55,
                                                              child: FittedBox(
                                                                  alignment:
                                                                      Alignment
                                                                          .centerLeft,
                                                                  fit: BoxFit
                                                                      .scaleDown,
                                                                  child: Text(
                                                                      titulo
                                                                          .toUpperCase(),
                                                                      style: const TextStyle(
                                                                          fontSize:
                                                                              46,
                                                                          fontWeight: FontWeight
                                                                              .w900,
                                                                          fontStyle: FontStyle
                                                                              .italic,
                                                                          letterSpacing:
                                                                              -1.6)))),
                                                          Text(
                                                              [
                                                                'CARRERA',
                                                                'VUELO',
                                                                'LABERINTO'
                                                              ][indice],
                                                              style: etiqueta
                                                                  .copyWith(
                                                                      color:
                                                                          tono))
                                                        ]))
                                              ])))),
                              const SizedBox(height: 8),
                              Row(children: [
                                for (int i = 0; i < 3; i++)
                                  Expanded(
                                      child: InkWell(
                                          onTap: () => elegir(i),
                                          child: AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 180),
                                              alignment: Alignment.center,
                                              height: 46,
                                              decoration: BoxDecoration(
                                                  color: i == indice
                                                      ? tono.withValues(
                                                          alpha: .09)
                                                      : null,
                                                  border: Border(
                                                      bottom: BorderSide(
                                                          color: i == indice
                                                              ? tono
                                                              : Colors.white12,
                                                          width: 2))),
                                              child: FittedBox(
                                                  child: Text(
                                                      juegos.values
                                                          .elementAt(i)
                                                          .toUpperCase(),
                                                      style: etiqueta.copyWith(
                                                          color:
                                                              i == indice ? tono : Colors.white60,
                                                          fontSize: 13))))))
                              ]),
                              const SizedBox(height: 18),
                              TextField(
                                  controller: nombre,
                                  maxLength: 16,
                                  textInputAction: TextInputAction.done,
                                  decoration: const InputDecoration(
                                      hintText: 'Tu nombre',
                                      counterText: '',
                                      prefixIcon: Icon(Icons.person_outline))),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: tono,
                                      foregroundColor: const Color(0xff0c1712),
                                      textStyle: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 17)),
                                  onPressed: ocupado ? null : jugar,
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: Text(ocupado
                                      ? 'Preparando…'
                                      : 'Jugar · $titulo')),
                              const SizedBox(height: 6),
                              const Divider(height: 20),
                              Row(children: [
                                Icon(Icons.emoji_events_outlined,
                                    color: tono, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text('Ranking · $titulo',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16))),
                                for (final o in ['app', 'web'])
                                  TextButton(
                                      style: TextButton.styleFrom(
                                          minimumSize: const Size(46, 42),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8),
                                          foregroundColor: origen == o
                                              ? tono
                                              : Colors.white60),
                                      onPressed: () {
                                        setState(() {
                                          origen = o;
                                          marcas = null;
                                        });
                                        comprobar();
                                      },
                                      child: Text(o == 'app' ? 'App' : 'Web'))
                              ]),
                              Text('EN LÍNEA  ·  ${vivos.length}',
                                  style: etiqueta.copyWith(color: tono)),
                              for (final v in vivos)
                                ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.circle,
                                        size: 9, color: Color(0xffaffc7a)),
                                    title: Text(v['nombre']),
                                    subtitle: Text(
                                        "${juegos[v['modo']]} · ${v['estado'] == 'menu' ? 'Menú' : avance(v, v['modo'])}"),
                                    trailing: Text("${v['puntos']} pts",
                                        style: etiqueta)),
                              const Divider(),
                              const Text('MEJORES MARCAS', style: etiqueta),
                              if (marcas == null || marcas!.isEmpty)
                                Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 14),
                                    child: Text(
                                        !activo
                                            ? 'Conectate para ver los puntos'
                                            : marcas == null
                                                ? 'Esperando el ranking…'
                                                : 'Todavía no hay marcas',
                                        style: nota)),
                              for (final (i, m) in (marcas ?? []).indexed)
                                ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: Text(
                                        (i + 1).toString().padLeft(2, '0'),
                                        style: etiqueta),
                                    title: Text(m['nombre']),
                                    subtitle: Text(avance(m, modo)),
                                    trailing: Text("${m['puntos']} pts",
                                        style: etiqueta.copyWith(color: tono))),
                              const Divider(),
                              TextButton.icon(
                                  onPressed: informacion,
                                  icon:
                                      const Icon(Icons.info_outline, size: 18),
                                  label: const Text('Acerca de'))
                            ]))))));
  }
}

class Escaner extends StatefulWidget {
  const Escaner(
      {super.key}); // Pantalla independiente para evitar dos cámaras abiertas.
  @override
  State<Escaner> createState() => _EstadoEscaner();
}

class _EstadoEscaner extends State<Escaner> {
  bool leido = false; // Evita navegar varias veces con el mismo QR.
  final controlador = MobileScannerController(
      autoZoom: true,
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: [BarcodeFormat.qrCode]); // Control de cámara del escáner.
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Conectar al servidor por QR')),
      body: Stack(fit: StackFit.expand, children: [
        MobileScanner(
          controller: controlador, // Cámara liberada al salir.
          onDetect: (captura) async {
            if (leido || captura.barcodes.isEmpty) {
              return; // Una invitación por apertura.
            }
            final valor = captura.barcodes.first.rawValue; // Contenido del QR.
            if (valor != null) {
              leido = true; // Bloquea eventos repetidos.
              await controlador
                  .stop(); // Libera el sensor antes de abrir la cámara del juego.
              if (context.mounted) {
                Navigator.pop(context, valor);
              } // Devuelve al formulario.
            }
          },
        ),
        const Positioned(
            left: 20,
            right: 20,
            bottom: 30,
            child: Card(
                child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Apuntá al QR WI-FI o WEB de Kinex32.',
                        textAlign: TextAlign.center))))
      ]));
  @override
  void dispose() {
    controlador.dispose(); // Libera cámara antes de iniciar juego.
    super.dispose();
  }
}
