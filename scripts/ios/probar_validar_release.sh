#!/usr/bin/env bash
# Pruebas de scripts/ios/validar_release.sh (#780): sin credenciales no pasa, dice todo lo que falta,
# nunca imprime un valor, y no deja firmar un tag que no pasó por production ni correr staging desde
# cualquier rama. Corre en Linux (lo llama ios-build.yml).
#
# El script mira el repositorio en el que corre y pregunta por el GitHub Release: acá corre dentro de
# un repo de mentira (una rama `production` con el release v1.4.0 y una rama suelta con un tag v9.9.9
# que nunca pasó por production) y con un `gh` de mentira, sin red y sin tocar el repo de verdad.
set -uo pipefail
cd "$(dirname "$0")/../.."
guion="$PWD/scripts/ios/validar_release.sh"
malas=0
ok() { echo "  ✓ $1"; }
mal() { echo "  ✗ $1"; malas=$((malas + 1)); }

base=$(mktemp -d)
trap 'rm -rf "$base"' EXIT
repo="$base/repo"; bin="$base/bin"
mkdir -p "$repo" "$bin"
g() { git -C "$repo" -c user.name=prueba -c user.email=prueba@example.invalid -c commit.gpgsign=false -c tag.gpgsign=false "$@" >/dev/null 2>&1; }
g init -b production || { g init && g checkout -b production; }
# El Firebase de producción está versionado en el repo (ios/config/<entorno>/, #809); el de staging, no (todavía).
mkdir -p "$repo/ios/config/production"; echo plist > "$repo/ios/config/production/GoogleService-Info.plist"
echo uno > "$repo/a"; g add a ios; g commit -m "release 1.4.0"; g tag v1.4.0
g checkout -b suelta
echo dos > "$repo/a"; g commit -am "nunca pasó por production"; g tag v9.9.9
g checkout --detach v1.4.0
# `gh release view <tag> …`: existe si el tag está en GH_RELEASES.
cat > "$bin/gh" <<'GH'
#!/bin/sh
[ "$1" = release ] && [ "$2" = view ] || exit 2
case " ${GH_RELEASES:-} " in *" $3 "*) exit 0 ;; *) exit 1 ;; esac
GH
chmod +x "$bin/gh"

correr() {
  # correr <VAR=valor>...  → deja la salida en $salida y el código en $codigo
  salida=$(cd "$repo" && env -i PATH="$bin:$PATH" HOME="$base" "$@" bash "$guion" 2>&1); codigo=$?
}
en() { g checkout --detach "$1"; }  # deja el repo de mentira en ese tag, como el checkout del workflow
# Sin tubería: con `printf … | grep -q` y pipefail, grep corta al primer acierto y el pipeline puede
# dar error aunque el texto esté.
tiene() { case "$salida" in *"$1"*) return 0 ;; *) return 1 ;; esac; }

COMPLETO=(
  ENTORNO=production RAMA=production SUBIR=true TAG=v1.4.0 VERSION_PUBSPEC=1.4.0
  REF_PRODUCCION=production GH_RELEASES=v1.4.0
  APPLE_TEAM_ID=ABCDE12345 APP_STORE_CONNECT_KEY_ID=ABC123DEFG
  APP_STORE_CONNECT_ISSUER_ID=12345678-1234-1234-1234-123456789abc
  HAY_API_KEY=true
  GOOGLE_IOS_CLIENT_ID=1234567890-abcdefghij.apps.googleusercontent.com
  GOOGLE_SERVER_CLIENT_ID=1234567890-web.apps.googleusercontent.com
  APP_ENV=production SUPABASE_URL=https://produccionref.supabase.co SUPABASE_ANON_KEY=sb_publishable_prod
  SUPABASE_REF_DEFECTO=ohdsavwpasfpapbyutrv SUPABASE_ANON_KEY_DEV=sb_publishable_dev SUFIJO=
)

echo "producción sin nada cargado"
correr ENTORNO=production RAMA=production
[ "$codigo" -ne 0 ] && ok "falla" || mal "tendría que fallar"
for nombre in APPLE_TEAM_ID APP_STORE_CONNECT_KEY_ID APP_STORE_CONNECT_ISSUER_ID APP_STORE_CONNECT_API_KEY_P8_BASE64 \
  GOOGLE_IOS_CLIENT_ID PRODUCTION_SUPABASE_URL PRODUCTION_SUPABASE_ANON_KEY APP_ENV; do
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
echo "el Firebase de iOS sale del repo: sin el plist versionado producción no sale, y no pide ningún secreto"
plist="$repo/ios/config/production/GoogleService-Info.plist"; mv "$plist" "$plist.fuera"
correr "${COMPLETO[@]}"
[ "$codigo" -ne 0 ] && tiene "falta ios/config/production/GoogleService-Info.plist" && ok "sin el plist versionado falla y dice cuál" || mal "pasa sin el plist"
tiene "IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64" && mal "sigue pidiendo el secreto viejo" || ok "no menciona el secreto viejo"
mv "$plist.fuera" "$plist"
correr "${COMPLETO[@]}" HAY_FIREBASE=false
[ "$codigo" -eq 0 ] && ok "el secreto viejo, falso o ausente, ya no importa" || { mal "sigue dependiendo del secreto"; echo "$salida"; }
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

