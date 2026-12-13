#!/usr/bin/env python3
"""Instalador conservador de la red autónoma Zunpi 0.4 / ESP32 MicroPython.

Uso:
  python3 instalar_zunpi_wifi.py ~/Descargas/proyecto_almanaque-main
  python3 instalar_zunpi_wifi.py ~/Descargas/proyecto_almanaque-main --configurar

No modifica Flutter ni los pines. No flashea automáticamente la placa. Crea
respaldos locales, conserva credenciales privadas y valida los marcadores
antes de modificar el servidor.
"""
import argparse
import ast
import getpass
import os
import shutil
import sys
import tempfile
from datetime import datetime
from pathlib import Path


PRIMER_MARCADOR = '    calentamiento = asyncio.create_task(precargar())  # HTTP responde sin esperar a MediaPipe.\n'
SEGUNDO_MARCADOR = '    yield  # Sirve solicitudes.\n'
IMPORTACION = 'from descubrimiento_esp32 import iniciar_descubrimiento_esp32\n'
INICIO_UDP = '    transporte_esp32_udp = await iniciar_descubrimiento_esp32()\n'
FIN_UDP = '    if transporte_esp32_udp is not None:\n        transporte_esp32_udp.close()\n'


def recoger_config(ruta):
    if not ruta.is_file():
        return None
    try:
        arbol = ast.parse(ruta.read_text(encoding='utf-8'))
        valores = {}
        for nodo in arbol.body:
            if isinstance(nodo, (ast.Assign, ast.AnnAssign)):
                targets = nodo.targets if isinstance(nodo, ast.Assign) else [nodo.target]
                for destino in targets:
                    if isinstance(destino, ast.Name) and destino.id in ('RED', 'CLAVE', 'SERVIDOR'):
                        valor = ast.literal_eval(nodo.value)
                        if isinstance(valor, str):
                            valores[destino.id] = valor
        if valores.get('RED') and 'CLAVE' in valores:
            return {k: valores.get(k, '') for k in ('RED', 'CLAVE', 'SERVIDOR')}
    except (OSError, SyntaxError, ValueError, TypeError, UnicodeDecodeError):
        pass
    return None


def pedir_config(actual):
    if not sys.stdin.isatty():
        raise SystemExit('ERROR: configurar Wi-Fi requiere una terminal interactiva.')
    print('\nConfiguración privada en tu Ubuntu. No envíes la clave por el chat.')
    print('El ESP32 necesita Wi-Fi de 2,4 GHz; el SSID debe coincidir exactamente.')
    predeterminado = actual.get('RED', '') if actual else ''
    red = input('Nombre Wi-Fi / SSID{}: '.format(' [Enter conserva el anterior]' if predeterminado else '')).strip() or predeterminado
    if not red:
        raise SystemExit('ERROR: falta el nombre de Wi-Fi. Sin cambios.')
    clave = getpass.getpass('Contraseña Wi-Fi (Enter conserva la anterior, si hay): ')
    if not clave and actual is not None:
        clave = actual.get('CLAVE', '')
    respaldo = actual.get('SERVIDOR', '') if actual else ''
    print('El servidor se descubre automáticamente por la red (UDP 8002).')
    print('Podés conservar una URL de respaldo, como http://192.168.1.10:8001.')
    entrada = input('URL de respaldo [Enter conserva la anterior, o - para vaciar]: ').strip()
    servidor = '' if entrada == '-' else (entrada or respaldo)
    if servidor and (not servidor.startswith('http://') or not servidor.endswith(':8001')):
        raise SystemExit('ERROR: la URL de respaldo debe ser http://IP_LAN:8001. Sin cambios.')
    return {'RED': red, 'CLAVE': clave, 'SERVIDOR': servidor}


def escribir_seguro(ruta, contenido):
    fd, nombre = tempfile.mkstemp(prefix='.zunpi_cfg_', dir=str(ruta.parent), text=True)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as archivo:
            archivo.write(contenido)
        os.chmod(nombre, 0o600)
        os.replace(nombre, ruta)
    finally:
        if os.path.exists(nombre):
            os.unlink(nombre)


def preparar_servicio(texto):
    if '/esp32/sala-automatica' not in texto:
        raise SystemExit('ERROR: falta la ruta /esp32/sala-automatica. Primero aplicá el parche de sala automática existente.')
    if IMPORTACION in texto and INICIO_UDP in texto and FIN_UDP in texto:
        return texto
    if IMPORTACION in texto or INICIO_UDP in texto or FIN_UDP in texto:
        raise SystemExit('ERROR: se encontró una instalación UDP parcial; servidor sin cambios.')
    if texto.count(PRIMER_MARCADOR) != 1 or texto.count(SEGUNDO_MARCADOR) != 1:
        raise SystemExit('ERROR: la estructura del servidor no coincide con Zunpi 0.4. Se cancela sin tocar archivos.')
    # Inserción mínima sin alterar el ciclo del juego ni el WebSocket.
    texto = texto.replace("from buzon import Buzon", IMPORTACION + "from buzon import Buzon", 1)
    texto = texto.replace(PRIMER_MARCADOR, PRIMER_MARCADOR + INICIO_UDP, 1)
    texto = texto.replace(SEGUNDO_MARCADOR, SEGUNDO_MARCADOR + FIN_UDP, 1)
    return texto


