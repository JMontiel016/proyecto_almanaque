import 'package:flutter/material.dart';
import '../servicios/vecinos.dart';
import 'red.dart';

Map<String, List<Map>> clasificar(List<Map> registros) {
  final tablas = <String, List<Map>>{
    'global': [],
    for (final modo in juegos.keys) modo: []
  };
  final nombres = <String, Map>{};
  for (final m in registros) {
    final clave = (m['nombre'] as String)
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    final j = nombres.putIfAbsent(
        clave,
        () => {
              'nombre': m['nombre'],
              'puntos': 0,
              'segundos': 0,
              'marcas': <String, Map>{}
            });
    final anterior = j['marcas'][m['modo']];
    if (anterior == null || Vecinos.comparar(m, anterior) < 0) {
      j['marcas'][m['modo']] = {...m};
    }
  }
  for (final j in nombres.values) {
    tablas['global']!.add(j);
    for (final m in j['marcas'].values) {
      j['puntos'] += m['puntos'];
      j['segundos'] += m['segundos'];
      tablas[m['modo']]!.add({...m, 'marcas': j['marcas']});
    }
  }
  for (final e in tablas.entries) {
    final filas = e.value;
    filas.sort((a, b) {
      final cmp = Vecinos.comparar(a, b);
      return cmp != 0 ? cmp : a['nombre'].compareTo(b['nombre']);
    });
    for (int i = 0; i < filas.length; i++) {
      if (e.key != 'global') filas[i]['marcas'][e.key]['puesto'] = i + 1;
    }
  }
  return tablas;
}

class Ranking extends StatefulWidget {
  final String servidor;
  const Ranking(this.servidor, {super.key});
  @override
  State<Ranking> createState() => _Ranking();
}

class _Ranking extends State<Ranking> {
  String modo = 'global';
  Map<String, List<Map>>? tablas;
  bool conectado = false;
  @override
  void initState() {
    super.initState();
    cargar();
  }

  Future<void> cargar() async {
    final v = Vecinos.instancia;
    final locales = <Map>[];
    for (final m in juegos.keys) {
      locales.addAll((await v.marcas(m)).cast<Map>());
    }
    if (!mounted) return;
    setState(() => tablas = clasificar(locales));
    final respuesta = await v.sincronizar(widget.servidor);
    if (!mounted) return;
    setState(() {
      conectado = respuesta != null;
      if (respuesta != null) tablas = clasificar([...locales, ...respuesta]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final filas = tablas?[modo] ?? [];
    return Scaffold(
        appBar: AppBar(title: const Text('Ranking individual'), actions: [
          IconButton(
              onPressed: cargar,
              icon: const Icon(Icons.refresh),
              tooltip: 'Actualizar')
        ]),
        body: SafeArea(
            child: Column(children: [
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in {'global': 'Global', ...juegos}.entries)
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ChoiceChip(
                          label: Text(e.value),
                          selected: e.key == modo,
                          onSelected: (_) => setState(() => modo = e.key)))
              ])),
          Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                  "${conectado ? 'Servidor y celular' : 'Marcas del celular y de la red local'} · ${modo == 'global' ? 'Suma del mejor puntaje de cada juego' : 'Mejor partida por jugador'}",
                  textAlign: TextAlign.center)),
          Expanded(
              child: tablas == null
                  ? const Center(child: CircularProgressIndicator())
                  : filas.isEmpty
                      ? const Center(child: Text('Todavía no hay partidas'))
                      : ListView.builder(
                          itemCount: filas.length,
                          itemBuilder: (_, i) {
                            final j = filas[i];
                            return Card(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 4),
                                color: const Color(0xff19362d),
                                child: ExpansionTile(
                                    key: ValueKey('$modo-$i-${j["nombre"]}'),
                                    leading: CircleAvatar(
                                        backgroundColor: i == 0
                                            ? Colors.amberAccent
                                            : const Color(0xffcbe68e),
                                        child: Text('${i + 1}',
                                            style: const TextStyle(
                                                color: Colors.black))),
                                    title: Text(j['nombre']),
                                    subtitle: Text("${j['puntos']} pts",
                                        style: const TextStyle(
                                            color: Colors.lime)),
                                    children: [
                                      for (final e in juegos.entries)
                                        Builder(builder: (_) {
                                          final m = j['marcas'][e.key];
                                          return ListTile(
                                              title: Text(e.value),
                                              subtitle: Text(m == null
                                                  ? 'Sin jugar'
                                                  : detalle(m, e.key)),
                                              trailing: m == null
                                                  ? null
                                                  : Text(
                                                      "#${m['puesto']}   ·   ${m['puntos']} pts"));
                                        })
                                    ]));
                          }))
        ])));
  }
}
