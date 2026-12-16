# Kinex32

Arcade local de **Jaime Montiel e Isaias Miranda**. El ESP32 crea la red, sirve el juego web y guarda las marcas. Cada teléfono ejecuta la partida. La versión 1.3.1 permite entrar desde el navegador o la app Android.

[Descargar Kinex32 para Android ARM64](https://github.com/JMontiel016/proyecto_almanaque/releases/latest/download/Kinex32.apk) · [Versiones y sumas de verificación](https://github.com/JMontiel016/proyecto_almanaque/releases) · [Código en ZIP](https://github.com/JMontiel016/proyecto_almanaque/archive/refs/heads/main.zip)

## Jugar con una placa preparada

1. Alimentá la placa por USB. Esperá la luz verde. El Wi-Fi arranca con la pantalla apagada.
2. Pulsá el botón 1 y escaneá **WI-FI** o elegí **Kinex32** en Ajustes con clave `jugar321`. Aceptá seguir conectado aunque el teléfono avise que falta internet.
3. Usá el botón 2 para alternar entre **WI-FI** y **WEB** para jugar en tu navegador. El botón 3 muestra **APK** para Android. También podés escribir [http://192.168.4.1/](http://192.168.4.1/) en el navegador de un equipo conectado.
4. En la app, el lector acepta el QR **WI-FI** y el de **WEB**. Si se solicita, permití los dispositivos cercanos y tocá **Conectar**. En versiones anteriores de Android puede hacer falta el permiso de ubicación para descubrir la red. Con la cámara normal del celular, WEB abre el navegador y requiere estar conectado a la placa.
5. Escribí un alias de hasta 16 caracteres, elegí el juego y tocá **Jugar**. En la app permití la cámara. Si perdés el Wi-Fi, volvé a la red de la placa para continuar.

| Juego | Android con cámara | Navegador | Puntos |
|---|---|---|---|
| Dino | Cuerpo entero, salto con ambos pies y desplazamiento lateral | Saltar y flechas para regular la velocidad | Distancia recorrida |
| Ptero | Subí o bajá la mano y centrá para mantener altura | Mantené arriba o abajo y soltá para estabilizar | 100 por cruce y 1 por segundo |
| Viborita | Mové la mano hacia el giro | Flechas de dirección | 10 por manzana, tres por nivel |

En **Ranking**, elegí App o Web. Cada juego tiene su propia clasificación por plataforma. Las 25 mejores marcas se guardan en esa placa. Los alias que solo cambian en mayúsculas cuentan como la misma persona. En **Acerca de** encontrás las reglas y los QR desplegables.

## Conseguir la app

- **Primer teléfono**. Pulsá el botón 3. Si la pantalla indica INTERNET, usá datos móviles o Wi-Fi con internet para escanearlo antes de entrar a la sala. También podés usar el enlace superior. Abrí el archivo y confirmá la instalación. Si Android solicita permiso para instalar desde el navegador, concedelo solo para esta instalación y luego revocalo. Volvé a Kinex32 para jugar.
- **Otros Android sin internet**. Mantené abierta Kinex32 en un Android ya instalado, conectado a la placa y con pantalla activa. Desde el segundo, en la misma red, escaneá APK o abrí [http://192.168.4.1/apk](http://192.168.4.1/apk). Cuando la OLED muestre WI-FI LOCAL, abrí el código y tocá Descargar Kinex32. El ESP32 entrega el instalador por partes y verifica su SHA-256 antes de enviar el último bloque. La memoria de esta placa no alcanza para guardar el instalador.
- **Si no aparece**. Verificá que el anfitrión indique «Conectado a Kinex32». Esperá unos segundos y reintentá. Si el navegador intenta salir por datos móviles, elegí mantener la red local. La alternativa de GitHub requiere internet.
- **Verificación**. Usá equipos de confianza. Compará `sha256sum Kinex32.apk` con el archivo SHA256SUMS de la versión publicada. La compilación está firmada con una clave de desarrollo para mantener las instalaciones de prueba. Una compilación con otra firma no actualiza la anterior.

## Preparar un ESP32

Configuración probada con ESP32 y MicroPython 1.24.1, OLED SSD1306 I²C 128 × 64 en 0x3C y Linux. Si la placa viene vacía, instalá primero el [firmware MicroPython de tu modelo](https://micropython.org/download/). Conectá los componentes sin alimentación y usá masa común.

Con el USB a la izquierda y la antena a la derecha, D25 está en la fila superior. Las otras señales utilizadas se encuentran en la fila inferior. Los dos GND comparten masa.

| Componente | Etiqueta en la placa | Función |
|---|---|---|
| OLED | 3V3 a VCC, GND a GND | Alimentación |
| OLED | D21 a SDA, D22 a SCL | Datos y reloj a 100 kHz |
| Botón 1 | D4 a GND | Encender la pantalla en Wi-Fi o apagarla |
| Botón 2 | D5 a GND | Alternar entre Wi-Fi y WEB. Dejar suelto al arrancar |
| Botón 3 | D18 a GND | Abrir el QR de descarga de Android |
| LED verde | D19 | Servidor listo |
| LED amarillo | D23 | Inicio |
| LED rojo | D25 | Fallo de pantalla o arranque |

En cada LED conectá una resistencia de 220 Ω entre su pin y el ánodo. El cátodo va a GND.

Con GitHub CLI, Python 3.11 o posterior y acceso al puerto serie, ejecutá desde una terminal Bash.

```bash
gh repo clone JMontiel016/proyecto_almanaque -- --depth=1
cd proyecto_almanaque
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/mpremote connect list
bash instalar_kinex32.sh /dev/ttyUSB0
```

Reemplazá el puerto por el detectado. El script respalda los archivos que va a reemplazar en `respaldos/`, transfiere los recursos web ya compilados, verifica SHA-256 y reinicia. Conservá una copia aparte de tus marcas antes de cambiar el firmware. Desde un equipo unido a Kinex32, `curl http://192.168.4.1/salud` debe devolver el nombre del juego. El valor `apk` puede ser nulo si nadie comparte la app.

## Compilar y modificar

Con Flutter estable en PATH, SDK de Android configurado, Java 17, Python 3, gzip e internet, comprobá `flutter doctor` y ejecutá en la raíz del proyecto.

```bash
bash preparar_android.sh
# Opcional con un Android autorizado por USB
adb install -r Kinex32.apk
```

El script obtiene y verifica los modelos MediaPipe, resuelve dependencias, genera el motor web, analiza Dart, ejecuta las pruebas y produce `Kinex32.apk` para ARM64. Si modificás la web o el motor, repetí la instalación en el ESP32. El ZIP del código excluye los modelos descargables, el APK, las copias locales y los manuales.

| Archivo o carpeta | Responsabilidad |
|---|---|
| aplicacion/lib/juego/motor.dart | Niveles, movimiento, colisiones y puntaje compartidos |
| aplicacion/lib/servicios/local.dart y postura.dart | Traducen la cámara a entradas de juego mediante MainActivity y MediaPipe |
| aplicacion/lib/servicios/kinex.dart | Comunicación con la sala y envío del APK por Wi-Fi |
| aplicacion/tool/web.dart | Puente del motor con la página del navegador |
| esp32/kinex/main.py | Red, peticiones HTTP, botones, pantalla y archivos de marcas |
| esp32/kinex/index.html y descarga.html | Interfaz de juego y alternativa de instalación |
| herramientas/kinex_qr.py y laberintos.py | Regeneración opcional de códigos y mapas desde la raíz |

La sala usa HTTP en una red compartida. Los puntos son declarados por cada cliente. Usá alias y reservá la red para participantes de confianza.

Para publicar una nueva versión, actualizá APK_BYTES y APK_SHA en esp32/kinex/main.py con el tamaño y SHA-256 del APK oficial. El QR público apunta a la página de descarga en GitHub Pages configurada desde la carpeta docs. El servidor local ofrece el APK de la versión configurada.
