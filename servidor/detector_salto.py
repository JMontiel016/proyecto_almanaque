"""Reconoce despegue, aterrizaje y agachado a partir del torso y las piernas."""
from collections import deque
from statistics import median


class DetectorSalto:
    def __init__(self):
        self.muestras = deque(maxlen=5)
        self.base = None
        self.centro_x = None
        self.hombro_base = None
        self.ultimo_centro = None
        self.centro_visto_en = None
        self.en_aire = False
        self.agachado = False
        self.ultimo_valido = None

    def reiniciar(self):
        self.muestras.clear()
        self.base = None
        self.centro_x = None
        self.hombro_base = None
        self.ultimo_centro = None
        self.centro_visto_en = None
        self.en_aire = self.agachado = False
        self.ultimo_valido = None

    def evaluar(self, cadera, tobillo_izquierdo, tobillo_derecho, altura, ahora, centro_x=None, hombro_y=None):
        if self.ultimo_valido is not None and ahora - self.ultimo_valido > 1.5:
            self.reiniciar()
        self.ultimo_valido = ahora
        self.actualizar_centro(centro_x, ahora)

        if self.base is None:
            if altura < .18:
                self.muestras.clear()
                return False, 'calibrando'
            self.muestras.append((cadera, tobillo_izquierdo, tobillo_derecho, altura, ahora, centro_x, hombro_y))
            if len(self.muestras) < 3 or ahora - self.muestras[0][4] < .10:
                return False, 'calibrando'
            if any(max(m[eje] for m in self.muestras) - min(m[eje] for m in self.muestras) > altura * .045
                   for eje in (0, 1, 2)):
                return False, 'calibrando'
            self.base = tuple(median(m[eje] for m in self.muestras) for eje in range(4))
            posiciones = [m[5] for m in self.muestras if m[5] is not None]
            if posiciones:
                self.centro_x = median(posiciones)
            hombros = [m[6] for m in self.muestras if m[6] is not None]
            if hombros:
                self.hombro_base = median(hombros)

        base_cadera, base_izq, base_der, escala = self.base
        ascenso_cadera = (base_cadera - cadera) / escala
        ascenso_hombro = ((self.hombro_base - hombro_y) / escala
                          if self.hombro_base is not None and hombro_y is not None else None)
        ascenso_izq = (base_izq - tobillo_izquierdo) / escala
        ascenso_der = (base_der - tobillo_derecho) / escala
        ambos_arriba = min(ascenso_izq, ascenso_der)

        if self.en_aire and ambos_arriba < .016 and ascenso_cadera < .035:
            self.en_aire = False
        torso_sube = ascenso_cadera > .024 or (
            ascenso_cadera > .010 and ascenso_hombro is not None and ascenso_hombro > .039)
        salto = not self.en_aire and torso_sube and ambos_arriba > .021
        if salto:
            self.en_aire = True
        if self.en_aire:
            self.agachado = False
            return salto, 'aire'

        umbral_agachado = .046 if self.agachado else .072
        baja_torso = ascenso_hombro is None or ascenso_hombro < -.035 or ascenso_cadera < -.10
        self.agachado = -ascenso_cadera > umbral_agachado and ambos_arriba < .025 and baja_torso
        return False, 'agachado' if self.agachado else 'piso'

    def conservar_postura(self, ahora):
        if self.base is None or self.ultimo_valido is None or ahora - self.ultimo_valido > .24:
            return 'fuera'
        if self.en_aire:
            return 'aire'
        return 'agachado' if self.agachado else 'piso'

    def actualizar_centro(self, centro_x, ahora):
        if centro_x is not None:
            self.ultimo_centro = centro_x
            self.centro_visto_en = ahora

    def direccion(self, centro_x, ahora=None):
        if centro_x is None and ahora is not None and self.centro_visto_en is not None:
            if ahora - self.centro_visto_en <= .18:
                centro_x = self.ultimo_centro
        if self.centro_x is None or centro_x is None:
            return 0.0
        desplazamiento = centro_x - self.centro_x
        fuerza = min(1.0, max(0.0, (abs(desplazamiento) - .025) / .105))
        return fuerza if desplazamiento >= 0 else -fuerza
