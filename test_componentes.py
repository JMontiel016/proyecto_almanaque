"""Pruebas locales: no conectan a hardware real ni tocan los archivos del usuario."""
import importlib.util
import os
import pathlib
import sys
import types

r = pathlib.Path(__file__).parent

spec = importlib.util.spec_from_file_location('descubrimiento_esp32_test', r/'servidor/descubrimiento_esp32.py')
serv = importlib.util.module_from_spec(spec)
spec.loader.exec_module(serv)

class TransporteFalso:
    def __init__(self):
        self.mensajes=[]
    def sendto(self, payload, addr):
        self.mensajes.append((payload, addr))

p = serv.DescubrimientoESP32()
p.connection_made(TransporteFalso())
p.datagram_received(b'OTRA_APP', ('192.0.2.55', 5454))
assert not p.transport.mensajes
# Elegimos la dirección de salida de la máquina local; no se envían paquetes reales.
p.datagram_received(serv.CONSULTA, ('192.0.2.55', 5454))
assert len(p.transport.mensajes)==1
mensaje, destino = p.transport.mensajes[0]
assert mensaje.startswith(b'ZUNPI_SERVER_V1|http://') and mensaje.endswith(b':8001')
assert destino == ('192.0.2.55', 5454)
print('OK: UDP distingue paquete válido e inválido.')

# Mocks mínimos para comprobar que el firmware responde a fallos de Wi-Fi.
reloj = types.ModuleType('time')
reloj.reloj = 0
reloj.ticks_ms = lambda: reloj.reloj
reloj.ticks_add = lambda x,y: x+y
reloj.ticks_diff = lambda x,y: x-y
reloj.sleep_ms = lambda ms: None
sys.modules['time'] = reloj
class Pin:
    IN=1; OUT=2; PULL_UP=3
    def __init__(self, *args): self.nivel=1
    def value(self): return self.nivel
    def off(self): pass
    def on(self): pass
class I2C:
    def __init__(self,*args,**kwargs): pass
machine=types.ModuleType('machine'); machine.Pin=Pin; machine.I2C=I2C; sys.modules['machine']=machine
class OLED:
    def __init__(self, *args, **kwargs): self.lineas=[]
    def fill(self, *args): pass
    def text(self, *args): self.lineas.append(args[0])
    def fill_rect(self,*args): pass
    def show(self): pass
ssd=types.ModuleType('ssd1306'); ssd.SSD1306_I2C=OLED; sys.modules['ssd1306']=ssd
class Wifi:
    estado = -2
    def active(self,*args): pass
    def isconnected(self): return False
    def disconnect(self): pass
    def connect(self,*args): self.estado=1
    def status(self): return self.estado
    def ifconfig(self): return ('192.0.2.1',)
network=types.ModuleType('network'); network.STA_IF=0; network.WLAN=lambda *a: Wifi(); network.STAT_NO_AP_FOUND=-2; network.STAT_WRONG_PASSWORD=-3; network.STAT_CONNECT_FAIL=-1; sys.modules['network']=network
requests=types.ModuleType('urequests'); sys.modules['urequests']=requests
config=types.ModuleType('config'); config.RED='TEST_NETWORK_24'; config.CLAVE='DUMMY_NOT_REAL'; config.SERVIDOR=''; sys.modules['config']=config
spec = importlib.util.spec_from_file_location('zunpi_esp32_firmware_test', r/'esp32/main.py')
firm = importlib.util.module_from_spec(spec); spec.loader.exec_module(firm)
assert firm.ERROR_CONFIG == ''
firm.mantener_wifi(0)
firm.wlan.estado=-2
firm.mantener_wifi(1000)
assert firm.estado_wifi_texto == 'Red no hallada'
firm.botones(1000)
firm.mostrar(1000)
assert any('Red no hallada' in text for text in firm.OLED.lineas)
print('OK: el firmware muestra red no encontrada y no bloquea OLED.')
