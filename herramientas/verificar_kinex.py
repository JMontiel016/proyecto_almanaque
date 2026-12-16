from pathlib import Path
import hashlib
import sys
from mpremote.transport_serial import SerialTransport

placa=SerialTransport(sys.argv[1] if len(sys.argv)>1 else '/dev/ttyUSB0')
try:
    placa.enter_raw_repl()
    for f in [Path('esp32/ssd1306.py'), *Path('esp32/kinex').iterdir()]:
        if f.is_file():
            assert placa.fs_hashfile(f.name,'sha256')==hashlib.sha256(f.read_bytes()).digest(),f
            print(f.name,'OK')
finally:
    placa.close()
