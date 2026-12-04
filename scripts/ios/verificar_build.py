#!/usr/bin/env python3
"""Verifica un Runner.app ya compilado (#780): que lo declarado en el repo llegó al binario.

Corre en macOS (usa `lipo`), después de `flutter build ios`. Uso:
  python3 scripts/ios/verificar_build.py build/ios/iphoneos/Runner.app \
      --bundle-id com.colportores.mobile --nombre "Colportores Mobile" --numero 123 \
      [--firebase si|no] [--google <id de cliente>] [--icono AppIcon|AppIcon-staging] [--simulador]
"""
import argparse
import pathlib
import plistlib
import re
import subprocess
import sys

RAIZ = pathlib.Path(__file__).resolve().parents[2]
p = argparse.ArgumentParser()
p.add_argument("app")
p.add_argument("--bundle-id", required=True)
p.add_argument("--nombre", required=True)
p.add_argument("--numero", default=None)
p.add_argument("--firebase", choices=["si", "no"], default="no")
p.add_argument("--google", default="")
# Catálogo del ícono que tiene que traer el .app: AppIcon (producción) o AppIcon-staging (el de staging, #827).
p.add_argument("--icono", default="AppIcon")
p.add_argument("--simulador", action="store_true")
a = p.parse_args()

app = pathlib.Path(a.app)
fallas = []


def exigir(condicion, mensaje):
    if not condicion:
        fallas.append(mensaje)


def cargar(ruta):
    with open(ruta, "rb") as f:
        return plistlib.load(f)


def version_tupla(v):
    return tuple(int(x) for x in str(v).split("."))


info = cargar(app / "Info.plist")
version = re.search(r"^version:\s*([^+\s]+)", (RAIZ / "pubspec.yaml").read_text(encoding="utf-8"), re.M).group(1)

exigir(info.get("CFBundleIdentifier") == a.bundle_id, f"bundle id: {info.get('CFBundleIdentifier')} (se esperaba {a.bundle_id})")
exigir(info.get("CFBundleDisplayName") == a.nombre, f"nombre visible: {info.get('CFBundleDisplayName')!r} (se esperaba {a.nombre!r})")
exigir(info.get("CFBundleShortVersionString") == version, f"versión: {info.get('CFBundleShortVersionString')} (pubspec dice {version})")
if a.numero:
    exigir(str(info.get("CFBundleVersion")) == str(a.numero), f"número de build: {info.get('CFBundleVersion')} (se esperaba {a.numero})")
exigir(info.get("UIDeviceFamily") == [1], f"UIDeviceFamily: {info.get('UIDeviceFamily')} (solo iPhone = [1])")
exigir(info.get("MinimumOSVersion") == "15.0", f"MinimumOSVersion: {info.get('MinimumOSVersion')} (15.0)")
exigir(info.get("UISupportedInterfaceOrientations") == ["UIInterfaceOrientationPortrait"], "orientaciones: solo vertical")
exigir(info.get("BGTaskSchedulerPermittedIdentifiers") == ["com.colportores.respaldo_nocturno"], "BGTaskSchedulerPermittedIdentifiers")
# processing: el respaldo de la noche (workmanager); remote-notification: push de FCM, decisión de Cristian del
# 01/12 (#799). Exactamente estos dos: Apple rechaza modos declarados sin uso.
exigir(
    info.get("UIBackgroundModes") == ["processing", "remote-notification"],
    f"UIBackgroundModes: {info.get('UIBackgroundModes')} (se esperaba ['processing', 'remote-notification'])",
)
exigir(info.get("ITSAppUsesNonExemptEncryption") is True, "ITSAppUsesNonExemptEncryption")
exigir(info.get("CFBundleDevelopmentRegion") == "es", "CFBundleDevelopmentRegion: es")
exigir(info.get("UILaunchStoryboardName") == "LaunchScreen", "UILaunchStoryboardName")
for clave in ("NSLocationWhenInUseUsageDescription", "NSCameraUsageDescription", "NSPhotoLibraryUsageDescription"):
    exigir(bool(info.get(clave)), f"falta {clave}")
exigir("NSLocationAlwaysAndWhenInUseUsageDescription" not in info, "no se pide ubicación «siempre»")
exigir("CFBundlePrimaryIcon" in info.get("CFBundleIcons", {}), "el ícono (AppIcon) no llegó al Info.plist compilado")
nombre_del_icono = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}).get("CFBundleIconName") or info.get("CFBundleIconName")
exigir(nombre_del_icono == a.icono, f"catálogo del ícono: {nombre_del_icono!r} (se esperaba {a.icono!r}: staging lleva el ícono con engranaje, producción el de siempre)")
exigir((app / "Assets.car").is_file(), "falta Assets.car (íconos e imagen de lanzamiento)")

esquemas = [e for t in info.get("CFBundleURLTypes", []) for e in t.get("CFBundleURLSchemes", [])]
exigir("io.supabase.colportores" in esquemas, f"falta el esquema del deep link: {esquemas}")
if a.google:
    invertido = "com.googleusercontent.apps." + a.google.removesuffix(".apps.googleusercontent.com")
    exigir(info.get("GIDClientID") == a.google, f"GIDClientID: {info.get('GIDClientID')}")
    exigir(invertido in esquemas, f"falta el esquema invertido de Google ({invertido}): {esquemas}")
    exigir(esquemas.count(invertido) == 1, "el esquema invertido de Google está repetido")
