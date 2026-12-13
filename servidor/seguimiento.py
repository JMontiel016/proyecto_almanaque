"""Seguimiento corporal y reconocimiento de saltos, únicamente en Python."""
import threading  # Protege el único modelo compartido y su inicialización.
import time  # Intervalo entre saltos.
from pathlib import Path  # Modelo junto al servidor.
import cv2
import numpy as np  # Convierte JPEG a matriz.
import mediapipe as mp  # Modelo de pose ejecutado en Python.

from detector_salto import DetectorSalto  # Regla corporal separada de la inferencia.

HOMBROS = (11, 12)
CODOS = (13, 14)
CADERAS = (23, 24)
RODILLAS = (25, 26)
TOBILLOS = (27, 28)


def visible(punto, confianza=.35):
    return (punto.visibility or 0) > confianza and .005 < punto.x < .995 and .005 < punto.y < .995

_modelo_compartido = None  # Una carga por proceso, no una por jugador.
_cerrojo = threading.RLock()  # Inferencias serializadas; cada jugador conserva su calibración.

class Seguimiento:
    def __init__(self):
        modelo = Path(__file__).parent / 'modelos' / 'pose_landmarker_lite.task'  # Ruta portable.
        if not modelo.exists():
            raise RuntimeError('Falta modelo: ejecuta python descargar_modelo.py')  # Error accionable.
        opciones = mp.tasks.vision.PoseLandmarkerOptions(
            base_options=mp.tasks.BaseOptions(model_asset_path=str(modelo), delegate=mp.tasks.BaseOptions.Delegate.CPU),
            running_mode=mp.tasks.vision.RunningMode.IMAGE, num_poses=1,
            min_pose_detection_confidence=.5, min_pose_presence_confidence=.5)  # Una persona/celular.
        global _modelo_compartido
        with _cerrojo:
            if _modelo_compartido is None:
                _modelo_compartido = mp.tasks.vision.PoseLandmarker.create_from_options(opciones)
            self.modelo = _modelo_compartido  # Instancia por jugador.
        self.salto = DetectorSalto()  # Estado independiente entre personas.

    def cerrar(self):
        pass  # Modelo compartido vive hasta terminar el proceso; no cerrarlo al salir un jugador.

    def procesar(self, datos):
        imagen = cv2.imdecode(np.frombuffer(datos, dtype=np.uint8), cv2.IMREAD_COLOR)  # Respeta EXIF.
        if imagen is None:
            raise ValueError('Imagen JPEG inválida.')  # No procesa basura.
        alto, ancho = imagen.shape[:2]  # Resolución real recibida.
        lado = max(alto, ancho)
        if lado > 480:
            imagen = cv2.resize(imagen, (max(1, ancho * 480 // lado), max(1, alto * 480 // lado)),
                                interpolation=cv2.INTER_AREA)
        rgb = cv2.cvtColor(imagen, cv2.COLOR_BGR2RGB)
        with _cerrojo:
            resultado = self.modelo.detect(mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb))  # Python.
        salto = False
        direccion = 0.0
        estado = 'fuera'
        cuerpo = {}
        if resultado.pose_landmarks:
            puntos = resultado.pose_landmarks[0]
            regiones = {'hombros': HOMBROS, 'codos': CODOS, 'caderas': CADERAS,
                        'rodillas': RODILLAS, 'tobillos': TOBILLOS}
            cuerpo = {nombre: [[round(puntos[i].x, 3), round(puntos[i].y, 3)]
                               if visible(puntos[i], .25) else None for i in indices]
                      for nombre, indices in regiones.items()}
            hombros = [puntos[i].y for i in HOMBROS if visible(puntos[i])]
            caderas = [puntos[i].y for i in CADERAS if visible(puntos[i])]
            if hombros and caderas:
                ahora = time.monotonic()
                centro = next(((puntos[a].x + puntos[b].x) / 2 for a, b in (CADERAS, HOMBROS)
                               if visible(puntos[a]) and visible(puntos[b])), None)
                confianza = .25 if self.salto.base is not None else .35
                if all(visible(puntos[i], confianza) for i in TOBILLOS):
                    izq, der = (puntos[i].y for i in TOBILLOS)
                    hombro_y = sum(hombros) / len(hombros)
                    salto, estado = self.salto.evaluar(
                        sum(caderas) / len(caderas), izq, der,
                        max(izq, der) - hombro_y, ahora, centro, hombro_y)
                else:
                    estado = self.salto.conservar_postura(ahora)
                    self.salto.actualizar_centro(centro, ahora)
                if estado != 'fuera':
                    direccion = self.salto.direccion(centro, ahora)
        mensaje = {'aire': 'Salto', 'agachado': 'Agachado', 'piso': 'De pie',
                   'calibrando': 'Quedate de pie', 'fuera': 'Mostrá el torso y las piernas'}[estado]
        return {'tipo': 'vision', 'cuerpo': bool(cuerpo), 'listo': estado in ('piso', 'aire', 'agachado'),
                'salto': salto, 'estado_corporal': estado, 'mensaje': mensaje,
                'silueta': cuerpo, 'direccion': direccion}
