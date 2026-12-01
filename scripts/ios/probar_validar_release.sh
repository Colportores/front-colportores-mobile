#!/usr/bin/env bash
# Pruebas de scripts/ios/validar_release.sh (#780): sin credenciales no pasa, dice todo lo que falta
# y nunca imprime un valor. Corre en Linux (lo llama ios-build.yml).
set -uo pipefail
cd "$(dirname "$0")/../.."
malas=0
ok() { echo "  ✓ $1"; }
mal() { echo "  ✗ $1"; malas=$((malas + 1)); }

correr() {
  # correr <VAR=valor>...  → deja la salida en $salida y el código en $codigo
  salida=$(env -i PATH="$PATH" "$@" bash scripts/ios/validar_release.sh 2>&1); codigo=$?
}
tiene() { printf '%s' "$salida" | grep -Fq -- "$1"; }

COMPLETO=(
  ENTORNO=production RAMA=production SUBIR=true TAG=v1.4.0 VERSION_PUBSPEC=1.4.0
  APPLE_TEAM_ID=ABCDE12345 APP_STORE_CONNECT_KEY_ID=ABC123DEFG
  APP_STORE_CONNECT_ISSUER_ID=12345678-1234-1234-1234-123456789abc
  HAY_API_KEY=true HAY_FIREBASE=true
  GOOGLE_IOS_CLIENT_ID=1234567890-abcdefghij.apps.googleusercontent.com
  GOOGLE_SERVER_CLIENT_ID=1234567890-web.apps.googleusercontent.com
  APP_ENV=production SUPABASE_URL=https://produccionref.supabase.co SUPABASE_ANON_KEY=sb_publishable_prod
  SUPABASE_REF_DEFECTO=ohdsavwpasfpapbyutrv SUPABASE_ANON_KEY_DEV=sb_publishable_dev SUFIJO=
)

echo "producción sin nada cargado"
correr ENTORNO=production RAMA=production
[ "$codigo" -ne 0 ] && ok "falla" || mal "tendría que fallar"
for nombre in APPLE_TEAM_ID APP_STORE_CONNECT_KEY_ID APP_STORE_CONNECT_ISSUER_ID APP_STORE_CONNECT_API_KEY_P8_BASE64 \
  IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64 GOOGLE_IOS_CLIENT_ID PRODUCTION_SUPABASE_URL PRODUCTION_SUPABASE_ANON_KEY APP_ENV; do
  tiene "$nombre" && ok "nombra $nombre" || mal "no nombra $nombre"
done
tiene "gh variable set APPLE_TEAM_ID --env production" && ok "dice cómo cargar una variable" || mal "no dice cómo cargar una variable"
tiene "gh secret set APP_STORE_CONNECT_API_KEY_P8_BASE64 --env production" && ok "dice cómo cargar un secreto" || mal "no dice cómo cargar un secreto"
tiene "No se compiló ni se firmó nada" && ok "aclara que no firmó nada" || mal "no aclara que no firmó"
tiene "docs/ios-deploy.md" && ok "remite a la guía" || mal "no remite a la guía"
tiene "falta el tag" && ok "pide el tag del release" || mal "no pide el tag"

echo "producción con todo"
correr "${COMPLETO[@]}"
[ "$codigo" -eq 0 ] && ok "pasa" || { mal "tendría que pasar"; echo "$salida"; }
for valor in ABCDE12345 ABC123DEFG 12345678-1234 sb_publishable_prod produccionref 1234567890-abcdefghij; do
  tiene "$valor" && mal "imprime un valor ($valor)" || ok "no imprime $valor"
done

