# Kinex32, MicroPython ESP32
import asyncio
import gc
import json
import network
import os
import time
from machine import Pin, I2C, reset
from ssd1306 import SSD1306_I2C
from codigos import QR

# Letras impresas en la placa de 30 pines. Los pulsadores cierran a GND.
# D4 pantalla, D5 Wi-Fi/web, D18 descarga. D19, D23 y D25 son los LED.
encender = Pin(4, Pin.IN, Pin.PULL_UP)
cambio = Pin(5, Pin.IN, Pin.PULL_UP)
descarga = Pin(18, Pin.IN, Pin.PULL_UP)
verde = Pin(19, Pin.OUT, value=0)
amarillo = Pin(23, Pin.OUT, value=1)
rojo = Pin(25, Pin.OUT, value=0)
oled = None

def conectar_oled():
    global oled
    for intento in range(3):
        try:
            bus = I2C(0, scl=Pin(22), sda=Pin(21), freq=100000)
            time.sleep_ms(100)
            oled = SSD1306_I2C(128, 64, bus, addr=60)
            rojo.off()
            return
        except OSError:
            time.sleep_ms(150)
    rojo.on()

# La primera instalación usa GitHub. La transferencia local requiere un Android activo.
apk_local = False
clientes = 0

def pantalla(indice):
    global oled
    if oled is None:
        conectar_oled()
    if oled is None:
        return
    try:
        oled.fill(0)
        matriz = QR[3 if indice == 1 and not apk_local else indice]
        margen = 32 - len(matriz)
        oled.fill_rect(0, 0, 64, 64, 1)
        for y, fila in enumerate(matriz):
            for x in range(len(matriz)):
                if fila & (1 << x):
                    oled.fill_rect(margen + x*2, margen + y*2, 2, 2, 0)
        if indice == 0:
            rotulos = ('1 WI-FI','Kinex32','jugar321','En red:'+str(clientes))
        elif indice == 1:
            rotulos = ('3 APK', 'ANDROID', 'WI-FI' if apk_local else 'INTERNET',
                       'LOCAL' if apk_local else 'DATOS')
        else:
            rotulos = ('2 WEB','JUGAR','EN LA','WEB')
        for i, linea in enumerate(rotulos):
            oled.text(linea,64+(64-8*len(linea))//2,4+16*i)
        oled.show()
    except OSError:
        oled = None
        rojo.on()

archivos = {
    '/': ('index.html', 'text/html; charset=utf-8'),
    '/apk': ('descarga.html', 'text/html; charset=utf-8'),
    '/motor.js': ('motor.gz', 'application/javascript'),
}
archivos['/icono.jpg'] = ('icono.jpg','image/jpeg')
anfitriones = {}

# Una presencia por dispositivo y plataforma. Las pulsaciones no escriben flash.
presencias = {}
modos = ('dino','vuelo','vibora')

def numero(dato, maximo):
    if type(dato) != int or not 0 <= dato <= maximo:
        raise ValueError()
    return dato

def validar(marca):
    nombre = marca['nombre'].strip()
    if not 1 <= len(nombre) <= 16:
        raise ValueError()
    return {'nombre':nombre,'puntos':numero(marca['puntos'],9999999),
            'nivel':numero(marca.get('nivel',1),100),
            'avance':numero(marca.get('avance',0),9999999)}

def sala(origen, juego, cuerpo, ip):
    ahora = time.ticks_ms()
    for clave in list(presencias):
        if time.ticks_diff(ahora,presencias[clave][0]) > 8500:
            del presencias[clave]
    d = json.loads(cuerpo.decode())
    estado = d.get('estado','menu')
    if estado not in ('menu','espera','cuenta','jugando','pausa','terminada'):
        raise ValueError()
    fila = validar(d)
    # El anuncio viaja con el pulso de juego aunque la app salga del menú.
    if origen=='app' and d.get('instalador') is True:
        anfitriones[ip]=ahora
    fila['modo'] = juego
    fila['estado'] = estado
    presencias[(ip,origen)] = (ahora,fila)
    resultado = datos('/salud',None,ip)
    ver = d.get('ver')
    if ver in ('app','web'):
        vivos = [v[1] for k,v in presencias.items() if k[1]==ver]
        vivos.sort(key=lambda m:(m['modo']!=juego,-m['puntos']))
        resultado['vivos'] = vivos
        resultado['marcas'] = datos('/ranking/'+ver+'/'+juego,None,ip)
    return resultado

def datos(ruta, cuerpo, ip):
    if ruta == '/salud':
        ahora=time.ticks_ms()
        for host in list(anfitriones):
            if time.ticks_diff(ahora,anfitriones[host])>14000:
                del anfitriones[host]
        return {'juego':'Kinex32','apk':next(iter(anfitriones)) if anfitriones else None}
    if ruta == '/compartir' and cuerpo:
        anfitriones[ip] = time.ticks_ms()
        return True
    _, accion, origen, juego = ruta.split('/')
    if juego == 'zunpi': juego = 'dino'
    if origen not in ('app','web') or juego not in modos:
        raise ValueError()
    if accion == 'sala' and cuerpo:
        return sala(origen,juego,cuerpo,ip)
    archivo = origen+'-'+juego+'.json'
    try:
        with open(archivo) as f:
            tabla = json.load(f)
    except (OSError, ValueError):
        tabla = []
    if accion == 'ranking':
        return tabla
    if accion != 'marca' or not cuerpo:
        raise ValueError()
    marca = validar(json.loads(cuerpo.decode()))
    nombre = marca['nombre']
    puntos = marca['puntos']
    nueva = []
    for fila in tabla:
        if fila['nombre'].lower() == nombre.lower():
            if fila['puntos'] >= puntos:
                return True
        else:
            nueva.append(fila)
    nueva.append(marca)
    nueva.sort(key=lambda m:-m['puntos'])
    nueva = nueva[:25]
    if nueva != tabla:
        with open(archivo+'.tmp','w') as f:
            json.dump(nueva,f)
        os.rename(archivo+'.tmp', archivo)
    return True

async def leer(r):
    metodo, ruta, _ = (await r.readline()).decode().split()
    largo = 0
    while True:
        linea = await r.readline()
        if not linea or linea == b'\r\n':
            break
        if linea.lower().startswith(b'content-length:'):
            largo = int(linea.split(b':')[1])
    if not 0 <= largo <= 512 or metodo not in ('POST','GET'):
        raise ValueError()
    return ruta.split('?')[0], await r.readexactly(largo) if largo and metodo=='POST' else None

# Kinex32 1.3.1 ARM64. Solo se completa una transferencia del APK publicado.
APK_BYTES = 36054635
APK_SHA = 'd5a2ca9322054d06c618f2c9c1b6c9bb734a911112421e0770a523220bfc6d4f'

async def cabecera_apk(lector):
    if b' 200 ' not in (await lector.readline()):
        return False
    largo = 0
    for _ in range(32):
        linea = await lector.readline()
        if linea == b'\r\n':
            return largo == APK_BYTES
        if not linea:
            break
        if linea.lower().startswith(b'content-length:'):
            largo = int(linea.split(b':')[1])
    return False

async def entregar_apk(ip, destino):
    """El navegador permanece en la IP de la placa durante toda la descarga."""
    import hashlib, binascii
    origen = None
    iniciada = False
    try:
        lector, origen = await asyncio.wait_for(asyncio.open_connection(ip,8232),4)
        origen.write(('GET /Kinex32.apk HTTP/1.0\r\nHost: %s\r\nConnection: close\r\n\r\n'%ip).encode())
        await origen.drain()
        if not (await asyncio.wait_for(cabecera_apk(lector),5)):
            return False
        suma = hashlib.sha256()
        faltan = APK_BYTES
        destino.write(('HTTP/1.1 200 OK\r\nContent-Type: application/vnd.android.package-archive\r\nContent-Disposition: attachment; filename="Kinex32.apk"\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n'%faltan).encode())
        iniciada = True
        while faltan:
            bloque = await lector.read(min(4096,faltan))
            if not bloque:
                break
            faltan -= len(bloque)
            suma.update(bloque)
            # Reservar el último bloque hasta verificar el hash del archivo.
            if not faltan and binascii.hexlify(suma.digest()).decode() != APK_SHA:
                break
            destino.write(bloque)
            await destino.drain()
            await asyncio.sleep_ms(0)
        return True
    except Exception:
        return iniciada
    finally:
        if origen:
            origen.close()
            try:
                await origen.wait_closed()
            except OSError:
                pass

async def comprobar_apk(ip):
    """Prueba la ruta fija del APK antes de ofrecer la descarga local."""
    lector, escritor = await asyncio.open_connection(ip,8232)
    try:
        escritor.write(('HEAD /Kinex32.apk HTTP/1.0\r\nHost: %s\r\nConnection: close\r\n\r\n'%ip).encode())
        await escritor.drain()
        return await cabecera_apk(lector)
    finally:
        escritor.close()
        await escritor.wait_closed()

async def localizar_apk():
    # Depurar anuncios vencidos y probar primero el teléfono más reciente.
    datos('/salud',None,None)
    for ip in sorted(anfitriones,key=lambda x:time.ticks_diff(time.ticks_ms(),anfitriones[x])):
        try:
            if await asyncio.wait_for(comprobar_apk(ip),2):
                return ip
        except Exception:
            pass
        anfitriones.pop(ip,None)
    return None

async def atender(r,w):
    """Una petición por conexión. Las respuestas largas usan bloques de 2 KiB."""
    try:
        ruta, cuerpo = await asyncio.wait_for(leer(r), 3)
        if ruta == '/Kinex32.apk':
            host = await localizar_apk()
            if host and await entregar_apk(host,w):
                return
            w.write(b'HTTP/1.1 303 See Other\r\nLocation: /apk?sin=1\r\nCache-Control: no-store\r\nContent-Length: 0\r\nConnection: close\r\n\r\n')
            await w.drain()
            return
        extra = ''
        if ruta in archivos:
            archivo, tipo = archivos[ruta]
            largo = os.stat(archivo)[6]
            if ruta == '/motor.js':
                extra = 'Content-Encoding: gzip\r\n'
        else:
            tipo = 'application/json'
            contenido = json.dumps(datos(ruta,cuerpo,w.get_extra_info('peername')[0])).encode()
            largo = len(contenido)
        w.write(('HTTP/1.1 200 OK\r\nConnection: close\r\nCache-Control: no-store\r\nContent-Type: %s\r\nContent-Length: %d\r\n%s\r\n'%(tipo,largo,extra)).encode())
        if ruta in archivos:
            with open(archivo,'rb') as f:
                while True:
                    bloque = f.read(2048)
                    if not bloque:
                        break
                    w.write(bloque)
                    await w.drain()
                    await asyncio.sleep_ms(0)
        else:
            w.write(contenido)
        await w.drain()
    except Exception:
        try:
            w.write(b'HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n')
            await w.drain()
        except Exception:
            pass
    finally:
        w.close()
        try:
            await w.wait_closed()
        except OSError:
            pass
        gc.collect()

class Panel:
    """Los botones de pantalla no interrumpen HTTP ni las partidas."""
    def __init__(self):
        self.visible = False
        self.indice = 0

    def pulsacion(self, numero):
        global oled
        if numero == 1:
            self.visible = not self.visible
            self.indice = 0
        else:
            # APK es exclusivo del tercero. Desde APK, el segundo vuelve a Wi-Fi.
            if numero == 3:
                self.indice = 1
            else:
                self.indice = 2 if self.visible and self.indice == 0 else 0
            self.visible = True
        print('Boton', numero, 'OLED', self.visible, 'QR', self.indice)
        if self.visible:
            # Reinicializar al despertar recupera una OLED que perdió alimentación.
            if numero == 1:
                oled = None
            pantalla(self.indice)
            if oled is not None:
                oled.poweron()
        elif oled is not None:
            oled.poweroff()

async def recuperar_oled(panel):
    # Reintentar sin bloquear HTTP cuando se vuelve a conectar la pantalla.
    global oled
    while True:
        await asyncio.sleep(2)
        if panel.visible:
            try:
                if oled is None:
                    pantalla(panel.indice)
                else:
                    oled.poweron()
            except OSError:
                oled = None
                rojo.on()

async def actualizar_qr(panel, ap):
    """Actualizar la OLED al cambiar los clientes o la fuente del instalador."""
    global apk_local, clientes
    while True:
        try:
            if panel.visible and panel.indice == 0:
                cantidad = len(ap.status('stations'))
                if cantidad != clientes:
                    clientes = cantidad
                    pantalla(0)
            if anfitriones or apk_local:
                disponible = bool(await localizar_apk())
                if disponible != apk_local:
                    apk_local = disponible
                    if panel.visible and panel.indice == 1:
                        pantalla(1)
        except (OSError, ValueError):
            pass
        await asyncio.sleep(2)

async def vigilar(pin, numero, panel):
    # Entradas con resistencia interna. Se dispara una vez por pulsación estable.
    while True:
        while pin.value():
            await asyncio.sleep_ms(20)
        await asyncio.sleep_ms(45)
        if not pin.value():
            try:
                panel.pulsacion(numero)
            except OSError:
                global oled
                oled=None
                rojo.on()
            while not pin.value():
                await asyncio.sleep_ms(20)
            await asyncio.sleep_ms(55)

async def main():
    network.WLAN(network.STA_IF).active(False)
    ap = network.WLAN(network.AP_IF)
    ap.active(False)
    for origen in ('app','web'):
        viejo = origen+'-zunpi.json'
        nuevo = origen+'-dino.json'
        if viejo in os.listdir() and nuevo not in os.listdir():
            os.rename(viejo,nuevo)
    panel=Panel()
    asyncio.create_task(recuperar_oled(panel))
    for n,pin in enumerate((encender,cambio,descarga)):
        asyncio.create_task(vigilar(pin,n+1,panel))
    # Wi-Fi independiente de la OLED, incluso si falla el bus I2C.
    conectar_oled()
    if oled is not None:
        try:
            oled.poweroff()
        except OSError:
            rojo.on()
    ap.active(True)
    ap.config(essid='Kinex32',password='jugar321',authmode=network.AUTH_WPA2_PSK,channel=6,hidden=False)
    try:
        ap.config(max_clients=8)
    except (ValueError,OSError):
        pass
    ap.ifconfig(('192.168.4.1','255.255.255.0','192.168.4.1','192.168.4.1'))
    asyncio.create_task(actualizar_qr(panel, ap))
    servidor = await asyncio.start_server(atender,'0.0.0.0',80,backlog=6)
    amarillo.off()
    verde.on()
    while servidor:
        await asyncio.sleep(5)
        if not ap.active():
            reset()

async def arrancar():
    try:
        await main()
    except Exception as error:
        print('Kinex32',error)
        rojo.on()
        while True:
            await asyncio.sleep(1)

asyncio.run(arrancar())
