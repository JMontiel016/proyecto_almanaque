#!/usr/bin/env bash
# Copia los archivos al ESP32 MicroPython. No cambia pines ni borra memoria completa.
set -euo pipefail
ROOT="${1:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"
PUERTO="${2:-auto}"
if [[ ! -s "$ROOT/esp32/config.py" && ! -s "$ROOT/esp32/ap_config.py" ]]; then
  echo 'Falta config.py (red existente) o ap_config.py (punto de acceso).' >&2
  exit 1
fi
if [[ ! -f "$ROOT/esp32/main.py" ]]; then
  echo 'Falta esp32/main.py' >&2
  exit 1
fi
if command -v mpremote >/dev/null 2>&1; then
  MP=(mpremote)
elif [[ -x "$ROOT/servidor/.venv/bin/python" ]]; then
  MP=("$ROOT/servidor/.venv/bin/python" -m mpremote)
else
  echo 'Falta mpremote. Instalá: "$ROOT/servidor/.venv/bin/python" -m pip install mpremote' >&2
  exit 1
fi
if [[ "$PUERTO" == auto ]]; then
  CONEXION=(auto)
else
  CONEXION=("$PUERTO")
fi
archivos=("$ROOT/esp32/ssd1306.py" "$ROOT/esp32/urequests.py")
for archivo in config.py ap_config.py; do
  if [[ -s "$ROOT/esp32/$archivo" ]]; then
    archivos+=("$ROOT/esp32/$archivo")
  fi
done
archivos+=("$ROOT/esp32/main.py")
"${MP[@]}" connect "${CONEXION[@]}" fs cp "${archivos[@]}" :
"${MP[@]}" connect "${CONEXION[@]}" reset
echo 'Programa cargado. El ESP32 se inicia automáticamente.'
echo 'Para ver diagnósticos: mpremote connect auto repl (Ctrl+] para salir).'
