# Zunpi 0.4 — Sala automática para ESP32

## Qué cambia

- `servidor/servidor.py`: nuevo endpoint `GET /esp32/sala-automatica`.
- `esp32/main.py`: MicroPython consulta la sala cada 2 segundos; elimina el código `ABC123` fijo.
- `esp32/pantalla_oled.ino`: versión Arduino equivalente.
- `aplicacion/` (Flutter): no cambia. Su QR ya contiene la sala y el servidor; la app la usa automáticamente.

**Regla de seguridad:** si hay exactamente una sala (o exactamente una activa entre reservas), se asigna; si hay varias activas, no se selecciona una al azar. En ese caso muestra «Varias salas». No se empareja un dispositivo físicamente con el QR: el ESP32 no tiene escáner QR.

## 1. Aplicar sobre tu proyecto Ubuntu

Descargá `activar_sala_automatica_zunpi.py` y ejecutá:

```bash
python3 ~/Descargas/activar_sala_automatica_zunpi.py \
  "$HOME/Descargas/proyecto_almanaque-main"
```

Esto deja una copia `.bak-sala-automatica` de cada archivo modificado, y conserva la red, la contraseña y la dirección IP ya configuradas en el ESP32.

## 2. Reiniciar Python

El servidor anterior debe detenerse y reiniciarse para cargar el nuevo endpoint. Primero verificá quién escucha:

```bash
sudo ss -ltnp 'sport = :8001'
```

Si corresponde a Zunpi, detené ese PID real con `kill PID_REAL` y levantá:

```bash
cd ~/Descargas/proyecto_almanaque-main/servidor
source .venv/bin/activate
bash iniciar.sh
```

En una segunda terminal:

```bash
curl http://127.0.0.1:8001/esp32/sala-automatica
```

Sin salas, devuelve `{"estado":"sin_sala","sala":null}`. Tras crear una sola sala en Flutter, devuelve `{"estado":"vinculada","sala":"CODIGO"}`.

## 3. Volver a cargar el firmware en el ESP32

**Importante:** actualizar archivos de Ubuntu NO cambia automáticamente el firmware instalado en la placa. Si la OLED muestra un mensaje de otro firmware, hay que volver a grabar el nuevo.

### Si usás MicroPython

Instalá el programa de carga con:

```bash
python3 -m pip install --user mpremote
```

O si usás un entorno virtual, activalo antes e instalá `mpremote` allí. Averiguá el puerto serie:

```bash
ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null
```

Con el puerto real (ejemplo `/dev/ttyUSB0`), desde la raíz del proyecto:

```bash
cd ~/Descargas/proyecto_almanaque-main
mpremote connect /dev/ttyUSB0 fs cp esp32/ssd1306.py :ssd1306.py
mpremote connect /dev/ttyUSB0 fs cp esp32/urequests.py :urequests.py
mpremote connect /dev/ttyUSB0 fs cp esp32/main.py :main.py
mpremote connect /dev/ttyUSB0 reset
```

Conservá la IP del servidor de tu LAN en `esp32/main.py` (`SERVIDOR`); **no** uses `127.0.0.1` para el ESP32.

### Si usás Arduino IDE

Abrí `esp32/pantalla_oled.ino`, verificá SSID/clave/IP, elegí placa y puerto correctos y tocá **Upload**. Requiere ArduinoJson 7, Adafruit GFX y Adafruit SSD1306. No cargues `main.py` de MicroPython junto con el `.ino`.

## 4. Probar

1. Poné el ESP32 y Ubuntu en la misma red local.
2. Levantá Python y verificá `/salud`.
3. Abrí Zunpi en Flutter y tocá **Jugar** o **Crear sala e invitar por QR**.
4. El ESP32 consulta automáticamente `/esp32/sala-automatica`; no hay que ingresar códigos en el firmware. El QR se usa para invitar otros teléfonos.
5. Cuando el ESP32 tiene sala, la OLED pasa a mostrar los jugadores/puntajes. Al cerrar la sala, vuelve a esperar una nueva.

Si hay dos salas simultáneas, se evita la vinculación incorrecta y se muestra «Varias salas». Para vincular varios ESP32 a distintas salas, haría falta un mecanismo de emparejamiento por dispositivo.
