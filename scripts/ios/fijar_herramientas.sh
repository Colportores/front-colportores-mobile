#!/usr/bin/env bash
# Fija las herramientas de iOS del runner (#780, revisión de #782): el Xcode con el que se compila y el
# CocoaPods con el que se generó ios/Podfile.lock. Lo corren ios-build.yml e ios-release.yml antes de
# compilar, para que el día que GitHub actualice la imagen de macOS no cambien solos ni el SDK del
# binario que va a App Store ni la línea `COCOAPODS:` del lock (que haría fallar «pod install limpio»
# en PRs que no tocan iOS).
#
#   XCODE_VERSION   la versión de Xcode a usar (por ejemplo 26.6). La imagen trae varias en
#                   /Applications/Xcode_<versión>.app. Se sube a propósito, en un PR, junto con lo que
#                   haga falta regenerar.
# La versión de CocoaPods no se escribe acá: es la de ios/Podfile.lock, que es quien manda.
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

quiere=$(sed -n 's/^COCOAPODS: //p' ios/Podfile.lock)
[ -n "$quiere" ] || { echo "::error title=iOS::ios/Podfile.lock no dice con qué CocoaPods se generó (línea COCOAPODS:)."; exit 1; }
tiene=$(pod --version 2>/dev/null || echo ninguno)
if [ "$tiene" != "$quiere" ]; then
  echo "::warning title=iOS::el runner trae CocoaPods ${tiene} y ios/Podfile.lock se generó con ${quiere}: se instala ${quiere}."
  gem install cocoapods -v "$quiere" --no-document
  # `pod` usa la versión más nueva instalada: se saca la que no es.
  [ "$tiene" = ninguno ] || gem uninstall cocoapods -v "$tiene" --executables --ignore-dependencies || true
  tiene=$(pod --version 2>/dev/null || echo ninguno)
fi
if [ "$tiene" != "$quiere" ]; then
  echo "::error title=iOS::no se pudo dejar CocoaPods en ${quiere} (quedó ${tiene}). O se regenera ios/Podfile.lock con la versión del runner (artefacto «ios-generado» de ios-build.yml) o se revisa scripts/ios/fijar_herramientas.sh."
  exit 1
fi
echo "Xcode ${XCODE_VERSION} · CocoaPods ${tiene}"
