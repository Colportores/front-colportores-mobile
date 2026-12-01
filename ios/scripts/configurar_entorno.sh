#!/bin/sh
# Configuración por entorno del build de iOS (#780). La corre Xcode en cada build (fase «Colportores:
# configuración por entorno» del target Runner), después de procesar Info.plist y antes de firmar.
#
# Nada de lo que usa viene del repo: lo ponen los workflows (o quien compila a mano), y si falta la
# app compila igual y sale sin esa función. Lo que nunca hace es dejar pasar una configuración rota.
# Es una precaución: FirebaseApp.configure() corre al registrar los plugins, antes del primer cuadro
# y fuera del `try` de Dart, y el SDK de Google se configura con el cliente y su esquema URL. En el
# simulador se probó que sin archivo, con valores falsos bien formados y con un archivo ilegible la
# app abre igual; un archivo legible con valores mal formados no se probó, y es donde los SDK pueden
# lanzar una excepción nativa. En esos casos el build falla acá, con el motivo.
#
# 1. Firebase (push remotas, HU-NOT-003): ios/Runner/GoogleService-Info.plist (no versionado, .gitignore: es la
#    copia que el workflow hace de ios/config/<entorno>/GoogleService-Info.plist, que sí está en el repo, #809).
#    - Si está: se valida (formato, claves que Firebase exige, BUNDLE_ID igual al del build) y se copia
#      al bundle.
#    - Si no está: la app sale sin push remotas (PushRemotasFirebase.iniciar devuelve null). Con
#      COLPORTORES_EXIGIR_FIREBASE=1 (producción) es un error.
# 2. Google (respaldo en Drive, HU-SYNC-004): COLPORTORES_GOOGLE_IOS_CLIENT_ID (o, si no está, el
#    CLIENT_ID del GoogleService-Info.plist). Con él se agregan GIDClientID y el esquema URL
#    invertido al Info.plist del build. Sin él, «Conectar con Google» no conecta en iOS
#    (GoogleEnEstaPlataforma).
#
# Se puede probar suelto (scripts/ios/probar_configurar_entorno.sh, en macOS).
set -eu

PLISTBUDDY=/usr/libexec/PlistBuddy
ORIGEN_FIREBASE="${COLPORTORES_FIREBASE_PLIST:-${SRCROOT}/Runner/GoogleService-Info.plist}"
RECURSOS="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
DESTINO_FIREBASE="${RECURSOS}/GoogleService-Info.plist"
INFO="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
BUNDLE_ID="${PRODUCT_BUNDLE_IDENTIFIER}"
CLIENTE_GOOGLE="${COLPORTORES_GOOGLE_IOS_CLIENT_ID:-}"
EXIGIR_FIREBASE="${COLPORTORES_EXIGIR_FIREBASE:-0}"
SUFIJO_GOOGLE=".apps.googleusercontent.com"

falla() {
  echo "error: $1" >&2
  exit 1
}

leer() {
  # leer <archivo> <clave>: imprime el valor o nada si la clave no existe.
  "$PLISTBUDDY" -c "Print :$2" "$1" 2>/dev/null || true
}

