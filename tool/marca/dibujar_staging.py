#!/usr/bin/env python3
"""Dibuja las entradas del ícono de staging (#827) a partir de las de producción.

El ícono de staging es el mismo con un engranaje en el cuadrante inferior izquierdo (decisión de Cristian,
03/12, «Ícono stag.»; excepción del manual de marca § 9 solo para staging). Este script no se corre en CI ni
en Docker: se corre a mano cuando cambia el ícono de producción, y su salida (los tres PNG `*-staging*`) se
versiona. Después se regeneran los íconos con `scripts/marca/regenerar.sh`.

    python3 -I tool/marca/dibujar_staging.py        # necesita Pillow y NumPy

Salida (en tool/marca/):
  icono-app-staging-1024.png         maestro, 1024 × 1024, sin canal alfa
  android-primer-plano-staging.png   primer plano del ícono adaptativo (108 dp a 4x), con el engranaje
  android-monocromo-staging.png      capa monocroma del ícono temático, con el engranaje

En el adaptativo, Android recorta un círculo de 72 dp y la marca pide el símbolo dentro de uno de 66 dp:
el conjunto pin + engranaje se reduce y se centra para que entre entero (el pin queda algo más chico que el
de producción; es el costo de sumar el engranaje sin que el lanzador lo corte).
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

AQUI = Path(__file__).resolve().parent
ORO = (224, 180, 60)  # el del marcador del libro (#E0B43C)
SUPER = 4  # sobremuestreo para los bordes

# Engranaje en coordenadas del maestro de 1024 px: centro en el cuadrante inferior izquierdo, a la
# izquierda del pin y sin tocarlo; entra en el círculo de 512 px de un ícono redondo.
CENTRO = (262.0, 770.0)
R_PUNTA = 132.0
R_RAIZ = 104.0
R_AGUJERO = 44.0
DIENTES = 8


def forma_engranaje(lado, centro, escala):
    """Máscara 'L' (255 = engranaje) de `lado` × `lado` px, con el engranaje en `centro` (px) a `escala`."""
    s = SUPER
    img = Image.new("L", (lado * s, lado * s), 0)
    d = ImageDraw.Draw(img)
    cx, cy = centro[0] * s, centro[1] * s
    k = escala * s
    d.ellipse([cx - R_RAIZ * k, cy - R_RAIZ * k, cx + R_RAIZ * k, cy + R_RAIZ * k], fill=255)
    for i in range(DIENTES):
        a = 2 * math.pi * i / DIENTES
        pts = []
        # Diente trapezoidal: más ancho en la raíz (±12°) que en la punta (±7°).
        for da, r in ((-12, R_RAIZ - 6), (-7, R_PUNTA), (7, R_PUNTA), (12, R_RAIZ - 6)):
            ang = a + math.radians(da)
            pts.append((cx + r * k * math.cos(ang), cy + r * k * math.sin(ang)))
        d.polygon(pts, fill=255)
    d.ellipse([cx - R_AGUJERO * k, cy - R_AGUJERO * k, cx + R_AGUJERO * k, cy + R_AGUJERO * k], fill=0)
    return img.resize((lado, lado), Image.LANCZOS)


def maestro():
    base = Image.open(AQUI / "icono-app-1024.png").convert("RGB")
    mascara = forma_engranaje(1024, CENTRO, 1.0)
    oro = Image.new("RGB", base.size, ORO)
    salida = Image.composite(oro, base, mascara)
    salida.save(AQUI / "icono-app-staging-1024.png", optimize=True)


def capa_adaptativa(origen, destino, color_engranaje):
    """El pin de producción (432 × 432, a 0,388 del maestro) más el engranaje, reducidos para entrar
    en el círculo seguro de 66 dp (132 px de radio) y centrados."""
    lado = 432
    pin = Image.open(AQUI / origen).convert("RGBA")
    esc0 = 0.388  # símbolo del primer plano de producción / maestro
    centro_pin = (lado / 2, lado / 2)
    # Engranaje en coordenadas del primer plano de producción (el maestro se mapea con esc0 alrededor del centro).
    cg = (centro_pin[0] + (CENTRO[0] - 512) * esc0, centro_pin[1] + (CENTRO[1] - 512) * esc0)
    mascara = forma_engranaje(lado, cg, esc0)
    capa = pin.copy()
    relleno = Image.new("RGBA", pin.size, color_engranaje + (255,))
    capa = Image.composite(relleno, capa, mascara)
    # La máscara del engranaje con su agujero también tiene que borrar lo que hubiera: el pin no llega ahí.
    a = np.array(capa)[..., 3]
    ys, xs = np.nonzero(a > 10)
    pts = np.stack([xs, ys], axis=1).astype(float)
    # Círculo que encierra todo el contenido, centrado en el punto medio del rectángulo que lo contiene.
    c = np.array([(xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2])
    radio = float(np.max(np.linalg.norm(pts - c, axis=1)))
    esc = min(1.0, 132.0 / radio)
    nuevo = round(lado * esc)
    chico = capa.resize((nuevo, nuevo), Image.LANCZOS)
    # Se pega de modo que el centro del contenido caiga en el centro del lienzo.
    off = (round(lado / 2 - c[0] * esc), round(lado / 2 - c[1] * esc))
    salida = Image.new("RGBA", (lado, lado), (0, 0, 0, 0))
    salida.paste(chico, off, chico)
    salida.save(AQUI / destino, optimize=True)
    print(f"{destino}: radio {radio:.1f}, escala {esc:.3f}")


def color_del_monocromo():
    a = np.array(Image.open(AQUI / "android-monocromo.png").convert("RGBA"))
    visibles = a[a[..., 3] > 250]
    return tuple(int(x) for x in visibles[0][:3])


if __name__ == "__main__":
    maestro()
    capa_adaptativa("android-primer-plano.png", "android-primer-plano-staging.png", ORO)
    capa_adaptativa("android-monocromo.png", "android-monocromo-staging.png", color_del_monocromo())
