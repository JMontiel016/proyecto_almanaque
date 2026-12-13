"""Física autoritativa y recorrido compartido con posiciones independientes."""
from dataclasses import dataclass, field
import random
import time

SALIDA = 140.0
ORIGEN_OBSTACULOS = 780
SECCION = 515


@dataclass
class Jugador:
    identificador: str
    nombre: str
    altura: float = 0.0
    impulso: float = 0.0
    puntos: int = 0
    tiempo_intento: float = 0.0
    marca: int = 0
    proteccion: float = 0.0
    agachado: bool = False
    vivo: bool = True
    listo: bool = False
    rastreado: bool = False
    ultima_camara: float = 0.0
    conectado: bool = True
    guardado: bool = False
    distancia: float = SALIDA
    velocidad_x: float = 0.0
    direccion: float = 0.0
    hacia_derecha: bool = True
    en_pausa: bool = False

    def seguimiento_vigente(self, ahora):
        return self.rastreado and ahora - self.ultima_camara <= 1.5


@dataclass
class Sala:
    codigo: str
    administrador: str
    jugadores: dict = field(default_factory=dict)
    estado: str = 'espera'
    tiempo: float = 0.0
    cuenta: float = 3.0
    pausada: bool = False
    pausa_manual: bool = False
    semilla: int = field(default_factory=lambda: random.getrandbits(32))

    def comenzar(self, solicitante):
        if solicitante != self.administrador:
            raise ValueError('Solo el administrador puede iniciar.')
        if self.estado not in ('espera', 'terminada'):
            raise ValueError('Ya hay una ronda en curso.')
        if not self.jugadores or not all(j.listo and j.rastreado for j in self.jugadores.values()):
            raise ValueError('Todos deben estar listos y con el cuerpo visible.')
        self.estado, self.tiempo, self.cuenta = 'cuenta', 0.0, 3.0
        self.semilla = random.getrandbits(32)
        self.pausa_manual = False
        for jugador in self.jugadores.values():
            self.nuevo_intento(jugador)

    def nuevo_intento(self, jugador, proteccion=0.0, distancia=SALIDA):
        jugador.altura = jugador.impulso = jugador.tiempo_intento = 0.0
        jugador.distancia = distancia
        jugador.velocidad_x = 0.0
        jugador.hacia_derecha = True
        jugador.en_pausa = False
        jugador.puntos = 0
        jugador.vivo, jugador.guardado, jugador.agachado = True, False, False
        jugador.proteccion = proteccion

    def reintentar(self, identificador):
        jugador = self.jugadores[identificador]
        if jugador.vivo or not jugador.rastreado or self.estado not in ('jugando', 'terminada'):
            return
        if self.estado == 'terminada':
            self.estado = 'jugando'
            self.tiempo = 0.0
            self.semilla = random.getrandbits(32)
            self.pausada = self.pausa_manual = False
            for participante in self.jugadores.values():
                participante.distancia = SALIDA
        self.nuevo_intento(jugador, proteccion=.9, distancia=jugador.distancia)

    def pausar_manual(self):
        if self.estado not in ('cuenta', 'jugando'):
            raise ValueError('No hay ronda activa para pausar.')
        self.pausa_manual = not self.pausa_manual

    def resetear(self):
        self.estado, self.tiempo, self.cuenta = 'espera', 0.0, 3.0
        self.pausa_manual = self.pausada = False
        for jugador in self.jugadores.values():
            self.nuevo_intento(jugador)
            jugador.listo = False

    def reiniciar_ronda(self, ahora=None):
        ahora = time.monotonic() if ahora is None else ahora
        self.resetear()
        if self.jugadores and all(j.seguimiento_vigente(ahora) for j in self.jugadores.values()):
            for jugador in self.jugadores.values():
                jugador.listo = True
            self.comenzar(self.administrador)

    def saltar(self, identificador, ahora=None):
        ahora = time.monotonic() if ahora is None else ahora
        jugador = self.jugadores.get(identificador)
        if jugador and self.estado == 'jugando' and not self.pausa_manual and jugador.vivo and jugador.seguimiento_vigente(ahora) and jugador.altura <= 0 and jugador.impulso <= 0:
            jugador.impulso = 540.0
            return True
        return False

    def obstaculos_cerca(self, minimo, maximo):
        """Cada sección tiene un obstáculo fijo, aunque un jugador retroceda."""
        primero = max(0, int((minimo - ORIGEN_OBSTACULOS) // SECCION))
        ultimo = int((maximo - ORIGEN_OBSTACULOS) // SECCION)
        for indice in range(primero, ultimo + 1):
            mezcla = ((self.semilla ^ ((indice + 1) * 0x9E3779B1)) * 0x85EBCA77) & 0xFFFFFFFF
            mezcla ^= mezcla >> 16
            x = ORIGEN_OBSTACULOS + indice * SECCION + mezcla % 173
            if x + 28 >= minimo and x <= maximo:
                yield {'mundo': x, 'alto': (42, 52, 62)[(mezcla >> 9) % 3], 'ancho': 28}

    def avanzar(self, segundos, ahora=None):
        ahora = time.monotonic() if ahora is None else ahora
        dt = min(max(segundos, 0.0), .05)
        vivos = [j for j in self.jugadores.values() if j.vivo and j.conectado]
        activos = [j for j in vivos if j.seguimiento_vigente(ahora)]
        self.pausada = bool(vivos) and not activos
        for jugador in vivos:
            jugador.en_pausa = not jugador.seguimiento_vigente(ahora) or self.pausa_manual
            if jugador.en_pausa:
                jugador.velocidad_x = 0.0
        if self.estado not in ('cuenta', 'jugando') or self.pausada or self.pausa_manual:
            return []
        if self.estado == 'cuenta':
            self.cuenta -= dt
            if self.cuenta <= 0:
                self.estado = 'jugando'
            return []

        self.tiempo += dt
        terminados = []
        for jugador in activos:
            jugador.tiempo_intento += dt
            jugador.puntos = int(jugador.tiempo_intento * 25)
            jugador.marca = max(jugador.marca, jugador.puntos)
            jugador.proteccion = max(0.0, jugador.proteccion - dt)
            direccion = min(1.0, max(-1.0, jugador.direccion))
            objetivo = 220 + (370 if direccion < 0 else 215) * direccion
            jugador.velocidad_x += (objetivo - jugador.velocidad_x) * min(1.0, dt * 14)
            anterior = jugador.distancia
            jugador.distancia = max(0.0, anterior + jugador.velocidad_x * dt)
            if jugador.distancia == 0:
                jugador.velocidad_x = max(0.0, jugador.velocidad_x)
            if abs(jugador.velocidad_x) > 14:
                jugador.hacia_derecha = jugador.velocidad_x > 0
            jugador.impulso -= 1500 * dt
            jugador.altura = max(0.0, jugador.altura + jugador.impulso * dt)
            if jugador.altura == 0:
                jugador.impulso = 0.0
            izquierda = min(anterior, jugador.distancia) - 14
            derecha = max(anterior, jugador.distancia) + 18
            if not jugador.proteccion and any(
                jugador.altura < o['alto'] - 5 for o in self.obstaculos_cerca(izquierda, derecha)
            ):
                jugador.vivo = False
                jugador.impulso = jugador.velocidad_x = 0.0
                terminados.append(jugador)
        if not any(j.vivo and j.conectado for j in self.jugadores.values()):
            self.estado = 'terminada'
            for jugador in self.jugadores.values():
                jugador.listo = False
        return terminados

    def publico(self):
        origen = max(0.0, max((j.distancia for j in self.jugadores.values()), default=SALIDA) - SALIDA)
        por_posicion = {
            o['mundo']: o
            for jugador in self.jugadores.values()
            for o in self.obstaculos_cerca(jugador.distancia - 1050, jugador.distancia + 1250)
        }
        return {'tipo': 'estado', 'sala': self.codigo, 'administrador': self.administrador,
                'estado': self.estado, 'cuenta': max(0, self.cuenta),
                'pausada': self.pausada or self.pausa_manual,
                'recorrido': origen, 'velocidad': 1, 'tiempo_carrera': self.tiempo,
                'obstaculos': [{**o, 'x': o['mundo'] - origen} for o in por_posicion.values()],
                'jugadores': [{k:v for k,v in vars(j).items() if k not in ('identificador_privado','ultima_camara')} for j in self.jugadores.values()]}
