"""Prepara los dos detectores que MainActivity carga desde los recursos de Android."""
import hashlib
from pathlib import Path
from urllib.request import urlopen

destino = Path(__file__).resolve().parents[1] / 'aplicacion/android/app/src/main/assets'
destino.mkdir(parents=True, exist_ok=True)
for tipo, modelo, firma in [
    ('hand_landmarker', 'hand_landmarker', 'fbc2a30080c3c557093b5ddfc334698132eb341044ccee322ccf8bcf3607cde1'),
    ('pose_landmarker', 'pose_landmarker_lite', '59929e1d1ee95287735ddd833b19cf4ac46d29bc7afddbbf6753c459690d574a'),
]:
    archivo = destino / (modelo + '.task')
    if not archivo.exists() or hashlib.sha256(archivo.read_bytes()).hexdigest() != firma:
        url = f'https://storage.googleapis.com/mediapipe-models/{tipo}/{modelo}/float16/1/{archivo.name}'
        with urlopen(url, timeout=90) as respuesta:
            datos = respuesta.read()
        if hashlib.sha256(datos).hexdigest() != firma:
            raise RuntimeError(f'Integridad incorrecta para {modelo}')
        archivo.write_bytes(datos)
    print(modelo, 'OK')
