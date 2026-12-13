#!/usr/bin/env python3
"""Actualiza solo esp32/main.py del proyecto Zunpi; conserva credenciales locales.

Uso: python3 instalar_esp32_completo.py ~/Descargas/proyecto_almanaque-main
No cambia servidor, Flutter ni la placa; el firmware se sube después con mpremote.
"""
import ast
import os
from pathlib import Path
import re
import shutil
import sys
from datetime import datetime

if len(sys.argv) != 2:
    raise SystemExit("Uso: python3 instalar_esp32_completo.py RUTA_PROYECTO")
root = Path(sys.argv[1]).expanduser().resolve()
main = root / "esp32" / "main.py"
server = root / "servidor" / "servidor.py"
template = Path(__file__).parent / "esp32" / "main.py"
if not main.exists() or not server.exists() or not template.exists():
    raise SystemExit("Faltan archivos de Zunpi; revisá las rutas del proyecto y del parche.")
if "/esp32/sala-automatica" not in server.read_text(encoding="utf-8"):
    raise SystemExit("Primero aplicá el parche de sala automática al servidor Python.")
actual = main.read_text(encoding="utf-8")
config_path = root / "esp32" / "config.py"
if not config_path.exists():
    valores = {}
    for clave in ("RED", "CLAVE", "SERVIDOR"):
        # Solo líneas de asignación NO comentadas. La contraseña nunca se imprime.
        coincidencias = re.findall(r"^" + clave + r"\s*=\s*((?:\"[^\"\n]*\"|'[^'\n]*'))", actual, re.MULTILINE)
        if len(coincidencias) != 1:
            raise SystemExit("No se encontró configuración " + clave + " en esp32/main.py. Sin cambios.")
        valores[clave] = ast.literal_eval(coincidencias[0])
    if not all(isinstance(v, str) and v.strip() for v in valores.values()):
        raise SystemExit("Configuración Wi-Fi o dirección de servidor vacía; no se modifica ningún archivo.")
    # Validar que no queden valores de ejemplo; usuario puede editar su main.py antes.
    if valores["RED"].startswith("TU_") or valores["CLAVE"].startswith("TU_"):
        raise SystemExit("Tenés credenciales Wi-Fi de ejemplo. Configuralas en esp32/main.py antes de aplicar.")
    contenido = "# Configuracion local; NO subir a GitHub\n"
    for clave in ("RED", "CLAVE", "SERVIDOR"):
        contenido += clave + " = " + repr(valores[clave]) + "\n"
else:
    contenido = None

sello = datetime.now().strftime("%Y%m%d-%H%M%S")
respaldo = root / "esp32" / ("main.py.bak-completo-" + sello)
shutil.copy2(main, respaldo)
if contenido is not None:
    fd = os.open(str(config_path), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(contenido)
    # Evitar que la clave de Wi-Fi entre accidentalmente en Git.
    gitignore = root / ".gitignore"
    linea = "esp32/config.py"
    actual_ignore = gitignore.read_text(encoding="utf-8") if gitignore.exists() else ""
    if linea not in actual_ignore.splitlines():
        with gitignore.open("a", encoding="utf-8") as f:
            f.write(("\n" if actual_ignore and not actual_ignore.endswith("\n") else "") + linea + "\n")
main.write_bytes(template.read_bytes())
print("Actualizado: esp32/main.py (version automatica y 3 botones)")
print("Respaldo: " + str(respaldo))
print("Configuracion guardada en esp32/config.py (sin mostrar credenciales)")
print("Siguiente paso: reiniciar Python y cargar los archivos MicroPython al ESP32.")
