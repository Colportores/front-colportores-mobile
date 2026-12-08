#!/usr/bin/env bash
# Número de build de producción (versionCode de Android, y el mismo número para iOS): BASE + número de corrida.
#
#   bash scripts/version_code.sh <VERSION_CODE_BASE> <github.run_number>
#
# Imprime el número. BASE vacía = 100 (Play ya recibió el versionCode 1, subido a mano: el de CI tiene que ser siempre
# mayor). Sale con 1 y un mensaje claro si la base o la corrida no son enteros positivos o si el resultado pasa de
# 2100000000 (límite de Google Play). La usa production.yml (job plan) y la prueba scripts/test_version_code.sh.
set -euo pipefail

BASE_DEFECTO=100
MAXIMO=2100000000

base="${1:-}"
corrida="${2:-}"
[ -n "$base" ] || base="$BASE_DEFECTO"

entero_positivo() { printf '%s' "$1" | grep -Eq '^[1-9][0-9]{0,9}$'; }

if ! entero_positivo "$base" || [ "$base" -gt "$MAXIMO" ]; then
  echo "VERSION_CODE_BASE «${base}» inválida: tiene que ser un entero positivo (1 a ${MAXIMO}, sin ceros a la izquierda ni signos). Se corrige en Settings → Secrets and variables → Actions → Variables, o con: gh variable set VERSION_CODE_BASE --body ${BASE_DEFECTO}" >&2
  exit 1
fi
if ! entero_positivo "$corrida"; then
  echo "número de corrida «${corrida}» inválido: tiene que ser un entero positivo (github.run_number)." >&2
  exit 1
fi

codigo=$((base + corrida))
if [ "$codigo" -gt "$MAXIMO" ]; then
  echo "versionCode ${codigo} (VERSION_CODE_BASE ${base} + corrida ${corrida}) pasa del máximo de Google Play (${MAXIMO}): bajá VERSION_CODE_BASE." >&2
  exit 1
fi
echo "$codigo"