def instalar():
    parser = argparse.ArgumentParser(description='Zunpi WiFi autónomo ESP32')
    parser.add_argument('proyecto', help='Ruta de proyecto_almanaque-main')
    parser.add_argument('--configurar', action='store_true', help='Actualizar credenciales Wi-Fi desde esta terminal')
    args = parser.parse_args()
    root = Path(args.proyecto).expanduser().resolve()
    paquete = Path(__file__).resolve().parent
    srv = root / 'servidor' / 'servidor.py'
    main = root / 'esp32' / 'main.py'
    config = root / 'esp32' / 'config.py'
    modulo = root / 'servidor' / 'descubrimiento_esp32.py'
    required = [srv, main, root / 'esp32' / 'ssd1306.py', root / 'esp32' / 'urequests.py', paquete / 'esp32' / 'main.py', paquete / 'servidor' / 'descubrimiento_esp32.py']
    if any(not x.is_file() for x in required):
        raise SystemExit('ERROR: faltan archivos en el proyecto o en el parche. No se ha modificado nada.')
    nuevo_srv = preparar_servicio(srv.read_text(encoding='utf-8'))
    nuevo_main = (paquete / 'esp32' / 'main.py').read_text(encoding='utf-8')
    nuevo_modulo = (paquete / 'servidor' / 'descubrimiento_esp32.py').read_text(encoding='utf-8')
    compile(nuevo_srv, str(srv), 'exec')
    compile(nuevo_main, str(main), 'exec')
    compile(nuevo_modulo, str(modulo), 'exec')

    valores = recoger_config(config)
    if valores is None:
        posibles = [main, root / 'esp32' / 'main.py.bak-sala-automatica']
        posibles += sorted((root / 'esp32').glob('main.py.bak-*'), reverse=True)
        for anterior in posibles:
            valores = recoger_config(anterior)
            if valores:
                break
    if args.configurar or valores is None:
        valores = pedir_config(valores)
    if not valores.get('RED'):
        raise SystemExit('ERROR: Wi-Fi vacío. Sin cambios.')

    pendientes = [(srv, nuevo_srv), (main, nuevo_main), (modulo, nuevo_modulo)]
    es_igual = all(ruta.is_file() and ruta.read_text(encoding='utf-8') == contenido for ruta, contenido in pendientes)
    actualizar_config = args.configurar or not config.exists()
    if es_igual and not actualizar_config:
        print('Ya está instalado. Si el Wi-Fi no funciona, ejecutá otra vez con --configurar.')
        return

    # Los respaldos se excluyen del repositorio y conservan las credenciales originales localmente.
    destino = root / 'respaldos' / ('zunpi_esp32_wifi_' + datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    destino.mkdir(parents=True, exist_ok=False)
    os.chmod(destino, 0o700)
    for archivo in (srv, main, modulo, config):
        if archivo.exists():
            copia = destino / (archivo.parent.name + '_' + archivo.name)
            shutil.copy2(archivo, copia)
            os.chmod(copia, 0o600)

    ignore = root / '.gitignore'
    contenido_ignore = ignore.read_text(encoding='utf-8') if ignore.exists() else ''
    anadir = [x for x in ('esp32/config.py', 'esp32/*.bak-*', 'respaldos/') if x not in contenido_ignore.splitlines()]
    if anadir:
        with ignore.open('a', encoding='utf-8') as archivo:
            archivo.write(('\n' if contenido_ignore and not contenido_ignore.endswith('\n') else '') + '\n'.join(anadir) + '\n')

    for ruta, contenido in pendientes:
        if not ruta.is_file() or ruta.read_text(encoding='utf-8') != contenido:
            ruta.write_text(contenido, encoding='utf-8')
            print('Actualizado:', ruta.relative_to(root))
    if actualizar_config:
        contenido = '# Configuracion privada. NO subir a GitHub.\n'
        for clave in ('RED', 'CLAVE', 'SERVIDOR'):
            contenido += '{} = {!r}\n'.format(clave, valores.get(clave, ''))
        escribir_seguro(config, contenido)
        print('Credenciales almacenadas en esp32/config.py (sin mostrarlas).')
    print('Respaldo local:', destino)
    print('OK: firmware ESP32 y servicio Python preparados.')
    print('Reiniciá Python y luego cargá el firmware con subir_esp32.sh.')


if __name__ == '__main__':
    instalar()
