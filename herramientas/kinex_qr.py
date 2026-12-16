import qrcode
import json,re
from pathlib import Path
matrices = []
for texto in ['WIFI:T:WPA;S:Kinex32;P:jugar321;;','http://192.168.4.1/apk','http://192.168.4.1/']:
    qr=qrcode.QRCode(border=0,error_correction=qrcode.constants.ERROR_CORRECT_L)
    qr.add_data(texto)
    matriz=qr.get_matrix()
    assert len(matriz)<=29
    matrices.append(tuple(sum(1<<x for x,v in enumerate(fila) if v) for fila in matriz))
Path('esp32/kinex/codigos.py').write_text('QR = '+repr(tuple(matrices))+'\n')

web=Path('esp32/kinex/index.html')
texto=web.read_text()
texto,n=re.subn(r',matrices=\[.*?\];',',matrices='+json.dumps(matrices)+';',texto)
assert n==1
web.write_text(texto)
