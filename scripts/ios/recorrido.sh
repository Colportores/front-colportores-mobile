#!/usr/bin/env bash
# Recorrido de la app real en un iPhone simulado, con una captura por paso (#789).
#
# Instala un Runner.app compilado con `-t integration_test/recorrido_ios.dart` en un simulador ya
# encendido, lo abre y saca una captura cada vez que la app lo pide: la app deja el paso en
# `Documents/recorrido/paso` ("<número>|<nombre>") y espera; acá se saca la captura con
# `simctl io screenshot` y se escribe el número en `Documents/recorrido/ack`. La app deja `fin` al
# terminar o `fallo` (con lo que se veía) si algo no anduvo. Una pantalla que no se pudo visitar queda en
# `omitidas` (una línea por visita, con el paso, el error y los textos que se veían): el recorrido sigue
# con las demás y acá cada una cuenta como falla (#801: «todas las pantallas»).
#
#   scripts/ios/recorrido.sh <Runner.app> <udid> <carpeta de salida>
# Variables:
#   ANALIZADOR   binario de scripts/ios/analizar_captura.swift (obligatoria): ninguna captura puede
#                ser un color liso (negro, blanco o el fondo vacío).
#   TIEMPO       segundos que se espera el recorrido entero (1500 por defecto: las pestañas y las pantallas
#                que se abren desde ellas (#801); con la segunda tanda, 7200: ~373 pasos de ~15 s).
#   SEGUNDA_TANDA  «1» para que la app corra también las ~110 visitas de la segunda tanda con datos (#815): se
#                deja el archivo `Documents/recorrido_segunda_tanda`, que la app lee al arrancar.
# Sale con 0 si el recorrido terminó y ninguna captura es lisa; 1 si no. Deja <NN>-<paso>.png,
# <NN>-<paso>.json (el análisis) y recorrido.log.
set -uo pipefail

app="$1"; udid="$2"; salida="$3"
: "${ANALIZADOR:?falta ANALIZADOR (el binario de analizar_captura.swift)}"
tiempo="${TIEMPO:-1500}"
mkdir -p "$salida"
log="$salida/recorrido.log"; : > "$log"

bundle=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Info.plist")
echo "▶ recorrido: $bundle en $udid (hasta ${tiempo}s)"

xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
xcrun simctl uninstall "$udid" "$bundle" >/dev/null 2>&1 || true
xcrun simctl install "$udid" "$app" || { echo "::error title=Recorrido::no se pudo instalar la app"; exit 1; }
# Sin esto el sistema tapa el mapa con «¿Permitir que Colportores use tu ubicación?» y la captura sale con
# el diálogo de iOS en vez de la pantalla de la app.
xcrun simctl privacy "$udid" grant location "$bundle" >/dev/null 2>&1 || true
# La segunda tanda se pide con un archivo en Documents (el binario es el mismo para todas las configuraciones).
if [ "${SEGUNDA_TANDA:-0}" = "1" ]; then
  datos_app=$(xcrun simctl get_app_container "$udid" "$bundle" data) \
    || { echo "::error title=Recorrido::no se pudo ubicar la carpeta de datos de la app"; exit 1; }
  mkdir -p "$datos_app/Documents" && : > "$datos_app/Documents/recorrido_segunda_tanda" \
    || { echo "::error title=Recorrido::no se pudo pedir la segunda tanda"; exit 1; }
  echo "   segunda tanda: sí"
fi
xcrun simctl launch "$udid" "$bundle" >/dev/null \
  || { echo "::error title=Recorrido::la app no se pudo abrir"; exit 1; }

# Se captura la lista antes de buscar: con `set -o pipefail`, `launchctl list | grep -q` da «no está» cuando grep sale
# antes de que launchctl termine de escribir (SIGPIPE) y daba por cerrada una app viva (#801).
viva() {
  local lista
  lista=$(xcrun simctl spawn "$udid" launchctl list 2>/dev/null) || true
  case "$lista" in *"UIKitApplication:${bundle}"*) return 0 ;; *) return 1 ;; esac
}

