"""Kinex32. Cada plano bloquea la recta inicial y conserva dos salidas."""
from collections import deque
from pathlib import Path
from random import Random

ROOT = Path(__file__).resolve().parents[1]
W,H=20,13

def vecinos(n):
    y,x=divmod(n,W)
    return (y*W+(x+1)%W,y*W+(x-1)%W,(n+W)%(W*H),(n-W)%(W*H))

def abierto(pared):
    # Evita islas y callejones sin salida.
    vistos={125}
    pila=[125]
    while pila:
        libres=[i for i in vecinos(pila.pop()) if i not in pared]
        if len(libres)<2:
            return False
        for i in libres:
            if i not in vistos:
                pila.append(i)
                vistos.add(i)
    return len(vistos)+len(pared)==W*H

def jugable(muros, ruta, laterales=False):
    # Busca una ruta aun sin usar los atajos de los bordes.
    cola=(125,124,123)
    for meta in ruta:
        pendientes=deque([cola])
        vistos={cola}
        while pendientes:
            actual=pendientes.popleft()
            if actual[0]==meta:
                cola=actual
                break
            for siguiente in vecinos(actual[0]):
                if abs(siguiente-actual[0]) not in ((1,19,20) if laterales else (1,20)):
                    continue
                if siguiente in muros or siguiente in actual[:-1]:
                    continue
                nueva=(siguiente,)+(actual if siguiente==meta else actual[:-1])
                if nueva not in vistos:
                    vistos.add(nueva)
                    pendientes.append(nueva)
        else:
            return False
    return True

def plano(n,intento):
    rng=Random(n*241+intento)
    etapa=(n-1)//10
    eje=9+(n%3)
    tramo=1+min(2,(n+2)//6)
    muros={y*W+eje for y in range(6-tramo,7+tramo)}
    # La fruta se ve desde la salida, detrás de una barrera.
    fruta=120+eje+3
    fila=3 if n%2 else 9
    ruta=[fruta,fila*W+rng.randint(3,6),(12-fila)*W+rng.randint(12,16)]
    fijos=set(ruta)|set(range(122,129))|{105,145,106,146}
    if n<=5:
        fijos.update(y*W+x for x in range(6,eje+4) for y in (5-tramo,7+tramo))
    def agregar(x,y,dx,dy,l):
        tramo={(y+k*dy)*W+x+k*dx for k in range(l)}
        if tramo&fijos or len(tramo-muros)<2:
            return
        if abierto(muros|tramo):
            muros.update(tramo)

    # Alterna compuertas verticales, terrazas y esquinas en ambos lados.
    for y in (3,9):
        agregar(2,y+(-1 if y==3 else 1),1,0,5)
        agregar(16,y-1,0,1,3)
    if n>2:
        agregar(2,4,0,1,5)
    meta=19+min(52,3*(n//3)+etapa)
    for _ in range(250):
        if len(muros)>=meta:
            break
        largo=rng.randint(3,6)
        dx=int(rng.random() < (.7,.3,.5)[n%3])
        dy=1-dx
        agregar(rng.randint(1,18-dx*(largo-1)),rng.randint(1,11-dy*(largo-1)),dx,dy,largo)
    return sorted(muros),ruta

if __name__=='__main__':
    mapas=[]
    rutas=[]
    for n in range(1,101):
        for intento in range(100):
            m,r=plano(n,intento)
            if m not in mapas and abierto(set(m)) and not set(r)&set(m) and jugable(set(m),r) and jugable(set(m),r,True):
                break
        else:
            raise ValueError(n)
        mapas.append(m)
        rutas.append(r)
    with (ROOT/'aplicacion/lib/juego/laberintos.dart').open('w') as f:
        f.write('// Kinex32 · Generado por herramientas/laberintos.py\n')
        for nombre,datos in [('laberintos',mapas),('rutasNivel',rutas)]:
            f.write('const '+nombre+'=<List<int>>[\n'+''.join('  '+str(m)+',\n' for m in datos)+'];\n')
