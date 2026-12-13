# Zunpi ESP32 / MicroPython - red autonoma y diagnosticos en OLED.
# OLED SSD1306 SDA=21 SCL=22; botones 4,5,18; LEDs verde 19, amarillo 23, rojo 25.
# Las claves Wi-Fi NO se guardan en este archivo. Requiere config.py local.
import time
import network
import socket
from machine import Pin, I2C
from ssd1306 import SSD1306_I2C
try:
    import urequests
except ImportError:
    import requests as urequests

OLED = SSD1306_I2C(128, 64, I2C(0, scl=Pin(22), sda=Pin(21), freq=100000), addr=0x3C)
BTNS = (Pin(4, Pin.IN, Pin.PULL_UP), Pin(5, Pin.IN, Pin.PULL_UP), Pin(18, Pin.IN, Pin.PULL_UP))
LED_VERDE, LED_AMARILLO, LED_ROJO = Pin(19, Pin.OUT), Pin(23, Pin.OUT), Pin(25, Pin.OUT)
for led in (LED_VERDE, LED_AMARILLO, LED_ROJO):
    led.off()

ERROR_CONFIG = ""
try:
    from config import RED, CLAVE, SERVIDOR
    RED = str(RED).strip()
    CLAVE = str(CLAVE)
    SERVIDOR = str(SERVIDOR).rstrip("/")
    if not RED:
        ERROR_CONFIG = "SSID sin configurar"
except Exception as error:
    RED, CLAVE, SERVIDOR = "", "", ""
    ERROR_CONFIG = "Config invalida"
    print("Zunpi: config.py faltante o incorrecto:", type(error).__name__)

try:
    from ap_config import SSID_AP, CLAVE_AP
except ImportError:
    SSID_AP = CLAVE_AP = ""

SERVIDOR_AP = "http://192.168.4.250:8001"
WIFI_REINTENTO_MS = 12000
BUSQUEDA_MS = 6000
SALA_MS = 2000
PUNTOS_MS = 1000
PANTALLA_MS = 300
ANTIRREBOTE_MS = 45
PULSACION_LARGA_MS = 850
FIRMA = b"ZUNPI_DISCOVER_V1"
RESPUESTA = "ZUNPI_SERVER_V1|"
PUERTO_DESCUBRIMIENTO = 8002
wlan = network.WLAN(network.STA_IF)
wlan.active(not SSID_AP)
ap = None
if SSID_AP:
    ap = network.WLAN(network.AP_IF)
    ap.active(True)
    ap.ifconfig(("192.168.4.1", "255.255.255.0", "192.168.4.1", "192.168.4.1"))
    ap.config(essid=SSID_AP, password=CLAVE_AP, authmode=network.AUTH_WPA2_PSK, channel=6)
    print("Zunpi: punto de acceso activo:", SSID_AP, ap.ifconfig()[0])
servidor = SERVIDOR_AP if ap else SERVIDOR
servidor_ok = False
sala = ""
estados = "sin sala"
pausada = False
jugadores = []
pagina = 0
ultimo_nivel = [b.value() for b in BTNS]
nivel_leido = ultimo_nivel[:]
nivel_desde = [time.ticks_ms()] * 3
inicio_b3 = None
ultima_wifi = time.ticks_add(time.ticks_ms(), -WIFI_REINTENTO_MS)
ultima_descubrimiento = time.ticks_add(time.ticks_ms(), -BUSQUEDA_MS)
ultima_sala = time.ticks_add(time.ticks_ms(), -SALA_MS)
ultima_puntos = time.ticks_add(time.ticks_ms(), -PUNTOS_MS)
ultima_pantalla = time.ticks_add(time.ticks_ms(), -PANTALLA_MS)
intento_wifi = False
estado_wifi_texto = "Iniciando"
situacion_sala = "sin_sala"
ultimo_aviso = ""
aviso_hasta = time.ticks_ms()


def lapso(ahora, anterior, intervalo):
    return time.ticks_diff(ahora, anterior) >= intervalo


def corto(valor, largo=16):
    texto = str(valor)
    reemplazos = {"á":"a", "é":"e", "í":"i", "ó":"o", "ú":"u", "ñ":"n", "Á":"A", "É":"E", "Í":"I", "Ó":"O", "Ú":"U", "Ñ":"N"}
    return "".join(c for c in (reemplazos.get(c, c) for c in texto) if 32 <= ord(c) <= 126)[:largo]


def aviso(texto, segundos=2):
    global ultimo_aviso, aviso_hasta
    ultimo_aviso = corto(texto)
    aviso_hasta = time.ticks_add(time.ticks_ms(), segundos * 1000)
    print("Zunpi:", texto)


def wifi_estado():
    try:
        valor = wlan.status()
    except Exception:
        return "Estado desconocido"
    # En ESP32 MicroPython: -3 clave incorrecta, -2 red no encontrada, -1 fallo.
    if valor == getattr(network, "STAT_WRONG_PASSWORD", -3):
        return "Clave incorrecta"
    if valor == getattr(network, "STAT_NO_AP_FOUND", -2):
        return "Red no hallada"
    if valor == getattr(network, "STAT_CONNECT_FAIL", -1):
        return "Fallo conexion"
    return "Estado WiFi " + str(valor)