echo "producción desde otra rama, con el proyecto dev o con sufijo"
correr "${COMPLETO[@]}" RAMA=develop
[ "$codigo" -ne 0 ] && tiene "solo se compila desde la rama production" && ok "rechaza otra rama" || mal "no rechaza otra rama"
correr "${COMPLETO[@]}" SUPABASE_URL=https://ohdsavwpasfpapbyutrv.supabase.co
[ "$codigo" -ne 0 ] && tiene "proyecto de desarrollo" && ok "rechaza el Supabase de dev" || mal "no rechaza el Supabase de dev"
correr "${COMPLETO[@]}" SUPABASE_ANON_KEY=sb_publishable_dev
[ "$codigo" -ne 0 ] && tiene "igual a la SUPABASE_ANON_KEY" && ok "rechaza la clave de dev" || mal "no rechaza la clave de dev"
correr "${COMPLETO[@]}" SUPABASE_URL=http://produccionref.supabase.co
[ "$codigo" -ne 0 ] && tiene "https://" && ok "rechaza http" || mal "no rechaza http"
correr "${COMPLETO[@]}" SUFIJO=.staging
[ "$codigo" -ne 0 ] && tiene "sin sufijo" && ok "rechaza el sufijo en producción" || mal "no rechaza el sufijo"
correr "${COMPLETO[@]}" APP_ENV=
[ "$codigo" -ne 0 ] && tiene "APP_ENV" && ok "exige APP_ENV" || mal "no exige APP_ENV"

echo "el tag del release (contrato con production.yml)"
correr "${COMPLETO[@]}" TAG=
[ "$codigo" -ne 0 ] && tiene "falta el tag" && ok "producción sin tag no pasa" || mal "producción sin tag pasa"
for malo in 1.4.0 v1.4 v1.4.0-rc1 production "v1.4.0 extra" "$(printf 'v1.4.0\nmalo=1')"; do
  correr "${COMPLETO[@]}" TAG="$malo"
  [ "$codigo" -ne 0 ] && tiene "de la forma vX.Y.Z" && ok "rechaza el tag mal formado" || mal "acepta un tag mal formado: $(printf '%q' "$malo")"
done
correr "${COMPLETO[@]}" TAG=v1.5.0
[ "$codigo" -ne 0 ] && tiene "no dice esa versión" && ok "rechaza un tag que no coincide con el pubspec" || mal "acepta un tag distinto del pubspec"
correr "${COMPLETO[@]}" SUBIR=false
[ "$codigo" -eq 0 ] && ok "un ensayo (dry_run) con todo cargado pasa" || { mal "el ensayo tendría que pasar"; echo "$salida"; }

echo "formatos"
correr "${COMPLETO[@]}" APPLE_TEAM_ID="Mi Equipo"
[ "$codigo" -ne 0 ] && tiene "10 letras" && ok "rechaza un Team ID mal formado" || mal "acepta un Team ID mal formado"
correr "${COMPLETO[@]}" APP_STORE_CONNECT_ISSUER_ID=no-es-uuid
[ "$codigo" -ne 0 ] && tiene "UUID" && ok "rechaza un Issuer ID mal formado" || mal "acepta un Issuer ID mal formado"
correr "${COMPLETO[@]}" GOOGLE_IOS_CLIENT_ID=com.googleusercontent.apps.1234-abc
[ "$codigo" -ne 0 ] && tiene "ID de cliente de Google" && ok "rechaza el esquema invertido como ID" || mal "acepta el esquema invertido como ID"
correr "${COMPLETO[@]}" GOOGLE_SERVER_CLIENT_ID=
[ "$codigo" -ne 0 ] && tiene "GOOGLE_SERVER_CLIENT_ID" && ok "exige el cliente web con el de iOS" || mal "no exige el cliente web"

echo "staging: la firma es obligatoria; Firebase, Drive y Supabase avisan y siguen"
correr ENTORNO=staging RAMA=staging SUFIJO=.staging APPLE_TEAM_ID=ABCDE12345 APP_STORE_CONNECT_KEY_ID=ABC123DEFG \
  APP_STORE_CONNECT_ISSUER_ID=12345678-1234-1234-1234-123456789abc HAY_API_KEY=true
[ "$codigo" -eq 0 ] && ok "pasa con solo la firma" || { mal "tendría que pasar"; echo "$salida"; }
tiene "::warning" && tiene "IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64" && tiene "GOOGLE_IOS_CLIENT_ID" && ok "avisa lo que falta" || mal "no avisa lo que falta"
correr ENTORNO=staging RAMA=staging
[ "$codigo" -ne 0 ] && tiene "APPLE_TEAM_ID" && ok "sin firma falla" || mal "sin firma tendría que fallar"

echo "entorno inválido"
correr ENTORNO=demo
[ "$codigo" -ne 0 ] && tiene "inválido" && ok "lo rechaza" || mal "lo acepta"

if [ "$malas" -gt 0 ]; then echo "$malas pruebas fallaron"; exit 1; fi
echo "validar_release.sh: todas las pruebas pasan"
