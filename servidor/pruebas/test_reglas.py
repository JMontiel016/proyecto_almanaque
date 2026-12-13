"""Pruebas reales de reglas, detección geométrica y persistencia, sin cámara ni SDK."""
import os  # Directorio temporal de base.
import sys  # Importa servidor desde carpeta de pruebas.
from pathlib import Path  # Rutas portables.
import tempfile  # Aísla ranking de datos reales.
import unittest  # Biblioteca estándar; no requiere pip.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))  # Módulos del proyecto.
from motor import Sala, Jugador  # Física autoritativa.
from detector_salto import DetectorSalto  # Geometría corporal.

class PruebasMotor(unittest.TestCase):
    def setUp(self):
        self.sala = Sala('ABC123','a')  # Sala de prueba.
        self.jugador = Jugador('a','Jaime',listo=True,rastreado=True,ultima_camara=100)  # Pose vigente.
        self.jugador.identificador_privado = 'secreto-del-dispositivo'  # No debe salir por red.
        self.sala.jugadores['a'] = self.jugador
    def test_reiniciar_panel_cuenta_desde_cero_si_hay_cuerpo(self):
        self.sala.estado = 'jugando'
        self.jugador.puntos = self.jugador.marca = 144
        self.sala.reiniciar_ronda(100)
        self.assertEqual(self.sala.estado, 'cuenta')
        self.assertEqual(self.sala.cuenta, 3)
        self.assertEqual(self.jugador.puntos, 0)
        self.assertEqual(self.jugador.marca, 144)
        self.sala.reiniciar_ronda(103)
        self.assertEqual(self.sala.estado, 'espera')
        self.assertFalse(self.jugador.listo)

    def test_solo_administrador(self):
        with self.assertRaises(ValueError): self.sala.comenzar('otro')  # Control de rol.
    def test_requiere_cuerpo_y_listo(self):
        self.jugador.rastreado = False  # Cámara perdida.
        with self.assertRaises(ValueError): self.sala.comenzar('a')
    def test_un_choque_termina_vida(self):
        self.sala.estado = 'jugando'  # Física activa.
        self.jugador.distancia = next(self.sala.obstaculos_cerca(0, 1100))['mundo'] - 5
        terminados = self.sala.avanzar(.02,100)  # Choque real.
        self.assertEqual(terminados,[self.jugador])
        self.assertFalse(self.jugador.vivo)
        self.assertEqual(self.sala.estado,'terminada')
    def test_salto_supera_cactus(self):
        self.sala.estado = 'jugando'
        self.jugador.altura = 90  # Por encima de obstáculo.
        self.jugador.distancia = next(self.sala.obstaculos_cerca(0, 1100))['mundo'] - 5
        self.assertEqual(self.sala.avanzar(.02,100),[])
        self.assertTrue(self.jugador.vivo)
    def test_no_doble_salto(self):
        self.sala.estado = 'jugando'
        self.sala.saltar('a', 100)
        self.sala.avanzar(.02,100)
        previo = self.jugador.impulso
        self.sala.saltar('a', 100)  # Segundo evento no reinicia impulso.
        self.assertEqual(self.jugador.impulso,previo)
    def test_pausa_no_suma_puntos(self):
        self.sala.estado = 'jugando'
        self.sala.avanzar(.05,103)  # Cámara caducada.
        self.assertTrue(self.sala.pausada)
        self.assertEqual(self.jugador.puntos,0)
        self.assertEqual(self.sala.tiempo,0)
    def test_direccion_independiente_y_adelantamiento(self):
        amigo = self.sala.jugadores['b'] = Jugador('b', 'Ana', rastreado=True, ultima_camara=100)
        self.sala.estado = 'jugando'
        amigo.distancia = 195
        self.jugador.direccion = 1
        amigo.direccion = -1
        for _ in range(12):
            self.sala.avanzar(.033, 100)
        self.assertGreater(self.jugador.distancia, amigo.distancia)
        self.assertLess(amigo.distancia, 195)
        self.assertFalse(amigo.hacia_derecha)
        self.assertTrue(self.jugador.hacia_derecha)

    def test_perder_seguimiento_no_frena_a_los_demas(self):
        amigo = self.sala.jugadores['b'] = Jugador('b', 'Ana', rastreado=True, ultima_camara=103)
        self.sala.estado = 'jugando'
        distancia_quieto = self.jugador.distancia
        self.sala.avanzar(.05, 103)
        self.assertFalse(self.sala.pausada)
        self.assertEqual(self.jugador.distancia, distancia_quieto)
        self.assertGreater(amigo.distancia, distancia_quieto)

    def test_identidad_privada_no_se_publica(self):
        self.assertNotIn('identificador_privado',self.sala.publico()['jugadores'][0])
    def test_todos_ven_mismo_obstaculo(self):
        self.sala.jugadores['b'] = Jugador('b','Ana',rastreado=True,ultima_camara=100)
        self.sala.estado = 'jugando'
        self.sala.avanzar(.02,100)
        vista = self.sala.publico()['obstaculos']
        self.assertTrue(vista)
        self.assertEqual(len(vista), len({o['mundo'] for o in vista}))
        self.assertEqual(vista, self.sala.publico()['obstaculos'])
        self.assertEqual(self.jugador.puntos,self.sala.jugadores['b'].puntos)

    def test_reintento_individual_no_reinicia_al_amigo(self):
        amigo = self.sala.jugadores['b'] = Jugador('b', 'Ana', rastreado=True, ultima_camara=100)
        amigo.altura = 90
        self.jugador.tiempo_intento = amigo.tiempo_intento = 4
        self.sala.estado = 'jugando'
        self.jugador.distancia = amigo.distancia = next(self.sala.obstaculos_cerca(0, 1100))['mundo'] - 5
        self.assertEqual(self.sala.avanzar(.04, 100), [self.jugador])
        self.assertEqual(self.sala.estado, 'jugando')
        self.assertFalse(self.jugador.vivo)
        recorrido = amigo.distancia
        puntos_amigo = amigo.puntos
        marca = self.jugador.marca
        self.sala.reintentar('a')
        self.assertEqual(amigo.distancia, recorrido)
        self.assertEqual(self.jugador.puntos, 0)
        self.assertEqual(self.jugador.marca, marca)
        self.sala.avanzar(.05, 100)
        self.assertTrue(self.jugador.vivo)
        self.assertGreater(amigo.puntos, puntos_amigo)

    def test_cualquiera_puede_reintentar_cuando_todos_cayeron(self):
        amigo = self.sala.jugadores['b'] = Jugador('b', 'Ana', vivo=False, rastreado=True)
        self.jugador.vivo = False
        self.sala.estado = 'terminada'
        self.sala.reintentar('b')
        self.assertEqual(self.sala.estado, 'jugando')
        self.assertTrue(amigo.vivo)
        self.assertFalse(self.jugador.vivo)