def mantener_wifi(ahora):
    global ultima_wifi, intento_wifi, estado_wifi_texto, servidor, servidor_ok, sala, estados, jugadores
    if ERROR_CONFIG:
        estado_wifi_texto = ERROR_CONFIG
        return False
    if wlan.isconnected():
        if estado_wifi_texto != "Conectado":
            print("Zunpi: WiFi conectado, IP:", wlan.ifconfig()[0])
            aviso("WiFi OK")
            estado_wifi_texto = "Conectado"
        intento_wifi = False
        return True

    # Se conserva la capacidad de usar MODE aunque no haya Wi-Fi.
    servidor_ok = False
    sala = ""
    jugadores = []
    estados = "sin sala"
    estado_actual = wifi_estado()
    if intento_wifi and estado_actual in ("Clave incorrecta", "Red no hallada", "Fallo conexion"):
        estado_wifi_texto = estado_actual
    elif intento_wifi:
        estado_wifi_texto = "Conectando WiFi"

    if lapso(ahora, ultima_wifi, WIFI_REINTENTO_MS):
        ultima_wifi = ahora
        intento_wifi = True
        try:
            wlan.disconnect()
        except Exception:
            pass
        try:
            wlan.connect(RED, CLAVE)
            estado_wifi_texto = "Conectando WiFi"
            print("Zunpi: conectando a red 2.4GHz, codigo:", wlan.status())
        except Exception as error:
            estado_wifi_texto = "Error de WiFi"
            print("Zunpi: error Wi-Fi:", error)
    return False


def red_activa():
    return ap.active() if ap else wlan.isconnected()


def descubrir_servidor(ahora):
    global ultima_descubrimiento, servidor, servidor_ok
    if not lapso(ahora, ultima_descubrimiento, BUSQUEDA_MS):
        return
    ultima_descubrimiento = ahora
    sock = None
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.settimeout(0.7)
        try:
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        except Exception:
            pass
        sock.sendto(FIRMA, ("255.255.255.255", PUERTO_DESCUBRIMIENTO))
        respuesta, origen = sock.recvfrom(128)
        dato = respuesta.decode("utf-8").strip()
        if dato.startswith(RESPUESTA):
            destino = dato[len(RESPUESTA):].rstrip("/")
            # Se acepta solo http local y el puerto del juego, no direcciones arbitrarias.
            if destino == "http://{}:8001".format(origen[0]):
                if servidor != destino:
                    servidor = destino
                    servidor_ok = False
                    print("Zunpi: servidor descubierto:", servidor)
                    aviso("Servidor hallado")
    except (OSError, ValueError) as error:
        # Si el router bloquea broadcast, se mantiene la direccion de respaldo.
        if not servidor and SERVIDOR:
            servidor = SERVIDOR
        print("Zunpi: busqueda de servidor:", error)
    finally:
        if sock:
            sock.close()


def obtener(ruta):
    respuesta = None
    try:
        respuesta = urequests.get(servidor + ruta, timeout=2)
        if respuesta.status_code != 200:
            raise OSError("HTTP " + str(respuesta.status_code))
        return respuesta.json()
    finally:
        if respuesta is not None:
            respuesta.close()


def comando(ruta):
    respuesta = None
    try:
        respuesta = urequests.post(servidor + ruta, timeout=2)
        if respuesta.status_code != 200:
            raise OSError("HTTP " + str(respuesta.status_code))
        resultado = respuesta.json()
        if resultado.get("error"):
            aviso(corto(resultado["error"], 16), 3)
            return
        aviso("Orden enviada", 1)
    except Exception as error:
        print("Zunpi: error de boton:", error)
        aviso("Error de boton", 2)
    finally:
        if respuesta is not None:
            respuesta.close()


def buscar_sala(ahora):
    global ultima_sala, sala, estados, pausada, jugadores, servidor_ok, situacion_sala
    if not servidor or not lapso(ahora, ultima_sala, SALA_MS):
        return
    ultima_sala = ahora
    try:
        datos = obtener("/esp32/sala-automatica")
        servidor_ok = True
        situacion_sala = datos.get("estado", "sin_sala")
        nueva = datos.get("sala") or ""
        if nueva != sala:
            sala = nueva
            estados = "espera" if sala else "sin sala"
            pausada = False
            jugadores = []
            aviso("Sala detectada" if sala else "Sin sala")
    except Exception as error:
        servidor_ok = False
        print("Zunpi: servidor no responde:", error)


def consultar_partida(ahora):
    global ultima_puntos, estados, pausada, jugadores, servidor_ok
    if not sala or not servidor or not lapso(ahora, ultima_puntos, PUNTOS_MS):
        return
    ultima_puntos = ahora
    try:
        info = obtener("/oled/" + sala)
        estados = info.get("estado", "sin sala")
        pausada = bool(info.get("pausada", False))
        jugadores = info.get("jugadores") or []
        servidor_ok = True
    except Exception as error:
        servidor_ok = False
        print("Zunpi: error al consultar partida:", error)


