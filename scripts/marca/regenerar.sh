#!/usr/bin/env bash
# Regenera el ícono de la app y la pantalla de arranque (Android e iOS) desde tool/marca/ (#795).
#
#   docker compose -f compose.dev.yml run --rm flutter scripts/marca/regenerar.sh
#
# Corre flutter_launcher_icons (flutter_launcher_icons.yaml, y tool/marca/flutter_launcher_icons-staging.yaml
# para el ícono de staging, #827) y flutter_native_splash (flutter_native_splash.yaml). Las dos librerías además reescriben tres archivos que NO hay que
# tocar (reformatean el AndroidManifest y le quitan `screenOrientation`, cambian una opción de
# project.pbxproj y reformatean Info.plist): el script los guarda antes y los repone después (dentro de
# Docker un worktree no tiene git).
set -euo pipefail
cd "$(dirname "$0")/../.."

INTACTOS=(
  android/app/src/main/AndroidManifest.xml
  ios/Runner.xcodeproj/project.pbxproj
  ios/Runner/Info.plist
)
COPIA="$(mktemp -d)"
for f in "${INTACTOS[@]}"; do mkdir -p "$COPIA/$(dirname "$f")"; cp -p "$f" "$COPIA/$f"; done

flutter pub get
dart run flutter_launcher_icons
# Ícono de staging (#827). La librería toma como «sabor» cada flutter_launcher_icons-<sabor>.yaml de la raíz y,
# si hay alguno, no genera el principal: por eso el archivo se copia a la raíz recién ahora y se saca al terminar.
cp tool/marca/flutter_launcher_icons-staging.yaml flutter_launcher_icons-staging.yaml
dart run flutter_launcher_icons || { rm -f flutter_launcher_icons-staging.yaml; exit 1; }
rm -f flutter_launcher_icons-staging.yaml
dart run flutter_native_splash:create

for f in "${INTACTOS[@]}"; do cp -p "$COPIA/$f" "$f"; done
rm -rf "$COPIA"
echo "✓ ícono y pantalla de arranque regenerados (revisá git status)"