else:
    exigir("GIDClientID" not in info, "GIDClientID no debería estar: este build no trae cliente de Google")
    exigir(all(not e.startswith("com.googleusercontent.apps.") for e in esquemas), "sobra el esquema de Google")

privacidad = app / "PrivacyInfo.xcprivacy"
exigir(privacidad.is_file(), "falta PrivacyInfo.xcprivacy en el bundle")
if privacidad.is_file():
    exigir(cargar(privacidad).get("NSPrivacyTracking") is False, "PrivacyInfo.xcprivacy: NSPrivacyTracking")

firebase = app / "GoogleService-Info.plist"
if a.firebase == "si":
    exigir(firebase.is_file(), "falta GoogleService-Info.plist en el bundle")
    if firebase.is_file():
        exigir(cargar(firebase).get("BUNDLE_ID") == a.bundle_id, "GoogleService-Info.plist es de otro bundle id")
else:
    exigir(not firebase.exists(), "GoogleService-Info.plist no debería estar en este build")


def arquitecturas(binario):
    r = subprocess.run(["lipo", "-archs", str(binario)], capture_output=True, text=True)
    return r.stdout.split() if r.returncode == 0 else ["?"]


esperadas = None if a.simulador else ["arm64"]
binarios = [app / info["CFBundleExecutable"]]
marcos = sorted((app / "Frameworks").glob("*.framework")) if (app / "Frameworks").is_dir() else []
print(f"{app}: {info.get('CFBundleIdentifier')} «{info.get('CFBundleDisplayName')}» {info.get('CFBundleShortVersionString')} ({info.get('CFBundleVersion')})")
print(f"  Runner: {' '.join(arquitecturas(binarios[0]))}")
if esperadas:
    exigir(arquitecturas(binarios[0]) == esperadas, f"Runner: arquitecturas {arquitecturas(binarios[0])} (solo arm64)")
con_manifiesto, sin_manifiesto = [], []
for marco in marcos:
    mi = cargar(marco / "Info.plist") if (marco / "Info.plist").is_file() else {}
    binario = marco / mi.get("CFBundleExecutable", marco.stem)
    archs = arquitecturas(binario)
    minimo = mi.get("MinimumOSVersion", "?")
    print(f"  {marco.name}: {' '.join(archs)} · iOS {minimo}")
    if esperadas:
        exigir(archs == esperadas, f"{marco.name}: arquitecturas {archs} (solo arm64; nada de i386/x86_64)")
    else:
        exigir("arm64" in archs, f"{marco.name}: el simulador de Apple Silicon necesita arm64 ({archs})")
    if minimo != "?":
        exigir(version_tupla(minimo) <= (15, 0), f"{marco.name}: pide iOS {minimo}, más que el mínimo de la app (15.0)")
    # El manifiesto puede estar en la raíz del framework o dentro de su bundle de recursos
    # (FirebaseCore.framework/FirebaseCore_Privacy.bundle/PrivacyInfo.xcprivacy).
    (con_manifiesto if any(marco.rglob("PrivacyInfo.xcprivacy")) else sin_manifiesto).append(marco.name)
paquetes = sorted(q.name for q in app.glob("*.bundle") if any(q.rglob("PrivacyInfo.xcprivacy")))
print(f"  manifiestos de privacidad: la app, {len(con_manifiesto)} frameworks ({', '.join(con_manifiesto)}) y {len(paquetes)} bundles ({', '.join(paquetes)})")
print(f"  frameworks sin manifiesto propio: {', '.join(sin_manifiesto) or 'ninguno'}")

# geolocator sin el código del permiso «siempre» (#792): con Swift Package Manager la definición
# BYPASS_PERMISSION_LOCATION_ALWAYS entra por la línea de comandos de xcodebuild (los workflows de iOS),
# no por un Podfile. Con ella, el plugin no compila `containsLocationAlwaysDescription` (PermissionHandler.m)
# ni la llamada a requestAlwaysAuthorization que cuelga de ese método. Se busca en todos los binarios
# del .app, porque el plugin puede quedar dentro de Runner (estático), en Runner.debug.dylib (build de
# debug de Xcode) o en su propio framework.
con_geolocator, con_siempre = [], []
for binario in binarios + sorted(app.glob("*.dylib")) + [m / (cargar(m / "Info.plist").get("CFBundleExecutable", m.stem) if (m / "Info.plist").is_file() else m.stem) for m in marcos]:
    if not binario.is_file():
        continue
    datos = binario.read_bytes()
    if b"GeolocatorPlugin" in datos:
        con_geolocator.append(binario.name)
    if b"containsLocationAlwaysDescription" in datos:
        con_siempre.append(binario.name)
exigir(con_geolocator, "no se encontró geolocator (GeolocatorPlugin) en ningún binario: la comprobación del permiso «siempre» no sirve así")
exigir(not con_siempre, f"geolocator se compiló CON el código del permiso «siempre» ({', '.join(con_siempre)}): falta BYPASS_PERMISSION_LOCATION_ALWAYS=1 (FLUTTER_XCODE_GCC_PREPROCESSOR_DEFINITIONS del workflow)")
print(f"  geolocator en {', '.join(con_geolocator) or '—'}; código de «siempre»: {', '.join(con_siempre) or 'no'}")

if fallas:
    print(f"\n{len(fallas)} problemas en {app}:")
    for f in fallas:
        print(f"  ✗ {f}")
    sys.exit(1)
print("  ✓ el build trae lo declarado")
