#!/usr/bin/env bash
# Prepara los native assets de la app ANTES de la suite (CI): fuerza que corran los hooks de Dart y
# deja el binario de SQLCipher descargado en .dart_tool/hooks_runner/shared/sqlite3/.
#
# Por qué existe: el hook de `package:sqlite3` 3.x baja `libsqlcipher.<arch>.<os>` de los releases de
# GitHub (simolus3/sqlite3.dart) y NO mira el código HTTP de la respuesta: si GitHub contesta con un
# error, un corte o una respuesta truncada (cola saturada, rate limit), hashea ese cuerpo y falla con
# «Hash of downloaded file libsqlcipher.x64.linux.so is <otro hash>, expected 45db…» → «Building
# assets for package:sqlite3 failed». Es un fallo de red, no de un test, y tira un shard al azar.
# Al fallar no deja nada en el directorio compartido, así que repetir la descarga alcanza.
#
# Reintenta SOLO si la salida trae la firma de ese fallo de native assets (máx. NATIVE_ASSETS_INTENTOS
# corridas, 3 por defecto = 2 reintentos, con espera creciente). Cualquier otro error sale tal cual:
# esto nunca reintenta ni esconde un test rojo (el «test» que corre acá no prueba nada de la app).
#
# Uso: scripts/ci_preparar_native_assets.sh [comando…]
#   Sin comando corre un test vacío con `flutter test`, que es lo que dispara los hooks igual que
#   la suite real (misma configuración → mismo directorio compartido, la suite lo reutiliza).
set -uo pipefail
cd "$(dirname "$0")/.."

intentos=${NATIVE_ASSETS_INTENTOS:-3}
espera=${NATIVE_ASSETS_ESPERA:-20}
firma='Building native assets failed|Building assets for package:|Hash of downloaded file|By default, this package downloads a pre-compiled SQLite library'

if [ "$#" -eq 0 ]; then
  # Fuera de test/: no lo levanta la suite ni queda en git (.dart_tool/ está ignorado).
  prueba=".dart_tool/ci_native_assets/preparar_native_assets_test.dart"
  mkdir -p "$(dirname "$prueba")"
  printf "import 'package:flutter_test/flutter_test.dart';\n\nvoid main() => test('native assets listos', () {});\n" > "$prueba"
  set -- flutter test "$prueba"
fi

salida=$(mktemp)
trap 'rm -f "$salida"' EXIT

for ((n = 1; n <= intentos; n++)); do
  echo "▶ native assets, intento $n de $intentos: $*"
  "$@" 2>&1 | tee "$salida"
  codigo=${PIPESTATUS[0]}
  if [ "$codigo" -eq 0 ]; then
    exit 0
  fi
  if ! grep -Eq "$firma" "$salida"; then
    echo "::error::Falló por algo que no es la descarga de native assets: no se reintenta."
    exit "$codigo"
  fi
  if [ "$n" -lt "$intentos" ]; then
    pausa=$((espera * n))
    echo "::warning title=native assets::Falló la descarga del binario de sqlite3 (intento $n de $intentos). Reintento en ${pausa}s."
    sleep "$pausa"
  fi
done

echo "::error::No se pudieron preparar los native assets tras $intentos intentos (descarga de libsqlcipher desde GitHub Releases)."
exit "$codigo"
