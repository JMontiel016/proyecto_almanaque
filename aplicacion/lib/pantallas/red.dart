import '../servicios/vecinos.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const juegos = {'dino': 'Dino', 'vuelo': 'Ptero', 'vibora': 'Viborita'};
String unidad(String modo) =>
    switch (modo) { 'vuelo' => 'pasos', 'vibora' => 'manzanas', _ => 'm' };
String detalle(Map j, String modo) =>
    "${j['avance']} ${unidad(modo)}  ·  ${j['segundos']} s";

class EnLinea extends StatefulWidget {
  final String servidor;
  const EnLinea(this.servidor, {super.key});
  @override
  State<EnLinea> createState() => _Red();
}

class _Red extends State<EnLinea> {
  List? usuarios;
  bool error = false;
  @override
  void initState() {
    super.initState();
    consultar();
  }

  Future<void> consultar() async {
    while (mounted) {
      try {
        final url = widget.servidor.trim().replaceAll(RegExp(r'/$'), '');
        final r = await http
            .get(Uri.parse('$url/en-linea'))
            .timeout(const Duration(milliseconds: 650));
        final filas = jsonDecode(utf8.decode(r.bodyBytes)) as List;
        if (mounted) {
          setState(() {
            final ids = filas.map((j) => j['id']).toSet();
            usuarios = [
              ...Vecinos.instancia.presentes
                  .where((j) => !ids.contains(j['id'])),
              ...filas
            ];
            error = false;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            usuarios = Vecinos.instancia.presentes;
            error = false;
          });
        }
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .55,
          child: ListView(children: [
            ListTile(
                leading: const Icon(Icons.sensors, color: Colors.lime),
                title: Text('En línea  ·  ${usuarios?.length ?? 0}'),
                subtitle: const Text('Partidas de esta red en tiempo real')),
            if (error)
              const ListTile(title: Text('Sin conexión al servidor'))
            else if (usuarios == null)
              const LinearProgressIndicator()
            else if (usuarios!.isEmpty)
              const ListTile(title: Text('Todavía no hay jugadores conectados'))
            else
              for (final j in usuarios!)
                ListTile(
                    title: Text("${j['nombre']} · ${juegos[j['modo']]}"),
                    subtitle: Text("${j['estado']} · ${detalle(j, j['modo'])}"),
                    trailing: Text("${j['puntos']} pts",
                        style: const TextStyle(color: Colors.lime)))
          ])));
}
