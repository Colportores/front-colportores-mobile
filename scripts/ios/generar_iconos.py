#!/usr/bin/env python3
"""Genera el ícono de la app y la imagen de lanzamiento de iOS a partir de la marca del inicio de sesión.

La marca es la del canvas «Login Colportor» (`_MarcaColportaje` en login_page.dart): un cuadrado navy
(#002856) de esquinas redondeadas (7 de radio sobre 26 de lado) sobre el crema de la app (#FAFAF7).
No hay un ícono diseñado aparte: este sale de esa marca, tal cual. Si se diseña uno, se reemplazan los
PNG y este script deja de hacer falta (docs/ios-deploy.md § Íconos).

Reglas de App Store que cumple (y que verifica `scripts/ios/verificar_declaraciones.py`):
- todos los PNG del ícono son cuadrados, opacos (RGB, sin canal alfa) y sin esquinas redondeadas:
  la máscara la pone iOS;
- están todos los tamaños que lista `AppIcon.appiconset/Contents.json`, incluido el de 1024×1024.

Uso (necesita Pillow):  python3 scripts/ios/generar_iconos.py
"""
import json
import pathlib

from PIL import Image, ImageDraw

RAIZ = pathlib.Path(__file__).resolve().parents[2]
ICONOS = RAIZ / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
LANZAMIENTO = RAIZ / "ios/Runner/Assets.xcassets/LaunchImage.imageset"

NAVY = (0x00, 0x28, 0x56)
CREMA = (0xFA, 0xFA, 0xF7)
# Proporciones de la marca: radio 7 sobre lado 26. En el ícono el cuadrado ocupa el 52 % del lado.
RADIO_SOBRE_LADO = 7 / 26
LADO_SOBRE_ICONO = 0.52
# Lado de la marca en la pantalla de lanzamiento, en puntos: el mismo de `ArranqueDeLaApp` (56).
LADO_LANZAMIENTO_PT = 56
SOBREMUESTREO = 8


def marca(lado_px: int, fondo):
    """La marca sola, de `lado_px`, sobre `fondo` (None = transparente), con bordes suavizados."""
    grande = lado_px * SOBREMUESTREO
    modo = "RGBA" if fondo is None else "RGB"
    img = Image.new(modo, (grande, grande), (0, 0, 0, 0) if fondo is None else fondo)
    ImageDraw.Draw(img).rounded_rectangle(
        (0, 0, grande - 1, grande - 1), radius=round(grande * RADIO_SOBRE_LADO), fill=NAVY
    )
    return img.resize((lado_px, lado_px), Image.LANCZOS)


def icono(lado_px: int):
    """El ícono: fondo crema a sangre, la marca centrada. RGB, sin alfa."""
    grande = lado_px * SOBREMUESTREO
    img = Image.new("RGB", (grande, grande), CREMA)
    lado = round(grande * LADO_SOBRE_ICONO)
    x0 = (grande - lado) // 2
    ImageDraw.Draw(img).rounded_rectangle(
        (x0, x0, x0 + lado - 1, x0 + lado - 1), radius=round(lado * RADIO_SOBRE_LADO), fill=NAVY
    )
    return img.resize((lado_px, lado_px), Image.LANCZOS)


def main():
    contenido = json.loads((ICONOS / "Contents.json").read_text(encoding="utf-8"))
    hechos = {}
    for entrada in contenido["images"]:
        puntos = float(entrada["size"].split("x")[0])
        escala = int(entrada["scale"].rstrip("x"))
        lado = round(puntos * escala)
        nombre = entrada["filename"]
        if hechos.get(nombre, lado) != lado:
            raise SystemExit(f"{nombre}: dos tamaños distintos en Contents.json")
        hechos[nombre] = lado
        icono(lado).save(ICONOS / nombre, format="PNG", optimize=True)
    for sufijo, escala in (("", 1), ("@2x", 2), ("@3x", 3)):
        marca(LADO_LANZAMIENTO_PT * escala, None).save(
            LANZAMIENTO / f"LaunchImage{sufijo}.png", format="PNG", optimize=True
        )
    print(f"{len(hechos)} íconos y 3 imágenes de lanzamiento")


if __name__ == "__main__":
    main()
