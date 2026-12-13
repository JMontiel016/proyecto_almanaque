#!/usr/bin/env bash
# Ejecuta Zunpi y su túnel HTTPS mientras la PC está encendida.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
command -v ngrok >/dev/null

bash iniciar.sh &
servidor_pid=$!
trap 'kill "$servidor_pid" 2>/dev/null || true' EXIT

for intento in {1..20}; do
  kill -0 "$servidor_pid"
  if curl --noproxy '*' -fsS --max-time 1 http://127.0.0.1:8001/salud >/dev/null 2>&1; then
    ngrok http http://127.0.0.1:8001 --traffic-policy-file "$PWD/ngrok-zunpi.yml" --inspect=false
    exit
  fi
  sleep 1
done
echo 'El servidor Zunpi no respondió en el puerto 8001.' >&2
exit 1