echo "el tag tiene que haber pasado por production y tener su Release (como production.yml)"
# El caso de la revisión: un tag vX.Y.Z bien formado, con el pubspec en esa versión, empujado sobre
# un commit de otra rama, y lanzado a mano desde production sin tildar el ensayo.
en v9.9.9
correr "${COMPLETO[@]}" TAG=v9.9.9 VERSION_PUBSPEC=9.9.9 GH_RELEASES="v1.4.0 v9.9.9"
[ "$codigo" -ne 0 ] && tiene "v9.9.9 no está en la rama production" && ok "rechaza un tag que no pasó por production" || { mal "firma un tag que no pasó por production"; echo "$salida"; }
correr "${COMPLETO[@]}" TAG=v9.9.9 VERSION_PUBSPEC=9.9.9 GH_RELEASES="v1.4.0 v9.9.9" SUBIR=false
[ "$codigo" -ne 0 ] && tiene "no está en la rama production" && ok "ni siquiera como ensayo (también firma)" || mal "lo deja pasar como ensayo"
en v1.4.0
correr "${COMPLETO[@]}" GH_RELEASES=
[ "$codigo" -ne 0 ] && tiene "no existe el GitHub Release v1.4.0" && ok "sin el Release no se sube" || { mal "sube sin Release"; echo "$salida"; }
correr "${COMPLETO[@]}" GH_RELEASES= SUBIR=false
[ "$codigo" -eq 0 ] && ok "un ensayo no pide el Release" || { mal "el ensayo pide el Release"; echo "$salida"; }
correr "${COMPLETO[@]}" REF_PRODUCCION=origin/production
[ "$codigo" -ne 0 ] && tiene "toda la historia" && ok "sin la rama production a la vista (checkout superficial) no pasa" || { mal "pasa sin poder comprobarlo"; echo "$salida"; }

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
tiene "::warning" && tiene "ios/config/staging/GoogleService-Info.plist" && tiene "GOOGLE_IOS_CLIENT_ID" && ok "avisa lo que falta" || mal "no avisa lo que falta"
correr ENTORNO=staging RAMA=staging
[ "$codigo" -ne 0 ] && tiene "APPLE_TEAM_ID" && ok "sin firma falla" || mal "sin firma tendría que fallar"

echo "staging: solo desde staging o develop, y sin tag (la credencial de firma no corre código de cualquier rama)"
FIRMA_STAGING=(SUFIJO=.staging APPLE_TEAM_ID=ABCDE12345 APP_STORE_CONNECT_KEY_ID=ABC123DEFG
  APP_STORE_CONNECT_ISSUER_ID=12345678-1234-1234-1234-123456789abc HAY_API_KEY=true)
correr ENTORNO=staging RAMA=develop "${FIRMA_STAGING[@]}"
[ "$codigo" -eq 0 ] && ok "desde develop pasa" || { mal "desde develop tendría que pasar"; echo "$salida"; }
for rama in feature/780-ios-deploy production main ""; do
  correr ENTORNO=staging RAMA="$rama" "${FIRMA_STAGING[@]}"
  [ "$codigo" -ne 0 ] && tiene "solo se compila desde las ramas staging o develop" && ok "rechaza la rama «${rama}»" || { mal "acepta staging desde «${rama}»"; echo "$salida"; }
done
correr ENTORNO=staging RAMA=staging TAG=v9.9.9 "${FIRMA_STAGING[@]}"
[ "$codigo" -ne 0 ] && tiene "no un tag" && ok "rechaza un tag en staging" || { mal "acepta un tag en staging"; echo "$salida"; }

echo "entorno inválido"
correr ENTORNO=demo
[ "$codigo" -ne 0 ] && tiene "inválido" && ok "lo rechaza" || mal "lo acepta"

if [ "$malas" -gt 0 ]; then echo "$malas pruebas fallaron"; exit 1; fi
echo "validar_release.sh: todas las pruebas pasan"
