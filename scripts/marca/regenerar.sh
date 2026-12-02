#!/usr/bin/env bash
# Regenera el ícono de la app y la pantalla de arranque (Android e iOS) desde tool/marca/ (#795).
#
#   docker compose -f compose.dev.yml run --rm flutter scripts/marca/regenerar.sh
#
# Corre flutter_launcher_icons (flutter_launcher_icons.yaml) y flutter_native_splash
# (flutter_native_splash.yaml). Las dos librerías además reescriben tres archivos que NO hay que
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
dart run flutter_native_splash:create

for f in "${INTACTOS[@]}"; do cp -p "$COPIA/$f" "$f"; done
rm -rf "$COPIA"
echo "✓ ícono y pantalla de arranque regenerados (revisá git status)"
