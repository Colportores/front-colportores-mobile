#!/usr/bin/env bash
# Prueba de scripts/version_code.sh (cálculo del versionCode de producción). Sin dependencias: corre en CI (job estatico)
# y en local con `bash scripts/test_version_code.sh`.
set -uo pipefail
cd "$(dirname "$0")/.."

fallos=0
espera_ok() { # $1 = descripción, $2 = esperado, $3 = base, $4 = corrida
  local salida
  if salida=$(bash scripts/version_code.sh "$3" "$4" 2>/dev/null) && [ "$salida" = "$2" ]; then
    echo "ok    $1"
  else
    echo "FALLA $1: esperaba «$2», salió «${salida:-(error)}»"; fallos=$((fallos + 1))
  fi
}
espera_error() { # $1 = descripción, $2 = base, $3 = corrida, $4 = texto del mensaje
  local salida
  if salida=$(bash scripts/version_code.sh "$2" "$3" 2>&1 >/dev/null); then
    echo "FALLA $1: tenía que fallar"; fallos=$((fallos + 1))
  elif printf '%s' "$salida" | grep -q -- "$4"; then
    echo "ok    $1"
  else
    echo "FALLA $1: falló pero el mensaje no dice «$4»: $salida"; fallos=$((fallos + 1))
  fi
}

espera_ok "base vacía = 100: corrida 1 da 101 (siempre > 1)" 101 "" 1
espera_ok "base 100, corrida 7" 107 100 7
espera_ok "base propia 500, corrida 3" 503 500 3
espera_ok "base 1 es válida: corrida 1 da 2" 2 1 1
espera_ok "monotónico: la corrida siguiente da más" 108 100 8
espera_ok "tope exacto de Play" 2100000000 2099999999 1
espera_error "base cero" 0 5 "VERSION_CODE_BASE"
espera_error "base negativa" -4 5 "VERSION_CODE_BASE"
espera_error "base con texto" 12a 5 "VERSION_CODE_BASE"
espera_error "base con ceros a la izquierda" 0100 5 "VERSION_CODE_BASE"
espera_error "base decimal" 1.5 5 "VERSION_CODE_BASE"
espera_error "base enorme" 99999999999 5 "VERSION_CODE_BASE"
espera_error "corrida vacía" 100 "" "corrida"
espera_error "corrida cero" 100 0 "corrida"
espera_error "corrida con texto" 100 abc "corrida"
espera_error "pasa del máximo de Play" 2100000000 1 "máximo"

if [ "$fallos" -eq 0 ]; then
  echo "✓ version_code: todo verde"
else
  echo "✗ version_code: ${fallos} falla(s)"; exit 1
fi