class PruebasSalto(unittest.TestCase):
    def setUp(self):
        self.detector = DetectorSalto()
        for i in range(12): self.detector.evaluar(.5,.9,.9,.8,10+i*.15)  # De pie, quieto.
    def test_calibra(self):
        self.assertIsNotNone(self.detector.base)
    def test_calibracion_con_tres_cuadros_estables(self):
        detector = DetectorSalto()
        estados = [detector.evaluar(.5, .9, .9, .8, i * .055)[1] for i in range(3)]
        self.assertEqual(estados, ['calibrando', 'calibrando', 'piso'])
    def test_direccion_desde_el_centro_calibrado(self):
        detector = DetectorSalto()
        for i, x in enumerate([.49, .50, .51]):
            detector.evaluar(.5, .9, .9, .8, i * .06, x)
        self.assertEqual(detector.direccion(.52), 0)
        self.assertEqual(detector.direccion(.32), -1)
        self.assertEqual(detector.direccion(.68), 1)
        detector.reiniciar()
        self.assertEqual(detector.direccion(.32), 0)

    def test_salto_completo_un_evento(self):
        salto,_ = self.detector.evaluar(.42,.83,.83,.8,12)
        self.assertTrue(salto)
        self.assertFalse(self.detector.evaluar(.41,.82,.82,.8,12.1)[0])
    def test_agacharse_no_es_salto(self):
        self.assertEqual(self.detector.evaluar(.6,.9,.9,.8,12), (False, 'agachado'))
        self.assertEqual(self.detector.evaluar(.55,.9,.9,.8,12.1), (False, 'agachado'))
        self.assertEqual(self.detector.evaluar(.52,.9,.9,.8,12.2), (False, 'piso'))
    def test_hombros_confirman_salto_con_desplazamiento_leve_de_cadera(self):
        detector = DetectorSalto()
        for i in range(3):
            detector.evaluar(.5, .9, .9, .8, 2 + i * .06, hombro_y=.2)
        self.assertEqual(detector.evaluar(.487, .875, .875, .8, 2.24, hombro_y=.16), (True, 'aire'))

    def test_agachado_leve_con_torso_y_pies_en_el_piso(self):
        detector = DetectorSalto()
        for i in range(3):
            detector.evaluar(.5, .9, .9, .8, 2 + i * .06, hombro_y=.2)
        self.assertEqual(detector.evaluar(.561, .9, .9, .8, 2.24, hombro_y=.245), (False, 'agachado'))

    def test_salto_corto_con_despegue_de_ambos_tobillos(self):
        self.assertEqual(self.detector.evaluar(.474,.875,.879,.8,12), (True, 'aire'))
        self.assertEqual(self.detector.evaluar(.5,.9,.9,.8,12.2), (False, 'piso'))
    def test_un_solo_pie_no_es_salto(self):
        self.assertFalse(self.detector.evaluar(.42,.82,.9,.8,12)[0])
    def test_aterrizaje_permite_otro_salto(self):
        self.detector.evaluar(.42,.83,.83,.8,12)
        self.detector.evaluar(.5,.9,.9,.8,12.3)
        self.assertTrue(self.detector.evaluar(.42,.83,.83,.8,12.7)[0])
    def test_perder_cuerpo_recalibra(self):
        self.assertFalse(self.detector.evaluar(.42,.83,.83,.8,20)[0])
        self.assertIsNone(self.detector.base)

class PruebasRanking(unittest.TestCase):
    def test_persistencia_y_mejor_marca(self):
        import almacenamiento  # Módulo sin dependencias de inferencia.
        with tempfile.TemporaryDirectory() as carpeta:
            anterior = almacenamiento.RUTA
            almacenamiento.RUTA = Path(carpeta)  # Base aislada.
            try:
                almacenamiento.registrar('a','Jaime Ñ',600)
                almacenamiento.registrar('a','Jaime Ñ',200)  # Récord no disminuye.
                almacenamiento.registrar('b','Ana',700)
                self.assertEqual(almacenamiento.ranking(),[{'nombre':'Ana','puntos':700},{'nombre':'Jaime Ñ','puntos':600}])
            finally:
                almacenamiento.RUTA = anterior

if __name__ == '__main__':
    unittest.main()  # Resultado explícito.
