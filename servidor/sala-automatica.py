#!/usr/bin/env python3
"""Parche no destructivo para Zunpi 0.4.0: sala automática del ESP32.

Uso: python3 activar_sala_automatica_zunpi.py /ruta/proyecto_almanaque-main
Modifica servidor/servidor.py, esp32/main.py y esp32/pantalla_oled.ino.
Mantiene intacta la configuración Wi-Fi/IP preexistente y guarda respaldos.
"""
from pathlib import Path
import sys
import py_compile

ROOT = Path(sys.argv[1]).expanduser().resolve() if len(sys.argv) > 1 else Path.cwd()
TARGETS = [ROOT / 'servidor/servidor.py', ROOT / 'esp32/main.py', ROOT / 'esp32/pantalla_oled.ino']

def cambio(texto, anterior, nuevo, etiqueta):
    if nuevo in texto:
        return texto
    coincidencias = texto.count(anterior)
    if coincidencias != 1:
        raise RuntimeError(f'{etiqueta}: se esperaba 1 coincidencia, hay {coincidencias}. No se modificó ningún archivo.')
    return texto.replace(anterior, nuevo, 1)

if not all(p.is_file() for p in TARGETS):
    raise SystemExit('ERROR: No encontré los 3 archivos del proyecto Zunpi. Ejecutá el script desde la raíz del proyecto o pasá su ruta.')

sv, mp, ino = (p.read_text(encoding='utf-8') for p in TARGETS)

# PYTHON: un solo salón activo, o una única reserva pendiente. Nunca adivinar entre varias.
if "@app.get('/esp32/sala-automatica')" not in sv:
    endpoint = '''@app.get('/esp32/sala-automatica')
async def sala_automatica_esp32():
    """Asigna solo si existe una única sala elegible; no mezcla partidas."""
    activas = [s for s in salas.values() if s.jugadores]
    candidatas = activas if activas else list(salas.values())
    if not candidatas:
        return {'estado': 'sin_sala', 'sala': None}
    if len(candidatas) != 1:
        return {'estado': 'varias_salas', 'sala': None}
    return {'estado': 'vinculada', 'sala': candidatas[0].codigo}

'''
    sv = cambio(sv, "@app.get('/oled/{codigo}')\n", endpoint + "@app.get('/oled/{codigo}')\n", 'Servidor: marcador /oled')

# MICROPYTHON: SALA deja de ser fija. No tocar SSID/clave/IP.
mp = cambio(mp,
    'SALA = "ABC123"  # Codigo de la sala creado en la aplicacion',
    'SALA = ""  # Asignada automaticamente por el servidor Python',
    'MicroPython: SALA fija')
mp = cambio(mp,
    'ultima_consulta = 0  # Timestamp de la ultima consulta al servidor',
    'ultima_consulta = 0  # Timestamp de la ultima consulta al servidor\nultima_busqueda_sala = 0  # Control de consultas de sala (cada dos segundos)',
    'MicroPython: marcador temporizador')

mp = cambio(mp,
    'def manejar_botones():\n',
    '''def buscar_sala_automatica():
    """Descubre la sala desde Python sin QR ni codigo manual en el ESP32."""
    global SALA, estado_juego, ultima_busqueda_sala
    ahora = time.ticks_ms()
    if time.ticks_diff(ahora, ultima_busqueda_sala) < 2000:
        return
    ultima_busqueda_sala = ahora
    resp = None
    try:
        resp = urequests.get(SERVIDOR + "/esp32/sala-automatica", timeout=1.5)
        if resp.status_code != 200:
            return
        datos = resp.json()
        nueva = datos.get("sala") or ""
        if nueva != SALA:
            SALA = nueva
            estado_juego = "sin sala"
            if SALA:
                print("Zunpi: sala vinculada automaticamente:", SALA)
                mostrar_mensaje("Sala conectada")
            elif datos.get("estado") == "varias_salas":
                mostrar_mensaje("Varias salas")
            else:
                mostrar_mensaje("Esperando sala")
        elif not SALA:
            mostrar_mensaje("Varias salas" if datos.get("estado") == "varias_salas" else "Esperando sala")
    except Exception as exc:
        print("Buscando sala: sin respuesta del servidor:", exc)
        if not SALA:
            mostrar_mensaje("Sin servidor")
    finally:
        if resp is not None:
            resp.close()


def manejar_botones():
''',
    'MicroPython: función buscar sala')
mp = cambio(mp,
    '    global estado_juego, ultimo_btn_start, ultimo_btn_reset, ultimo_btn_mode\n',
    '    global estado_juego, ultimo_btn_start, ultimo_btn_reset, ultimo_btn_mode\n    if not SALA:\n        return  # No controla otra partida por accidente.\n',
    'MicroPython: no pulsar si sin sala')
