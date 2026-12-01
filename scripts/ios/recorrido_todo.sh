#!/usr/bin/env bash
# El recorrido de iOS (#789) en las cuatro configuraciones de la decisión del 30/11 y el montaje de
# todas las capturas en una imagen.
#
#   scripts/ios/recorrido_todo.sh <Runner.app> <carpeta de salida>
# Variables: ANALIZADOR (binario de analizar_captura.swift), MONTAJE (binario de montaje.swift).
#
# Configuraciones (una subcarpeta cada una):
#   iphone-chico   iPhone 16e (el más chico que ofrece el runner), claro, texto normal.
#   iphone-promax  iPhone 17 Pro Max, claro, texto normal.
#   texto-200      iPhone 16e con el tamaño de letra de accesibilidad más cercano al 200 % de Flutter.
#   modo-oscuro    iPhone 16e con el aspecto oscuro del sistema.
# Cada una corre `recorrido.sh` completo; si una falla, las demás igual corren (para ver todas las
# fallas de una vez) y el resultado final es el de la peor.
set -uo pipefail

app="$1"; salida="$2"
: "${ANALIZADOR:?falta ANALIZADOR}"; : "${MONTAJE:?falta MONTAJE}"
mkdir -p "$salida"

# El UDID del primer simulador (del runtime de iOS más nuevo) que se llame como alguno de los nombres.
udid_de() {
  xcrun simctl list devices available -j | python3 -c "
import json, sys
nombres = sys.argv[1:]
d = json.load(sys.stdin)['devices']
def version(r): return tuple(int(x) for x in r.rsplit('iOS-', 1)[1].split('-'))
for r in sorted((r for r in d if 'SimRuntime.iOS-' in r), key=version, reverse=True):
    for nombre in nombres:
        for disp in d[r]:
            if disp['name'] == nombre:
                print(disp['udid']); sys.exit(0)
sys.exit('no hay ningún simulador entre: ' + ', '.join(nombres))
" "$@"
}

correr() {
  # correr <configuración> <ajuste de simctl ui…> -- <nombres de dispositivo…>
  local nombre="$1"; shift
  local ajustes=()
  while [ "$1" != "--" ]; do ajustes+=("$1"); shift; done; shift
  local udid; udid=$(udid_de "$@") || { echo "::error title=Recorrido $nombre::no hay un simulador entre: $*"; return 1; }
  echo "══ $nombre: $* ($udid)"
  xcrun simctl boot "$udid" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  # Pares «clave valor» de `simctl ui` (appearance dark, content_size accessibility-large…).
  local i=0
  while [ $i -lt ${#ajustes[@]} ]; do xcrun simctl ui "$udid" "${ajustes[$i]}" "${ajustes[$((i + 1))]}" || true; i=$((i + 2)); done
  local estado=0
  bash scripts/ios/recorrido.sh "$app" "$udid" "$salida/$nombre" || estado=$?
  # Se deja el simulador como estaba para la configuración que sigue.
  xcrun simctl ui "$udid" appearance light >/dev/null 2>&1 || true
  xcrun simctl ui "$udid" content_size large >/dev/null 2>&1 || true
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
  return "$estado"
}

peor=0
correr iphone-chico -- "iPhone 16e" "iPhone 17e" "iPhone 17" || peor=1
correr iphone-promax -- "iPhone 17 Pro Max" "iPhone 16 Pro Max" || peor=1
correr texto-200 content_size accessibility-large -- "iPhone 16e" "iPhone 17e" "iPhone 17" || peor=1
correr modo-oscuro appearance dark -- "iPhone 16e" "iPhone 17e" "iPhone 17" || peor=1

"$MONTAJE" "$salida/montaje.png" "$salida" 520 || { echo "::warning title=Recorrido::no se pudo armar el montaje"; peor=1; }
exit "$peor"
