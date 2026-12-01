#!/usr/bin/env bash
# Pruebas de ios/scripts/configurar_entorno.sh (#780), la fase de Xcode que copia el Firebase del
# entorno y suma el cliente de Google al Info.plist. Corre en macOS (usa PlistBuddy y plutil), sin
# compilar nada: arma un bundle de mentira y mira qué deja. Lo llama ios-build.yml.
set -uo pipefail
cd "$(dirname "$0")/../.."
guion="$PWD/ios/scripts/configurar_entorno.sh"
PB=/usr/libexec/PlistBuddy
malas=0
ok() { echo "  ✓ $1"; }
mal() { echo "  ✗ $1"; malas=$((malas + 1)); }

# Una API key con la forma que exige Firebase, armada acá para no versionar nada que parezca una clave.
CLAVE="A$(printf 'x%.0s' $(seq 1 38))"
CLIENTE="1234567890-abcdefghij.apps.googleusercontent.com"
INVERTIDO="com.googleusercontent.apps.1234567890-abcdefghij"

firebase() {
  # firebase <archivo> <bundle id> [clave a borrar]
  cat > "$1" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>API_KEY</key><string>${CLAVE}</string>
<key>GCM_SENDER_ID</key><string>123456789012</string>
<key>BUNDLE_ID</key><string>$2</string>
<key>PROJECT_ID</key><string>proyecto-de-prueba</string>
<key>GOOGLE_APP_ID</key><string>1:123456789012:ios:abcdef0123456789</string>
</dict></plist>
EOF
  if [ -n "${3:-}" ]; then "$PB" -c "Delete :$3" "$1"; fi
}

preparar() {
  dir=$(mktemp -d)
  mkdir -p "$dir/src/Runner" "$dir/build/Runner.app"
  cat > "$dir/build/Runner.app/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleURLTypes</key><array><dict>
<key>CFBundleURLSchemes</key><array><string>io.supabase.colportores</string></array>
</dict></array>
</dict></plist>
EOF
}

correr() {
  # correr <VAR=valor>...  → $salida y $codigo
  salida=$(env -i PATH="$PATH" SRCROOT="$dir/src" TARGET_BUILD_DIR="$dir/build" \
    UNLOCALIZED_RESOURCES_FOLDER_PATH=Runner.app INFOPLIST_PATH=Runner.app/Info.plist \
    PRODUCT_BUNDLE_IDENTIFIER=com.colportores.colportoresMobile "$@" /bin/sh "$guion" 2>&1); codigo=$?
}
# Sin tubería: con `printf … | grep -q` y pipefail, grep corta al primer acierto y el pipeline puede
# dar error aunque el texto esté.
tiene() { case "$salida" in *"$1"*) return 0 ;; *) return 1 ;; esac; }
esquemas() { "$PB" -c "Print :CFBundleURLTypes" "$dir/build/Runner.app/Info.plist" 2>/dev/null; }
# ¿El Info.plist del build trae ese esquema? (sin tubería, por lo mismo que `tiene`).
con_esquema() { case "$(esquemas)" in *"$1"*) return 0 ;; *) return 1 ;; esac; }

echo "sin Firebase ni Google: compila, avisa y no deja nada en el bundle"
preparar; correr
[ "$codigo" -eq 0 ] && ok "no falla" || { mal "falló"; echo "$salida"; }
[ ! -e "$dir/build/Runner.app/GoogleService-Info.plist" ] && ok "sin plist de Firebase" || mal "dejó un plist"
tiene "sin push remotas" && tiene "respaldo en Drive no se puede conectar" && ok "avisa las dos cosas" || mal "no avisa"
"$PB" -c "Print :GIDClientID" "$dir/build/Runner.app/Info.plist" >/dev/null 2>&1 && mal "agregó GIDClientID" || ok "sin GIDClientID"

echo "sin Firebase pero exigido (producción): falla"
preparar; correr COLPORTORES_EXIGIR_FIREBASE=1
[ "$codigo" -ne 0 ] && tiene "IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64" && ok "falla y dice qué secreto falta" || mal "no falla"

