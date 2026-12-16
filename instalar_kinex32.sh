#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
port=${1:-/dev/ttyUSB0}
mp=.venv/bin/mpremote
respaldo="respaldos/kinex-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$respaldo"
lista=$("$mp" connect "$port" fs ls :)
for archivo in main.py ssd1306.py codigos.py icono.jpg descarga.html index.html motor.gz; do
  if grep -q " $archivo$" <<<"$lista"; then
    "$mp" connect "$port" fs cp ":$archivo" "$respaldo/$archivo"
  fi
done
"$mp" connect "$port" fs cp esp32/ssd1306.py esp32/kinex/{codigos.py,icono.jpg,descarga.html,index.html,motor.gz,main.py} :
.venv/bin/python herramientas/verificar_kinex.py "$port"
"$mp" connect "$port" reset