def orden_panel(accion):
    if not red_activa() or not servidor_ok or not sala:
        aviso("Sin sala/red")
        return
    comando("/control/{}/{}".format(sala, accion))


def botones(ahora):
    global pagina, inicio_b3
    for i, boton in enumerate(BTNS):
        nivel = boton.value()
        if nivel != nivel_leido[i]:
            nivel_leido[i] = nivel
            nivel_desde[i] = ahora
        if nivel == ultimo_nivel[i] or not lapso(ahora, nivel_desde[i], ANTIRREBOTE_MS):
            continue
        ultimo_nivel[i] = nivel
        if i < 2 and nivel == 0:
            orden_panel("alternar" if i == 0 else "reiniciar")
        elif i == 2 and nivel == 0:
            inicio_b3 = nivel_desde[i]
        elif i == 2 and inicio_b3 is not None:
            if lapso(nivel_desde[i], inicio_b3, PULSACION_LARGA_MS):
                pagina = (pagina + 1) % 3
            else:
                orden_panel("reset")
            inicio_b3 = None


def leds(ahora):
    conectado = red_activa() and servidor_ok and bool(sala)
    activo = conectado and estados in ("cuenta", "jugando") and not pausada
    esperando = conectado and (pausada or estados == "espera")
    LED_VERDE.value(int(activo))
    LED_AMARILLO.value(int(esperando))
    LED_ROJO.value(int(not activo and not esperando))


def mostrar(ahora):
    global ultima_pantalla
    if not lapso(ahora, ultima_pantalla, PANTALLA_MS):
        return
    ultima_pantalla = ahora
    OLED.fill(0)
    if pagina == 0:
        OLED.text("ZUNPI - PUNTOS", 0, 0)
        if ap and not servidor_ok:
            OLED.text(corto(SSID_AP), 0, 15)
            OLED.text("Esperando PC", 0, 27)
        elif not ap and ERROR_CONFIG:
            OLED.text("Falta config.py", 0, 15)
        elif not red_activa():
            OLED.text(corto(estado_wifi_texto), 0, 15)
            OLED.text("B3 largo: red", 0, 27)
        elif not servidor_ok:
            OLED.text("WiFi conectado", 0, 15)
            OLED.text("Buscando servidor", 0, 27)
        elif not sala:
            OLED.text("Varias salas" if situacion_sala == "varias_salas" else "Esperando sala", 0, 15)
            OLED.text("Abrir app Zunpi", 0, 27)
        else:
            OLED.text("Sala: " + corto(sala, 10), 0, 10)
            OLED.text("Estado: " + corto(estados, 9), 0, 20)
            if not jugadores:
                OLED.text("Sin jugadores", 0, 31)
            else:
                # Hasta tres jugadores visibles a la vez; alternar al haber cuatro.
                inicio = (ahora // 5000) % 2 if len(jugadores) > 3 else 0
                for i, jugador in enumerate(jugadores[inicio * 3:inicio * 3 + 3]):
                    linea = "{} {} {}".format(inicio * 3 + i + 1, corto(jugador.get("nombre", "J"), 8), jugador.get("puntos", 0))
                    OLED.text(corto(linea), 0, 31 + i * 9)
    elif pagina == 1:
        OLED.text("ZUNPI - RED", 0, 0)
        OLED.text("WiFi:" + ("OK" if red_activa() else "NO"), 0, 11)
        if red_activa():
            ip = ap.ifconfig()[0] if ap else wlan.ifconfig()[0]
            OLED.text(corto(ip), 0, 21)
        else:
            OLED.text(corto(estado_wifi_texto), 0, 21)
        OLED.text("Servidor:" + ("OK" if servidor_ok else "NO"), 0, 32)
        OLED.text("Sala:" + corto(sala or "ninguna", 10), 0, 43)
    else:
        OLED.text("ZUNPI BOTONES", 0, 0)
        OLED.text("B1 JUGAR/PAUSA", 0, 13)
        OLED.text("B2 REINICIAR", 0, 25)
        OLED.text("B3 INICIO", 0, 37)
        OLED.text("B3 largo: vista", 0, 48)
    if ultimo_aviso and time.ticks_diff(aviso_hasta, ahora) > 0:
        OLED.fill_rect(0, 55, 128, 9, 0)
        OLED.text(corto(ultimo_aviso), 0, 56)
    OLED.show()


def main():
    print("Zunpi ESP32, WiFi automatico y 3 botones")
    if ERROR_CONFIG:
        print("Zunpi:", ERROR_CONFIG, "- ejecutar configurador local")
    while True:
        ahora = time.ticks_ms()
        try:
            if ap or mantener_wifi(ahora):
                # Descubrimiento UDP si el servidor cambia de IP. Respaldo: SERVIDOR.
                if not ap and not servidor_ok:
                    descubrir_servidor(ahora)
                buscar_sala(ahora)
                consultar_partida(ahora)
            botones(ahora)
            leds(ahora)
            mostrar(ahora)
        except Exception as error:
            print("Zunpi: error en bucle:", error)
            aviso("Reintentando")
        time.sleep_ms(25)


if __name__ == "__main__":
    main()