echo "Firebase válido y cliente de Google"
preparar; firebase "$dir/src/Runner/GoogleService-Info.plist" com.colportores.colportoresMobile
correr COLPORTORES_GOOGLE_IOS_CLIENT_ID="$CLIENTE"
[ "$codigo" -eq 0 ] && ok "no falla" || { mal "falló"; echo "$salida"; }
cmp -s "$dir/src/Runner/GoogleService-Info.plist" "$dir/build/Runner.app/GoogleService-Info.plist" && ok "copia el plist" || mal "no copió el plist"
[ "$("$PB" -c "Print :GIDClientID" "$dir/build/Runner.app/Info.plist" 2>/dev/null)" = "$CLIENTE" ] && ok "GIDClientID" || mal "GIDClientID"
con_esquema "$INVERTIDO" && ok "esquema invertido" || mal "falta el esquema invertido"
con_esquema "io.supabase.colportores" && ok "conserva el esquema del deep link" || mal "perdió el esquema del deep link"
correr COLPORTORES_GOOGLE_IOS_CLIENT_ID="$CLIENTE"
[ "$(esquemas | grep -Fc "$INVERTIDO")" = 1 ] && ok "correrlo dos veces no repite el esquema" || mal "repitió el esquema"
plutil -lint "$dir/build/Runner.app/Info.plist" >/dev/null && ok "el Info.plist sigue siendo válido" || mal "rompió el Info.plist"

echo "Firebase con el cliente de Google adentro (CLIENT_ID) y sin variable"
preparar; firebase "$dir/src/Runner/GoogleService-Info.plist" com.colportores.colportoresMobile
"$PB" -c "Add :CLIENT_ID string $CLIENTE" "$dir/src/Runner/GoogleService-Info.plist"
correr
[ "$codigo" -eq 0 ] && con_esquema "$INVERTIDO" && ok "toma el cliente del plist de Firebase" || mal "no tomó el cliente del plist"

echo "configuraciones rotas: el build falla con el motivo (no sale una app que se cierra al abrir)"
preparar; firebase "$dir/src/Runner/GoogleService-Info.plist" com.colportores.colportoresMobile.staging; correr
[ "$codigo" -ne 0 ] && tiene "es de la app" && ok "plist de otro bundle id" || mal "aceptó el plist de otro bundle id"
[ ! -e "$dir/build/Runner.app/GoogleService-Info.plist" ] && ok "y no lo copió" || mal "lo copió igual"
for clave in GOOGLE_APP_ID GCM_SENDER_ID API_KEY PROJECT_ID BUNDLE_ID; do
  preparar; firebase "$dir/src/Runner/GoogleService-Info.plist" com.colportores.colportoresMobile "$clave"; correr
  [ "$codigo" -ne 0 ] && tiene "$clave" && ok "sin $clave" || mal "aceptó un plist sin $clave"
done
preparar; firebase "$dir/src/Runner/GoogleService-Info.plist" com.colportores.colportoresMobile
"$PB" -c "Set :GOOGLE_APP_ID 1:123456789012:android:abcdef" "$dir/src/Runner/GoogleService-Info.plist"; correr
[ "$codigo" -ne 0 ] && tiene "otra plataforma" && ok "plist de Android" || mal "aceptó el app id de Android"
preparar; firebase "$dir/src/Runner/GoogleService-Info.plist" com.colportores.colportoresMobile
"$PB" -c "Set :API_KEY corta" "$dir/src/Runner/GoogleService-Info.plist"; correr
[ "$codigo" -ne 0 ] && tiene "API_KEY" && ok "API key mal formada" || mal "aceptó una API key mal formada"
preparar; printf 'esto no es un plist' > "$dir/src/Runner/GoogleService-Info.plist"; correr
[ "$codigo" -ne 0 ] && tiene "no es un plist válido" && ok "archivo que no es un plist" || mal "aceptó un archivo que no es plist"
preparar; correr COLPORTORES_GOOGLE_IOS_CLIENT_ID="$INVERTIDO"
[ "$codigo" -ne 0 ] && tiene "tiene que terminar en" && ok "cliente de Google mal formado" || mal "aceptó un cliente mal formado"

if [ "$malas" -gt 0 ]; then echo "$malas pruebas fallaron"; exit 1; fi
echo "configurar_entorno.sh: todas las pruebas pasan"
