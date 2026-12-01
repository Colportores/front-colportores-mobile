#!/usr/bin/env bash
# Fija el Xcode del runner (#780, revisión de #782): el Xcode con el que se compila, y por lo tanto el
# SDK de iOS del binario. Lo corren ios-build.yml e ios-release.yml antes de compilar, para que el día
# que GitHub actualice la imagen de macOS no cambie solo el SDK del binario que va a App Store.
#
#   XCODE_VERSION   la versión de Xcode a usar (por ejemplo 26.6). La imagen trae varias en
#                   /Applications/Xcode_<versión>.app. Se sube a propósito, en un PR.
#
# Desde #792 las dependencias nativas van por Swift Package Manager, que viene con Xcode: ya no hay
# CocoaPods que fijar (docs/ios-deploy.md § Dependencias nativas).
set -euo pipefail
cd "$(dirname "$0")/../.."

: "${XCODE_VERSION:?falta XCODE_VERSION}"
app="/Applications/Xcode_${XCODE_VERSION}.app"
if [ ! -d "$app" ]; then
  hay=$(ls /Applications | sed -n 's/^Xcode_\(.*\)\.app$/\1/p' | tr '\n' ' ')
  echo "::error title=iOS::el runner no trae Xcode ${XCODE_VERSION} (${app}). Versiones que hay: ${hay}. Elegir una en XCODE_VERSION (ios-build.yml e ios-release.yml), en un PR aparte."
  exit 1
fi
sudo xcode-select -s "${app}/Contents/Developer"
xcodebuild -version
echo "Xcode ${XCODE_VERSION} · Swift Package Manager $(swift package --version 2>/dev/null | head -1 || echo '?')"