mp = cambio(mp,
    '    ultima_consulta = ahora\n\n    url = "{}/oled/{}".format(SERVIDOR, SALA)',
    '    ultima_consulta = ahora\n    if not SALA:\n        return\n\n    url = "{}/oled/{}".format(SERVIDOR, SALA)',
    'MicroPython: consulta OLED')
mp = cambio(mp,
    '        manejar_botones()  # Lee botones y envia comandos HTTP\n',
    '        buscar_sala_automatica()  # Descubre la sala sin configurarla\n        manejar_botones()  # Lee botones y envia comandos HTTP\n',
    'MicroPython: bucle principal')

# ARDUINO: const SALA -> String salaActual
ino = cambio(ino,
    'const char* SALA = "ABC123"; // Copiar código de la sala creado en la aplicación.',
    'String salaActual = ""; // Detectada desde Python. No configurar código manual.',
    'Arduino: SALA fija')
ino = cambio(ino,
    'unsigned long ultimaConsulta = 0; // Frecuencia sin delay bloqueante.',
    'unsigned long ultimaConsulta = 0; // Frecuencia sin delay bloqueante.\nunsigned long ultimaBusquedaSala = 0; // Busqueda automatica cada dos segundos.',
    'Arduino: marcador temporizador')
ino = cambio(ino,
    'void consultarServidor();\n',
    'void consultarServidor();\nvoid buscarSalaAutomatica();\n',
    'Arduino: prototipos')
ino = cambio(ino,
    '  manejarBotones(); // Lee botones y envía comandos HTTP si se presionan.',
    '  buscarSalaAutomatica(); // Vinculación automática con la sala del servidor.\n  manejarBotones(); // Lee botones y envía comandos HTTP si se presionan.',
    'Arduino: loop')
ino = cambio(ino,
    '// --- Maneja los 3 botones físicos ---\n',
    '''// --- Descubre la sala sin editar firmware ni introducir códigos manuales ---
void buscarSalaAutomatica() {
  if (millis() - ultimaBusquedaSala < 2000) return;
  ultimaBusquedaSala = millis();

  HTTPClient http;
  http.setTimeout(1500);
  http.begin(String(SERVIDOR) + "/esp32/sala-automatica");
  int codigo = http.GET();
  if (codigo != 200) {
    http.end();
    if (salaActual.isEmpty()) mensaje("Sin servidor");
    return;
  }
  JsonDocument datos;
  auto error = deserializeJson(datos, http.getString());
  http.end();
  if (error) return;
  String nueva = datos["sala"].isNull() ? "" : datos["sala"].as<String>();
  String estado = datos["estado"] | "sin_sala";
  if (nueva != salaActual) {
    salaActual = nueva;
    estadoJuego = "sin sala";
    if (!salaActual.isEmpty()) {
      Serial.println("Zunpi: sala vinculada automaticamente: " + salaActual);
      mensaje("Sala conectada");
    } else {
      mensaje(estado == "varias_salas" ? "Varias salas" : "Esperando sala");
    }
  } else if (salaActual.isEmpty()) {
    mensaje(estado == "varias_salas" ? "Varias salas" : "Esperando sala");
  }
}

// --- Maneja los 3 botones físicos ---
''',
    'Arduino: función buscar sala')
ino = cambio(ino,
    'void manejarBotones() {\n',
    'void manejarBotones() {\n  if (salaActual.isEmpty()) return; // Nunca controla una sala desconocida.\n',
    'Arduino: protección botones')
ino = ino.replace('String(SALA)', 'salaActual')
ino = cambio(ino,
    '  ultimaConsulta = millis();\n\n  HTTPClient consulta;',
    '  ultimaConsulta = millis();\n  if (salaActual.isEmpty()) return;\n\n  HTTPClient consulta;',
    'Arduino: consulta OLED')
ino = cambio(ino,
    '  consulta.begin(String(SERVIDOR) + "/oled/" + SALA);',
    '  consulta.begin(String(SERVIDOR) + "/oled/" + salaActual);',
    'Arduino: /oled dinámica')

# Escribir solo luego de verificar todas las transformaciones.
for path, texto in zip(TARGETS, (sv, mp, ino)):
    original = path.read_text(encoding='utf-8')
    if original == texto:
        continue
    respaldo = path.with_name(path.name + '.bak-sala-automatica')
    if not respaldo.exists():
        respaldo.write_text(original, encoding='utf-8')
    path.write_text(texto, encoding='utf-8')
    print('Actualizado:', path.relative_to(ROOT))

py_compile.compile(str(TARGETS[0]), doraise=True)
py_compile.compile(str(TARGETS[1]), doraise=True)
print('Correcto: Python y MicroPython sin errores de sintaxis.')
print('NOTA: necesitás reiniciar el servidor y volver a cargar el firmware del ESP32.')
print('La configuración Wi-Fi y la IP de los archivos originales permanecen intactas.')
