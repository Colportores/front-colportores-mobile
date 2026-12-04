#!/usr/bin/env bash
# Prueba de humo del arranque en el simulador de iPhone (#780, «ninguna pantalla en negro»).
#
# Instala un Runner.app en un simulador ya encendido, lo abre y espera a que se vea la pantalla
# esperada: la captura no puede ser un color liso (negro, blanco o el fondo vacío) y el texto que se
# lee en ella (OCR) tiene que coincidir. Si la app se cierra sola, falla y deja su salida.
#
#   scripts/ios/humo.sh <Runner.app> <udid> <nombre> <carpeta de salida>
# Variables:
#   ANALIZADOR   binario de scripts/ios/analizar_captura.swift (obligatoria).
#   ESPERADO     expresión regular (grep -E, sin distinguir mayúsculas) que tiene que aparecer en el
#                texto de la pantalla. Por defecto, la pantalla de inicio de sesión.
#   TIEMPO       segundos que se espera (90).
#   ABRIR_URL    si está, después de ver la pantalla se le pide al sistema que abra esa URL (deep
#                link). iOS pregunta antes («Open in "<app>"?») y simctl no puede contestar, así que
#                esto NO prueba que la app reciba el enlace: prueba que el esquema quedó registrado a
#                nombre de la app (el sistema la ofrece) y que la app sigue viva. El diálogo queda en
#                pantalla: usarlo solo en la ÚLTIMA corrida sobre ese simulador.
#   ESPERADO_ENLACE  lo que tiene que leerse después de pedir el enlace (por defecto, la pregunta
#                del sistema).
#   LIMPIAR      «no» conserva los datos de la app entre corridas (por defecto se desinstala antes).
# Sale con 0 si se vio la pantalla; 1 si no. Deja <nombre>.png y <nombre>.json, y si falla <nombre>.log.
set -uo pipefail

app="$1"; udid="$2"; nombre="$3"; salida="$4"
: "${ANALIZADOR:?falta ANALIZADOR (el binario de analizar_captura.swift)}"
esperado="${ESPERADO:-jornada|Entrar|CONTRASE}"
tiempo="${TIEMPO:-90}"
mkdir -p "$salida"
png="$salida/$nombre.png"; json="$salida/$nombre.json"; log="$salida/$nombre.log"
: > "$log"

bundle=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Info.plist")
ejecutable=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$app/Info.plist")
echo "▶ $nombre: $bundle en $udid (espera «${esperado}», hasta ${tiempo}s)"

xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
if [ "${LIMPIAR:-si}" != no ]; then xcrun simctl uninstall "$udid" "$bundle" >/dev/null 2>&1 || true; fi
xcrun simctl install "$udid" "$app" || { echo "::error title=Humo $nombre::no se pudo instalar la app en el simulador"; exit 1; }
xcrun simctl launch "$udid" "$bundle" >/dev/null \
  || { echo "::error title=Humo $nombre::la app no se pudo abrir"; exit 1; }

registro() {
  # Lo último que la app y el sistema dijeron de ella (el registro unificado del simulador).
  xcrun simctl spawn "$udid" log show --last 3m --style compact \
    --predicate "process == \"$ejecutable\" AND NOT subsystem BEGINSWITH \"com.apple\"" 2>/dev/null | tail -80 > "$log" || true
  cat "$log"
}

# ¿La app sigue abierta? Primero se guarda la lista y después se busca: con `launchctl … | grep -q`
# y `pipefail`, grep corta al primer acierto, el otro lado muere por SIGPIPE y el pipeline da error
# aunque la app esté (así falló una corrida con la app viva y dibujando).
presente() {
  local lista
  lista=$(xcrun simctl spawn "$udid" launchctl list 2>/dev/null || true)
  case "$lista" in *"UIKitApplication:${bundle}"*) return 0 ;; *) return 1 ;; esac
}
# Solo se da por cerrada si no aparece en dos lecturas seguidas: una app que se cerró sigue cerrada.
viva() {
  presente && return 0
  sleep 2
  presente
}

mirar() {
  # Saca una captura y la analiza. Devuelve 0 si tiene contenido y el texto esperado.
  xcrun simctl io "$udid" screenshot --type=png "$png" >/dev/null 2>&1 || return 2
  "$ANALIZADOR" "$png" > "$json" 2>>"$log" || return 2
  python3 - "$json" "$1" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
texto = " | ".join(d["textos"])
liso = d["dominante"] >= 0.995 or d["colores"] <= 2
hay = re.search(sys.argv[2], texto, re.I) is not None
print(f"   dominante {d['dominante']:.4f} ({d['colorDominante']}), {d['colores']} colores, ocr {d['ocr']}: {texto[:160]}")
sys.exit(0 if (hay and not liso) else (3 if liso else 4))
PY
}

inicio=$(date +%s); visto=1; estado=0
while [ $(( $(date +%s) - inicio )) -lt "$tiempo" ]; do
  sleep 3
  if ! viva; then
    echo "::error title=Humo $nombre::la app se cerró sola a los $(( $(date +%s) - inicio )) s (ver $nombre.log y la captura)"
    xcrun simctl io "$udid" screenshot --type=png "$png" >/dev/null 2>&1 || true
    registro
    exit 1
  fi
  mirar "$esperado"; estado=$?
  if [ "$estado" -eq 0 ]; then visto=0; break; fi
done

if [ "$visto" -ne 0 ]; then
  case "$estado" in
    3) motivo="la pantalla es un color liso (negro, blanco o vacía)" ;;
    4) motivo="hay contenido, pero no es la pantalla esperada («${esperado}»)" ;;
    *) motivo="no se pudo sacar o analizar la captura" ;;
  esac
  echo "::error title=Humo $nombre::a los ${tiempo}s $motivo"
  registro
  exit 1
fi
echo "   ✓ pantalla esperada a los $(( $(date +%s) - inicio )) s"

if [ -n "${ABRIR_URL:-}" ]; then
  xcrun simctl openurl "$udid" "$ABRIR_URL" || echo "::warning title=Humo $nombre::simctl openurl no pudo abrir el enlace"
  sleep 6
  png="$salida/$nombre-enlace.png"; json="$salida/$nombre-enlace.json"
  if ! viva; then
    echo "::error title=Humo $nombre::la app se cerró al abrir el enlace"
    registro
    exit 1
  fi
  # El sistema pregunta si abre el enlace en la app: solo lo hace si la app registró ese esquema.
  enlace_esperado="${ESPERADO_ENLACE:-Open in|Abrir en}"
  mirar "$enlace_esperado" || { echo "::error title=Humo $nombre::el sistema no ofreció abrir el enlace en la app: el esquema de «${ABRIR_URL%%:*}» no quedó registrado (CFBundleURLTypes)"; exit 1; }
  echo "   ✓ el esquema ${ABRIR_URL%%:*} está registrado a nombre de la app (iOS ofrece abrirla) y la app sigue viva"
  # Sin `terminate`: el diálogo del sistema queda arriba; esta tiene que ser la última corrida.
  exit 0
fi
xcrun simctl terminate "$udid" "$bundle" >/dev/null 2>&1 || true
exit 0
