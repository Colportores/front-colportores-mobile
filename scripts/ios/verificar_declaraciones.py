#!/usr/bin/env python3
"""Contrasta lo que iOS declara (Info.plist, Runner.entitlements, PrivacyInfo.xcprivacy, el proyecto de
Xcode, Swift Package Manager y los íconos) con lo que el código usa de verdad (#780).

Corre en Linux y en macOS, sin Xcode: solo lee archivos del repo. Lo llama ios-build.yml antes de gastar
un runner de macOS, y se puede correr a mano:  python3 scripts/ios/verificar_declaraciones.py

Cada regla dice por qué existe. Si una falla, o cambió el código (y hay que cambiar la declaración y la
tabla de docs/ios-deploy.md) o alguien tocó la declaración sin mirar el código.
"""
import json
import pathlib
import plistlib
import re
import struct
import sys

RAIZ = pathlib.Path(__file__).resolve().parents[2]
fallas = []


def falla(mensaje):
    fallas.append(mensaje)


def texto(ruta):
    return (RAIZ / ruta).read_text(encoding="utf-8")


def plist(ruta):
    with open(RAIZ / ruta, "rb") as f:
        return plistlib.load(f)


def exigir(condicion, mensaje):
    if not condicion:
        falla(mensaje)


# ------------------------------------------------------------------------------------------------
info = plist("ios/Runner/Info.plist")
proyecto = texto("ios/Runner.xcodeproj/project.pbxproj")
delegado = texto("ios/Runner/AppDelegate.swift")
pubspec = texto("pubspec.yaml")
lock = texto("pubspec.lock")

# --- Identidad, versión, dispositivo y orientación ----------------------------------------------
exigir(info.get("CFBundleIdentifier") == "$(PRODUCT_BUNDLE_IDENTIFIER)", "Info.plist: CFBundleIdentifier tiene que salir del build setting.")
exigir(info.get("CFBundleDisplayName") == "$(COLPORTORES_APP_NAME)", "Info.plist: CFBundleDisplayName tiene que ser $(COLPORTORES_APP_NAME) (identidad por entorno).")
exigir(info.get("CFBundleShortVersionString") == "$(FLUTTER_BUILD_NAME)", "Info.plist: la versión sale de pubspec ($(FLUTTER_BUILD_NAME)).")
exigir(info.get("CFBundleVersion") == "$(FLUTTER_BUILD_NUMBER)", "Info.plist: el número de build sale de Flutter ($(FLUTTER_BUILD_NUMBER)).")
exigir(info.get("LSRequiresIPhoneOS") is True, "Info.plist: LSRequiresIPhoneOS.")
exigir(info.get("UISupportedInterfaceOrientations") == ["UIInterfaceOrientationPortrait"], "Info.plist: solo vertical (#301).")
exigir(not any(k.endswith("~ipad") for k in info), "Info.plist: sin claves ~ipad (solo iPhone, #385).")
exigir(info.get("CFBundleDevelopmentRegion") == "es" and info.get("CFBundleLocalizations") == ["es"], "Info.plist: la app está en español (CFBundleDevelopmentRegion y CFBundleLocalizations).")
exigir(info.get("UILaunchStoryboardName") == "LaunchScreen", "Info.plist: UILaunchStoryboardName.")