carpeta=""
inicio=$(date +%s); ultimo=0; fallas=0; muertas=0
while [ $(( $(date +%s) - inicio )) -lt "$tiempo" ]; do
  if [ -z "$carpeta" ]; then
    datos=$(xcrun simctl get_app_container "$udid" "$bundle" data 2>/dev/null) && carpeta="$datos/Documents/recorrido"
  fi
  if [ -n "$carpeta" ] && [ -f "$carpeta/fallo" ]; then
    echo "::error title=Recorrido::el recorrido falló: $(head -c 600 "$carpeta/fallo" | tr '\n' ' ')"
    cat "$carpeta/fallo" | tee -a "$log"
    xcrun simctl io "$udid" screenshot --type=png "$salida/fallo.png" >/dev/null 2>&1 || true
    exit 1
  fi
  if [ -n "$carpeta" ] && [ -f "$carpeta/paso" ]; then
    linea=$(cat "$carpeta/paso"); numero="${linea%%|*}"; nombre="${linea#*|}"
    if [ "$numero" != "$ultimo" ]; then
      sleep 1.2
      archivo=$(printf '%s/%02d-%s' "$salida" "$numero" "${nombre#*-}")
      if xcrun simctl io "$udid" screenshot --type=png "$archivo.png" >/dev/null 2>&1 \
         && "$ANALIZADOR" "$archivo.png" > "$archivo.json" 2>>"$log"; then
        resumen=$(python3 - "$archivo.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
liso = d["dominante"] >= 0.995 or d["colores"] <= 2
print(("LISA " if liso else "ok   ") + f"dominante {d['dominante']:.3f}, {d['colores']} colores: " + " | ".join(d["textos"])[:120])
PY
)
        echo "   $nombre: $resumen" | tee -a "$log"
        # El primer paso es el arranque («Preparando la app…», un cuadro de marca sobre un fondo): el humo ya
        # prueba que no queda en blanco; acá solo cuentan las pantallas de la app.
        case "$resumen" in
          LISA*)
            if [ "$numero" -gt 1 ]; then fallas=$((fallas + 1)); echo "::error title=Recorrido::la captura «$nombre» es un color liso"
            else echo "::warning title=Recorrido::la captura «$nombre» es casi lisa (el arranque)"; fi ;;
        esac
      else
        echo "::error title=Recorrido::no se pudo sacar o analizar la captura «$nombre»"; fallas=$((fallas + 1))
      fi
      ultimo="$numero"
      echo "$numero" > "$carpeta/ack"
    fi
  fi
  if [ -n "$carpeta" ] && [ -f "$carpeta/fin" ]; then
    if [ -s "$carpeta/omitidas" ]; then
      cp "$carpeta/omitidas" "$salida/omitidas.txt"
      while IFS= read -r linea_omitida; do
        echo "::error title=Recorrido::pantalla omitida: ${linea_omitida:0:500}"
        echo "   omitida: $linea_omitida" >> "$log"
        fallas=$((fallas + 1))
      done < "$carpeta/omitidas"
    fi
    echo "   ✓ recorrido completo en $(( $(date +%s) - inicio )) s: $ultimo pasos"
    [ "$fallas" -eq 0 ] && exit 0 || exit 1
  fi
  # `launchctl list` puede no listar la app unos instantes al arrancar: se da por cerrada con seis
  # consultas seguidas (3 s) sin verla.
  if viva; then muertas=0; else muertas=$((muertas + 1)); fi
  if [ "$muertas" -ge 6 ]; then
    echo "::error title=Recorrido::la app se cerró sola a los $(( $(date +%s) - inicio )) s, en el paso $ultimo"
    xcrun simctl io "$udid" screenshot --type=png "$salida/cerrada.png" >/dev/null 2>&1 || true
    # El motivo: el informe de cierre que deja el sistema (el más nuevo de «Runner») y lo último que dijo.
    mkdir -p "$salida/informes"
    find "$HOME/Library/Logs/DiagnosticReports" -name 'Runner*' -mmin -15 -exec cp {} "$salida/informes/" \; 2>/dev/null || true
    for informe in "$salida"/informes/*; do
      [ -f "$informe" ] || continue
      echo "── $(basename "$informe")"; head -c 3500 "$informe" | tee -a "$log"
    done
    xcrun simctl spawn "$udid" log show --last 3m --style compact \
      --predicate 'process == "Runner" AND NOT subsystem BEGINSWITH "com.apple" AND NOT eventMessage CONTAINS "Metal"' 2>/dev/null | tail -40 | tee -a "$log"
    exit 1
  fi
  sleep 0.5
done
echo "::error title=Recorrido::a los ${tiempo}s el recorrido no terminó (último paso: $ultimo)"
xcrun simctl io "$udid" screenshot --type=png "$salida/sin-terminar.png" >/dev/null 2>&1 || true
exit 1