# --- 1. Firebase -------------------------------------------------------------------------------
if [ -f "$ORIGEN_FIREBASE" ]; then
  plutil -lint "$ORIGEN_FIREBASE" >/dev/null 2>&1 \
    || falla "GoogleService-Info.plist no es un plist válido. Volvé a generar el de ios/config/<entorno>/ con FlutterFire y commitealo (docs/firebase.md)."
  for clave in GOOGLE_APP_ID GCM_SENDER_ID API_KEY PROJECT_ID BUNDLE_ID; do
    [ -n "$(leer "$ORIGEN_FIREBASE" "$clave")" ] \
      || falla "a GoogleService-Info.plist le falta la clave ${clave}: no es el archivo que entrega Firebase para una app de iOS (docs/ios-deploy.md)."
  done
  APP_ID_FIREBASE="$(leer "$ORIGEN_FIREBASE" GOOGLE_APP_ID)"
  echo "$APP_ID_FIREBASE" | grep -Eq '^[0-9]+:[0-9]+:ios:[0-9a-f]+$' \
    || falla "el GOOGLE_APP_ID de GoogleService-Info.plist no tiene la forma de una app de iOS (1:<número>:ios:<hex>): parece el archivo de otra plataforma (docs/ios-deploy.md)."
  # Firebase Installations exige una API key de 39 caracteres que empieza con «A»; con otra cosa
  # lanza una excepción nativa en cuanto se pide el token de las push.
  CLAVE_FIREBASE="$(leer "$ORIGEN_FIREBASE" API_KEY)"
  echo "$CLAVE_FIREBASE" | grep -Eq '^A[A-Za-z0-9_-]{38}$' \
    || falla "la API_KEY de GoogleService-Info.plist no tiene la forma que Firebase exige (39 caracteres, empieza con A): el archivo está incompleto o editado a mano (docs/ios-deploy.md)."
  BUNDLE_FIREBASE="$(leer "$ORIGEN_FIREBASE" BUNDLE_ID)"
  [ "$BUNDLE_FIREBASE" = "$BUNDLE_ID" ] \
    || falla "GoogleService-Info.plist es de la app «${BUNDLE_FIREBASE}» y se está compilando «${BUNDLE_ID}»: cada entorno (staging, producción) tiene su app de iOS en Firebase y su archivo (docs/ios-deploy.md)."
  mkdir -p "$RECURSOS"
  cp "$ORIGEN_FIREBASE" "$DESTINO_FIREBASE"
  echo "Firebase: GoogleService-Info.plist de ${BUNDLE_ID} copiado al bundle."
  if [ -z "$CLIENTE_GOOGLE" ]; then
    CLIENTE_GOOGLE="$(leer "$ORIGEN_FIREBASE" CLIENT_ID)"
  fi
else
  rm -f "$DESTINO_FIREBASE"
  if [ "$EXIGIR_FIREBASE" = 1 ]; then
    falla "falta ios/Runner/GoogleService-Info.plist y este build lo exige (COLPORTORES_EXIGIR_FIREBASE=1): sin él la app sale sin push remotas. El workflow lo copia de ios/config/<entorno>/GoogleService-Info.plist, que está en el repo (docs/ios-deploy.md)."
  fi
  echo "warning: sin ios/Runner/GoogleService-Info.plist: la app se compila sin push remotas (HU-NOT-003)."
fi

# --- 2. Google (respaldo en Drive) -------------------------------------------------------------
if [ -n "$CLIENTE_GOOGLE" ]; then
  case "$CLIENTE_GOOGLE" in
    ?*"$SUFIJO_GOOGLE") ;;
    *) falla "el ID de cliente de Google para iOS tiene que terminar en ${SUFIJO_GOOGLE} (variable GOOGLE_IOS_CLIENT_ID, docs/ios-deploy.md)." ;;
  esac
  [ -f "$INFO" ] || falla "no se encontró el Info.plist del build en ${INFO}."
  INVERTIDO="com.googleusercontent.apps.${CLIENTE_GOOGLE%"$SUFIJO_GOOGLE"}"
  "$PLISTBUDDY" -c "Delete :GIDClientID" "$INFO" >/dev/null 2>&1 || true
  "$PLISTBUDDY" -c "Add :GIDClientID string ${CLIENTE_GOOGLE}" "$INFO"
  # El esquema se agrega una sola vez, aunque el build sea incremental y el Info.plist ya lo traiga.
  if ! "$PLISTBUDDY" -c "Print :CFBundleURLTypes" "$INFO" 2>/dev/null | grep -Fq "$INVERTIDO"; then
    "$PLISTBUDDY" -c "Print :CFBundleURLTypes" "$INFO" >/dev/null 2>&1 \
      || "$PLISTBUDDY" -c "Add :CFBundleURLTypes array" "$INFO"
    "$PLISTBUDDY" \
      -c "Add :CFBundleURLTypes:0 dict" \
      -c "Add :CFBundleURLTypes:0:CFBundleTypeRole string Editor" \
      -c "Add :CFBundleURLTypes:0:CFBundleURLName string google-sign-in" \
      -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" \
      -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string ${INVERTIDO}" \
      "$INFO"
  fi
  echo "Google: GIDClientID y el esquema ${INVERTIDO} agregados al Info.plist del build."
else
  echo "warning: sin ID de cliente de Google para iOS (GOOGLE_IOS_CLIENT_ID): el respaldo en Drive no se puede conectar en este build."
fi