familias = set(re.findall(r"TARGETED_DEVICE_FAMILY = ([^;]+);", proyecto))
exigir(familias == {"1"}, f"project.pbxproj: TARGETED_DEVICE_FAMILY tiene que ser 1 (solo iPhone) en todas las configuraciones: {familias}")
minimos = set(re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([^;]+);", proyecto))
exigir(minimos == {"15.0"}, f"project.pbxproj: IPHONEOS_DEPLOYMENT_TARGET tiene que ser 15.0 (#614): {minimos}")
# --- Dependencias nativas: Swift Package Manager, sin CocoaPods (#792) ----------------------------
exigir(not re.search(r"^\s*enable-swift-package-manager:\s*false", pubspec, re.M), "pubspec.yaml: Swift Package Manager no se apaga (#792; docs/ios-deploy.md § Dependencias nativas).")
for sobra in ("ios/Podfile", "ios/Podfile.lock"):
    exigir(not (RAIZ / sobra).exists(), f"{sobra}: iOS va por Swift Package Manager desde #792; no hay Podfile.")
exigir(not re.search(r"Pods|\[CP\]|PODS_", proyecto), "project.pbxproj: quedó integración de CocoaPods (Pods, [CP] o PODS_).")
exigir("FlutterGeneratedPluginSwiftPackage" in proyecto, "project.pbxproj: falta el paquete FlutterGeneratedPluginSwiftPackage (integración de Swift Package Manager de Flutter).")
exigir("Pods" not in texto("ios/Runner.xcworkspace/contents.xcworkspacedata"), "Runner.xcworkspace: quedó la referencia a Pods.xcodeproj.")
for modo in ("Debug", "Release"):
    exigir("Pods" not in texto(f"ios/Flutter/{modo}.xcconfig"), f"{modo}.xcconfig: quedó el #include de Pods.")
# Las versiones nativas quedan fijadas en los Package.resolved versionados (lo que era el Podfile.lock;
# decisión sobre #798). ios-build.yml falla si el build los cambia.
for resuelto in ("ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved", "ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"):
    ruta_resuelto = RAIZ / resuelto
    exigir(ruta_resuelto.is_file(), f"{resuelto}: falta (bajarlo del artefacto «ios-generado» de ios-build.yml).")
    if ruta_resuelto.is_file():
        fijados = {pin["identity"] for pin in json.loads(ruta_resuelto.read_text(encoding="utf-8")).get("pins", [])}
        for paquete in ("firebase-ios-sdk", "googlesignin-ios", "maplibre-gl-native-distribution"):
            exigir(paquete in fijados, f"{resuelto}: no fija {paquete}.")
ids = re.findall(r"PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);", proyecto)
de_la_app = [i for i in ids if "RunnerTests" not in i]
exigir(
    len(de_la_app) == 3 and set(de_la_app) == {'"com.colportores.mobile$(COLPORTORES_APP_ID_SUFFIX)"'},
    f"project.pbxproj: el bundle id de Runner es com.colportores.mobile + $(COLPORTORES_APP_ID_SUFFIX) en Debug, Release y Profile: {de_la_app}",
)
identidad = texto("ios/Flutter/Identidad.xcconfig")
for variable in ("COLPORTORES_APP_ID_SUFFIX", "COLPORTORES_APP_NAME", "COLPORTORES_APP_ICON_NAME", "COLPORTORES_GOOGLE_IOS_CLIENT_ID"):
    exigir(re.search(rf"^{variable} =", identidad, re.M), f"Identidad.xcconfig: falta el valor por defecto de {variable}.")
exigir(re.search(r"^COLPORTORES_APP_ICON_NAME = AppIcon$", identidad, re.M), "Identidad.xcconfig: sin entorno el ícono es AppIcon (el de producción).")
for modo in ("Debug", "Release"):
    exigir('#include "Identidad.xcconfig"' in texto(f"ios/Flutter/{modo}.xcconfig"), f"{modo}.xcconfig: tiene que incluir Identidad.xcconfig.")
exigir("DEVELOPMENT_TEAM" not in proyecto, "project.pbxproj: el Team ID no se versiona (entra por la variable APPLE_TEAM_ID del environment).")

# --- Permisos: cada plugin que pide uno tiene su texto, y no hay textos de permisos que no se piden
USO = {k: v for k, v in info.items() if k.startswith("NS") and k.endswith("UsageDescription")}
esperados = set()
if "geolocator" in lock:
    esperados.add("NSLocationWhenInUseUsageDescription")
if "image_picker" in lock:
    # Cámara, y Fotos porque el plugin enlaza la API aunque con PHPicker no se llegue a pedir.
    esperados |= {"NSCameraUsageDescription", "NSPhotoLibraryUsageDescription"}
exigir(set(USO) == esperados, f"Info.plist: los textos de permisos tienen que ser exactamente {sorted(esperados)}; hay {sorted(USO)}.")
for clave, valor in USO.items():
    exigir(isinstance(valor, str) and len(valor.strip()) >= 30 and valor.strip().endswith("."), f"Info.plist: {clave} necesita un texto concreto, en español y con punto final.")

dart = "\n".join(p.read_text(encoding="utf-8") for p in (RAIZ / "lib").rglob("*.dart") if not p.name.endswith(".g.dart"))
# «Siempre» o ubicación en segundo plano: si el código empieza a pedirlo, hay que declararlo (y decidirlo).
for prohibido in ("allowBackgroundLocationUpdates", "AppleSettings(", "requestTemporaryFullAccuracy", "myLocationEnabled: true"):
    exigir(prohibido not in dart, f"lib/: aparece «{prohibido}». Eso cambia los permisos de ubicación que iOS exige declarar: actualizar Info.plist, la definición BYPASS_PERMISSION_LOCATION_ALWAYS de los workflows de iOS y docs/ios-deploy.md.")
# Con Swift Package Manager, geolocator se compila sin el código de «siempre» por una definición que los
# dos workflows pasan a xcodebuild (el paquete no hereda los ajustes del proyecto). El archive de
# ios-release.yml la recibe aparte. verificar_build.py comprueba en el binario que llegó.
BYPASS = 'FLUTTER_XCODE_GCC_PREPROCESSOR_DEFINITIONS: "$(inherited) BYPASS_PERMISSION_LOCATION_ALWAYS=1"'
for flujo in ("ios-build.yml", "ios-release.yml"):
    exigir(BYPASS in texto(f".github/workflows/{flujo}"), f"{flujo}: geolocator se compila sin el permiso «siempre» ({BYPASS}).")
exigir('ajustes+=("GCC_PREPROCESSOR_DEFINITIONS=${FLUTTER_XCODE_GCC_PREPROCESSOR_DEFINITIONS}")' in texto(".github/workflows/ios-release.yml"), "ios-release.yml: el archive tiene que recibir la misma GCC_PREPROCESSOR_DEFINITIONS que `flutter build ios`.")
# Video (micrófono) o guardar en la galería: no se usan.
for prohibido in ("pickVideo", "pickMultipleMedia", "pickMedia(", "ImageGallerySaver", "GallerySaver"):
    exigir(prohibido not in dart, f"lib/: aparece «{prohibido}»: revisar NSMicrophoneUsageDescription / NSPhotoLibraryAddUsageDescription.")
exigir("requestFullMetadata: false" in dart, "lib/: image_picker tiene que llamarse con requestFullMetadata: false (si no, iOS pide el permiso de Fotos).")
# canLaunchUrl exige LSApplicationQueriesSchemes.
exigir(("canLaunchUrl" in dart) == ("LSApplicationQueriesSchemes" in info), "Info.plist: LSApplicationQueriesSchemes va si y solo si el código llama a canLaunchUrl.")
exigir("NSFaceIDUsageDescription" not in info and "evaluatePolicy" not in delegado, "Face ID: la app solo pregunta si hay bloqueo (canEvaluatePolicy); si pasa a autenticar hay que declarar NSFaceIDUsageDescription.")
# ATS: nada de HTTP en claro ni excepciones.
exigir("NSAppTransportSecurity" not in info, "Info.plist: sin excepciones de ATS (todo va por https).")
exigir(not re.search(r"['\"]http://(?!localhost|127\.0\.0\.1)", dart), "lib/: hay una URL http:// en claro; iOS (ATS) la bloquea.")

# --- Modos de fondo y tareas ---------------------------------------------------------------------
tarea_dart = re.search(r"nombreTareaRespaldoNocturno\s*=\s*'([^']+)'", dart)
exigir(tarea_dart is not None, "lib/: no se encontró nombreTareaRespaldoNocturno.")
if tarea_dart:
    tarea = tarea_dart.group(1)
    exigir(info.get("BGTaskSchedulerPermittedIdentifiers") == [tarea], f"Info.plist: BGTaskSchedulerPermittedIdentifiers tiene que ser [{tarea}] (el de Dart). iOS cierra la app si se registra una tarea sin declarar.")
    exigir(f'registerBGProcessingTask(withIdentifier: "{tarea}")' in delegado, "AppDelegate.swift: registra la misma tarea que Dart e Info.plist.")
modos = set(info.get("UIBackgroundModes", []))
esperados_fondo = set()
if "registerProcessingTask" in dart:
    esperados_fondo.add("processing")
# Las periódicas de workmanager en iOS (BGAppRefreshTask) se registran en AppDelegate; hoy no hay.
if "registerPeriodicTask(" in delegado or "registerBGAppRefresh" in delegado:
    esperados_fondo.add("fetch")
# Push remotas con FCM (firebase_messaging): capacidad Background Modes → remote-notification, decisión de
# Cristian del 01/12 (#799). Va mientras la app use firebase_messaging, haya o no handler de fondo.
if "firebase_messaging:" in pubspec or "FirebaseMessaging.onBackgroundMessage(" in dart:
    esperados_fondo.add("remote-notification")
exigir(modos == esperados_fondo, f"Info.plist: UIBackgroundModes tiene que ser exactamente lo que el código usa {sorted(esperados_fondo)}; hay {sorted(modos)}. Apple rechaza los modos declarados sin uso.")

# --- Esquemas de URL -----------------------------------------------------------------------------
esquemas = [e for t in info.get("CFBundleURLTypes", []) for e in t.get("CFBundleURLSchemes", [])]
redirect = re.search(r"'([a-z][a-z0-9+.-]*)://login-callback", dart)
exigir(redirect is not None, "lib/: no se encontró el esquema del deep link (…://login-callback).")
if redirect:
    exigir(esquemas == [redirect.group(1)], f"Info.plist: CFBundleURLTypes tiene que traer solo el esquema del deep link ({redirect.group(1)}); el de Google lo suma el build. Hay {esquemas}.")
    manifest = texto("android/app/src/main/AndroidManifest.xml")
    exigir(f'android:scheme="{redirect.group(1)}"' in manifest, "El esquema del deep link tiene que ser el mismo en Android e iOS.")
exigir("GIDClientID" not in info, "Info.plist: GIDClientID no se versiona; lo suma ios/scripts/configurar_entorno.sh con la variable del environment.")
exigir(info.get("FlutterDeepLinkingEnabled") is False, "Info.plist: FlutterDeepLinkingEnabled en false (los enlaces los maneja app_links).")

# --- Cifrado -------------------------------------------------------------------------------------
exigir(info.get("ITSAppUsesNonExemptEncryption") is True, "Info.plist: ITSAppUsesNonExemptEncryption en true (SQLCipher y libsodium: docs/ios-deploy.md § Cumplimiento de exportación).")

# --- Entitlements --------------------------------------------------------------------------------
ent = plist("ios/Runner/Runner.entitlements")
esperados_ent = set()
if "firebase_messaging" in lock:
    esperados_ent.add("aps-environment")
exigir(set(ent) == esperados_ent, f"Runner.entitlements: tiene que traer exactamente {sorted(esperados_ent)}; hay {sorted(ent)}.")
exigir(ent.get("aps-environment") == "development", "Runner.entitlements: aps-environment «development» (Xcode lo pasa a production al exportar).")
exigir(proyecto.count("CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;") == 3, "project.pbxproj: CODE_SIGN_ENTITLEMENTS en Debug, Release y Profile de Runner.")
exigir("groupId" not in dart, "lib/: flutter_secure_storage con groupId exige el entitlement keychain-access-groups.")

# --- Manifiesto de privacidad --------------------------------------------------------------------
priv = plist("ios/Runner/PrivacyInfo.xcprivacy")
exigir(priv.get("NSPrivacyTracking") is False and priv.get("NSPrivacyTrackingDomains") == [], "PrivacyInfo: sin seguimiento.")
apis = {a["NSPrivacyAccessedAPIType"]: a["NSPrivacyAccessedAPITypeReasons"] for a in priv.get("NSPrivacyAccessedAPITypes", [])}
esperadas_api = {}
if "volumeAvailableCapacity" in delegado:
    esperadas_api["NSPrivacyAccessedAPICategoryDiskSpace"] = ["E174.1"]
if re.search(r"\.stat\(\)|\.modified\b|lastModified", dart) or "package_info_plus" in lock:
    esperadas_api["NSPrivacyAccessedAPICategoryFileTimestamp"] = ["C617.1"]
if "maplibre_gl" in lock or "UserDefaults" in delegado:
    esperadas_api["NSPrivacyAccessedAPICategoryUserDefaults"] = ["CA92.1"]
exigir(apis == esperadas_api, f"PrivacyInfo: las APIs de razón requerida tienen que ser {esperadas_api}; hay {apis}.")
for prohibida, categoria in (("systemUptime", "SystemBootTime"), ("mach_absolute_time", "SystemBootTime"), ("activeInputModes", "ActiveKeyboards")):
    exigir(prohibida not in delegado, f"AppDelegate.swift usa {prohibida}: declarar NSPrivacyAccessedAPICategory{categoria} en PrivacyInfo.xcprivacy.")
datos = priv.get("NSPrivacyCollectedDataTypes", [])
exigir(len(datos) >= 1, "PrivacyInfo: faltan los datos recopilados.")
for d in datos:
    exigir(d.get("NSPrivacyCollectedDataTypeTracking") is False, f"PrivacyInfo: {d.get('NSPrivacyCollectedDataType')} no se usa para seguimiento.")
    exigir(d.get("NSPrivacyCollectedDataTypePurposes") == ["NSPrivacyCollectedDataTypePurposeAppFunctionality"], f"PrivacyInfo: {d.get('NSPrivacyCollectedDataType')} solo para que la app funcione.")
for sdk in ("firebase_analytics", "firebase_crashlytics", "sentry", "google_mobile_ads", "facebook", "appsflyer", "amplitude", "mixpanel"):
    exigir(f"\n  {sdk}" not in lock, f"pubspec.lock trae {sdk}: cambia lo que se declara en PrivacyInfo.xcprivacy y en App Store Connect.")
exigir(re.search(r"PrivacyInfo\.xcprivacy in Resources", proyecto), "project.pbxproj: PrivacyInfo.xcprivacy tiene que estar en los recursos de Runner.")
exigir("scripts/configurar_entorno.sh" in proyecto, "project.pbxproj: falta la fase que corre ios/scripts/configurar_entorno.sh.")

# --- Secretos: nada de eso en el repo ------------------------------------------------------------
exigir(not (RAIZ / "ios/Runner/GoogleService-Info.plist").exists() or "ios/Runner/GoogleService-Info.plist" in texto(".gitignore"), "GoogleService-Info.plist no se versiona.")
exigir("ios/Runner/GoogleService-Info.plist" in texto(".gitignore"), ".gitignore: ios/Runner/GoogleService-Info.plist.")

# --- Íconos y pantalla de lanzamiento ------------------------------------------------------------
def cabecera_png(ruta):
    with open(ruta, "rb") as f:
        datos_png = f.read(33)
    if datos_png[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    ancho, alto, _bits, tipo = struct.unpack(">IIBB", datos_png[16:26])
    return ancho, alto, tipo


# AppIcon es el de producción; AppIcon-staging, el de staging (el mismo con un engranaje, #827). Los dos
# catálogos cumplen lo mismo: PNG cuadrados del tamaño que dice su Contents.json, sin alfa.
for catalogo_de_iconos in ("AppIcon", "AppIcon-staging"):
    iconos = RAIZ / f"ios/Runner/Assets.xcassets/{catalogo_de_iconos}.appiconset"
    contenido = json.loads((iconos / "Contents.json").read_text(encoding="utf-8"))
    tamanos = set()
    for entrada in contenido["images"]:
        lado = round(float(entrada["size"].split("x")[0]) * int(entrada["scale"].rstrip("x")))
        tamanos.add((entrada["idiom"], lado))
        ruta = iconos / entrada.get("filename", "")
        if not ruta.is_file():
            falla(f"{catalogo_de_iconos}: falta {entrada.get('filename')}.")
            continue
        cab = cabecera_png(ruta)
        exigir(cab is not None and cab[0] == cab[1] == lado, f"{catalogo_de_iconos}: {ruta.name} tiene que ser un PNG de {lado}×{lado}.")
        # Tipos de color de PNG con alfa: 4 (gris+alfa) y 6 (RGBA). App Store rechaza el ícono con alfa.
        exigir(cab is not None and cab[2] in (0, 2, 3), f"{catalogo_de_iconos}: {ruta.name} no puede tener canal alfa.")
        if cab is not None and cab[2] == 3:
            exigir(b"tRNS" not in ruta.read_bytes(), f"{catalogo_de_iconos}: {ruta.name} tiene transparencia en la paleta.")
    for obligatorio in (("iphone", 120), ("iphone", 180), ("ios-marketing", 1024)):
        exigir(obligatorio in tamanos, f"{catalogo_de_iconos}: falta el ícono {obligatorio[0]} de {obligatorio[1]} px.")
# El catálogo sale de una variable (Identidad.xcconfig: AppIcon; staging la pisa con AppIcon-staging).
exigir(proyecto.count('ASSETCATALOG_COMPILER_APPICON_NAME = "$(COLPORTORES_APP_ICON_NAME)";') == 3, "project.pbxproj: el catálogo del ícono es $(COLPORTORES_APP_ICON_NAME) en Debug, Release y Profile.")
# La pantalla de lanzamiento la genera flutter_native_splash (flutter_native_splash.yaml, #795): el fondo
# es una imagen de 1×1 con el crema de la app (y su variante oscura), no un color del storyboard.
lanzamiento = texto("ios/Runner/Base.lproj/LaunchScreen.storyboard")
exigir('image="LaunchImage"' in lanzamiento, "LaunchScreen: el símbolo de la marca (LaunchImage).")
exigir('image="LaunchBackground"' in lanzamiento, "LaunchScreen: el fondo (LaunchBackground), no un color suelto.")
catalogo = RAIZ / "ios/Runner/Assets.xcassets"
for conjunto, nombres, minimo in (
    ("LaunchImage", ("LaunchImage.png", "LaunchImage@2x.png", "LaunchImage@3x.png", "LaunchImageDark.png", "LaunchImageDark@2x.png", "LaunchImageDark@3x.png"), 64),
    ("LaunchBackground", ("background.png", "darkbackground.png"), 1),
):
    for nombre in nombres:
        cab = cabecera_png(catalogo / f"{conjunto}.imageset" / nombre)
        exigir(cab is not None and cab[0] >= minimo and cab[1] >= minimo, f"{conjunto}.imageset/{nombre}: falta o es la imagen vacía de la plantilla (regenerar con scripts/marca/regenerar.sh).")
fondo_claro = (catalogo / "LaunchBackground.imageset/background.png").read_bytes()
fondo_oscuro = (catalogo / "LaunchBackground.imageset/darkbackground.png").read_bytes()
exigir(fondo_claro != fondo_oscuro, "LaunchBackground: el fondo claro y el oscuro no pueden ser el mismo (la variante oscura de la marca).")

# --- Canales nativos propios: lo que Dart llama existe en Swift ----------------------------------
for metodo in ("bloqueoPantalla", "nivelAlmacen", "abrirAjustesApp", "abrirEnlace", "marcarTelefono", "abrirAjustesSeguridad", "abrirAjustesAlmacenamiento", "abrirAjustesRed", "googleConfigurado", "bytesLibres", "excluirDeBackup", "estado", "pedir", "abrirAjustes", "alarmasExactas", "abrirAjustesAlarmas", "nivel"):
    exigir(f'"{metodo}"' in delegado, f"AppDelegate.swift: falta el método «{metodo}» que Dart llama por un canal propio.")

if fallas:
    print(f"{len(fallas)} declaraciones de iOS no coinciden con el código:\n")
    for f in fallas:
        print(f"  ✗ {f}")
    sys.exit(1)
print("Declaraciones de iOS: todo coincide con el código.")
