"""Contrato de los botones y LEDs con el código de la placa, sin GPIO real."""
import ast
from pathlib import Path
import unittest


class Pin:
    def __init__(self, nivel):
        self.nivel = nivel

    def value(self, nivel=None):
        if nivel is not None:
            self.nivel = nivel
        return self.nivel


class PruebaPanel(unittest.TestCase):
    def setUp(self):
        ruta = Path(__file__).resolve().parents[2] / 'esp32' / 'main.py'
        fuentes = ast.parse(ruta.read_text())
        funciones = {'botones', 'orden_panel', 'leds', 'lapso'}
        constantes = {'ANTIRREBOTE_MS', 'PULSACION_LARGA_MS'}
        programa = ast.Module(body=[
            nodo for nodo in fuentes.body
            if isinstance(nodo, ast.FunctionDef) and nodo.name in funciones
            or isinstance(nodo, ast.Assign) and isinstance(nodo.targets[0], ast.Name)
            and nodo.targets[0].id in constantes
        ], type_ignores=[])
        self.pines = [Pin(1) for _ in range(3)]
        self.leds = [Pin(0) for _ in range(3)]
        self.comandos = []
        self.aviso = []
        from types import SimpleNamespace
        self.panel = dict(
            time=SimpleNamespace(ticks_diff=lambda actual, anterior: actual - anterior),
            BTNS=self.pines, nivel_leido=[1]*3, ultimo_nivel=[1]*3,
            nivel_desde=[0]*3, inicio_b3=None, pagina=0,
            red_activa=lambda: True, servidor_ok=True, sala='ABC123',
            comando=self.comandos.append, aviso=self.aviso.append,
            LED_VERDE=self.leds[0], LED_AMARILLO=self.leds[1], LED_ROJO=self.leds[2],
            pausada=False, estados='espera',
        )
        exec(compile(programa, str(ruta), 'exec'), self.panel)

    def toque(self, indice, inicio, duracion=210):
        self.pines[indice].value(0)
        self.panel['botones'](inicio)
        self.panel['botones'](inicio + 60)
        self.pines[indice].value(1)
        self.panel['botones'](inicio + duracion)
        self.panel['botones'](inicio + duracion + 60)

    def test_tres_botones_y_pulsacion_larga(self):
        for i in range(3):
            self.toque(i, 500 * (i + 1))
        self.toque(2, 2000, 1000)
        self.assertEqual(self.comandos, [
            '/control/ABC123/alternar', '/control/ABC123/reiniciar', '/control/ABC123/reset',
        ])
        self.assertEqual(self.panel['pagina'], 1)

    def test_rebote_no_envia_orden_y_largo_sin_red_funciona(self):
        self.pines[2].value(0)
        self.panel['botones'](1)
        self.pines[2].value(1)
        self.panel['botones'](10)
        self.panel['botones'](90)
        self.panel['servidor_ok'] = False
        self.toque(2, 400, 901)
        self.assertEqual(self.comandos, [])
        self.assertEqual(self.panel['pagina'], 1)

    def test_leds_espera_carrera_pausa_y_fallo(self):
        for estado, pausa, red, esperado in (
            ('espera', False, True, [0, 1, 0]),
            ('jugando', False, True, [1, 0, 0]),
            ('jugando', True, True, [0, 1, 0]),
            ('terminada', False, True, [0, 0, 1]),
            ('jugando', False, False, [0, 0, 1]),
        ):
            self.panel.update(estados=estado, pausada=pausa, servidor_ok=red)
            self.panel['leds'](0)
            self.assertEqual([pin.value() for pin in self.leds], esperado)
