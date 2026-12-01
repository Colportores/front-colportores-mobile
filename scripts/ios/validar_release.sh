#!/usr/bin/env bash
# Valida que el environment tenga todo lo que hace falta para firmar y subir la app de iOS (#780).
# Lo corre ios-release.yml ANTES de compilar o firmar nada: si falta algo, lista todo lo que falta
# (qué es, dónde se carga y con qué comando) y corta. Nunca imprime un valor.
#
# No lee secretos de firma: el workflow le pasa «true/false» por cada secreto (HAY_…) y las
# variables, que no son secretas. Sí mira el repositorio en el que corre (git) y, para subir,
# pregunta por el GitHub Release con `gh` (GH_TOKEN de solo lectura y GH_REPO). Se prueba en Linux
# con scripts/ios/probar_validar_release.sh, con un repo de mentira y un `gh` de mentira.
#
# Entradas (variables de entorno; el Firebase de iOS no es una: se busca ios/config/<entorno>/GoogleService-Info.plist en el repo):
#   ENTORNO                         staging | production
#   RAMA                            la rama desde la que se corre (github.ref_name)
#   SUBIR                           true = además de firmar, sube a App Store Connect (TestFlight)
#   TAG                             release a compilar (vX.Y.Z). Obligatorio en producción: lo pasa
#                                   production.yml (docs/releases.md § Contrato con iOS)
#   VERSION_PUBSPEC                 la versión del pubspec del commit que se compila
#   REF_PRODUCCION                  la rama por la que tiene que haber pasado el tag (por defecto
#                                   origin/production; el checkout tiene que traer toda la historia)
#   APPLE_TEAM_ID                   variable: Team ID de la cuenta de Apple Developer (10 caracteres)
#   APP_STORE_CONNECT_KEY_ID        variable: Key ID de la API key de App Store Connect
#   APP_STORE_CONNECT_ISSUER_ID     variable: Issuer ID (UUID) de esa API key
#   HAY_API_KEY                     secreto APP_STORE_CONNECT_API_KEY_P8_BASE64 (el .p8 en base64)
#   GOOGLE_IOS_CLIENT_ID            variable: cliente OAuth de iOS (respaldo en Drive)
#   GOOGLE_SERVER_CLIENT_ID         variable: cliente OAuth web (ya existe para Android)
#   APP_ENV, SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_REF_DEV, SUPABASE_ANON_KEY_DEV
#                                   como en android-build.yml: producción lee PRODUCTION_SUPABASE_*
#                                   (el workflow ya le pasa acá las que correspondan al entorno)
#   SUFIJO                          sufijo del bundle id que se va a compilar ("" en producción)
set -uo pipefail

entorno="${ENTORNO:-}"
fallas=0
falla() { echo "::error title=iOS ${entorno}::$1"; fallas=$((fallas + 1)); }
aviso() { echo "::warning title=iOS ${entorno}::$1"; }
donde="Settings → Environments → ${entorno}"
var() { echo "se carga en ${donde} → Variables, o con: gh variable set $1 --env ${entorno} --body <valor>"; }
sec() { echo "se carga en ${donde} → Secrets, o con: gh secret set $1 --env ${entorno} < archivo"; }

case "$entorno" in
  staging|production) ;;
  *) echo "::error title=iOS::entorno «${entorno}» inválido: staging o production."; exit 1 ;;
esac

# --- Desde dónde -------------------------------------------------------------------------------
# Los dos entornos traen credenciales de firma: lo que se compila con ellas corre código del repo
# (Podfile, hooks de build, fases de Xcode), así que no puede ser el de una rama cualquiera.
if [ "$entorno" = production ] && [ "${RAMA:-}" != production ]; then
  falla "producción solo se compila desde la rama production (se pidió desde «${RAMA:-?}»)."
fi
if [ "$entorno" = staging ]; then
  case "${RAMA:-}" in
    staging|develop) ;;
    *) falla "staging solo se compila desde las ramas staging o develop (se pidió desde «${RAMA:-?}»): el entorno trae la credencial de firma y el build corre el código de la rama." ;;
  esac
fi

# --- Qué se compila: el tag del release ------------------------------------------------------------
# `[[ =~ ]]` mira el texto entero: con grep, un tag seguido de un salto de línea y algo más pasaría.
tag="${TAG:-}"
if [ -n "$tag" ]; then
  if ! [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    falla "el tag tiene que ser un release de la forma vX.Y.Z (por ejemplo v1.4.0)."
  elif [ -n "${VERSION_PUBSPEC:-}" ] && [ "${tag#v}" != "$VERSION_PUBSPEC" ]; then
    falla "el pubspec del tag ${tag} no dice esa versión: ese tag no es un release armado por release-please."
  fi
elif [ "$entorno" = production ]; then
  falla "producción se compila desde un release: falta el tag (vX.Y.Z). Lo pasa production.yml al publicar; a mano, elegirlo en «Run workflow»."
fi
# Staging compila la rama desde la que se corre: con un tag se compilaría otro commit, que no tiene
# por qué estar en staging ni en develop.
if [ "$entorno" = staging ] && [ -n "$tag" ]; then
  falla "staging compila la rama (staging o develop), no un tag: dejar «tag» vacío. Los releases son de producción."
fi

# --- El tag pasó por production (igual que production.yml) -------------------------------------
# La forma del tag y el pubspec no alcanzan: cualquiera con permiso de escritura puede empujar un tag
# vX.Y.Z sobre un commit de otra rama. Solo se firma y se sube lo que está en la rama production y,
# si se va a subir, lo que tiene su GitHub Release (lo crea release-please al mergear el Release PR).
if [ "$entorno" = production ] && [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  ref="${REF_PRODUCCION:-origin/production}"
  if ! git rev-parse --verify --quiet "${ref}^{commit}" >/dev/null 2>&1; then
    falla "no se pudo leer la rama production (${ref}) en este checkout: tiene que traer toda la historia (fetch-depth: 0). Sin eso no se puede comprobar que ${tag} pasó por production."
  elif ! git merge-base --is-ancestor HEAD "$ref" 2>/dev/null; then
    falla "${tag} no está en la rama production: solo se firma y se sube lo que pasó por production."
  fi
  if [ "${SUBIR:-false}" = true ]; then
    gh release view "$tag" --json tagName >/dev/null 2>&1 \
      || falla "no existe el GitHub Release ${tag}: se crea al mergear el Release PR (o, a mano, gh release create ${tag} --verify-tag --notes-from-tag). Sin el Release no se sube a TestFlight; un ensayo (dry_run) no lo pide."
  fi
fi

# --- Cuenta de Apple y firma -------------------------------------------------------------------
if [ -z "${APPLE_TEAM_ID:-}" ]; then
  falla "falta la variable APPLE_TEAM_ID (Team ID de la cuenta de Apple Developer: developer.apple.com → Membership): $(var APPLE_TEAM_ID)"
elif ! [[ "$APPLE_TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]; then
  falla "APPLE_TEAM_ID tiene que ser el Team ID de 10 letras mayúsculas y números (no el nombre del equipo ni el Apple ID)."
fi
if [ -z "${APP_STORE_CONNECT_KEY_ID:-}" ]; then
  falla "falta la variable APP_STORE_CONNECT_KEY_ID (Key ID de la API key: App Store Connect → Usuarios y acceso → Integraciones → App Store Connect API): $(var APP_STORE_CONNECT_KEY_ID)"
elif ! [[ "$APP_STORE_CONNECT_KEY_ID" =~ ^[A-Z0-9]{8,12}$ ]]; then
  falla "APP_STORE_CONNECT_KEY_ID no tiene la forma de un Key ID (unas 10 letras mayúsculas y números)."
fi
if [ -z "${APP_STORE_CONNECT_ISSUER_ID:-}" ]; then
  falla "falta la variable APP_STORE_CONNECT_ISSUER_ID (Issuer ID, arriba de la lista de claves en la misma pantalla): $(var APP_STORE_CONNECT_ISSUER_ID)"
elif ! [[ "$APP_STORE_CONNECT_ISSUER_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
  falla "APP_STORE_CONNECT_ISSUER_ID tiene que ser el UUID del emisor (xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx)."
fi
if [ "${HAY_API_KEY:-false}" != true ]; then
  falla "falta el secreto APP_STORE_CONNECT_API_KEY_P8_BASE64 (el archivo AuthKey_<KEY_ID>.p8 en base64: base64 -i AuthKey_XXXX.p8 | tr -d '\\n'): $(sec APP_STORE_CONNECT_API_KEY_P8_BASE64). Sin ella no se firma ni se sube nada."
fi

# --- Firebase (push) ---------------------------------------------------------------------------
# El plist de cada entorno está versionado en el repo (ios/config/<entorno>/, #809): no es un secreto.
plist_firebase="ios/config/${entorno}/GoogleService-Info.plist"
if [ ! -f "$plist_firebase" ]; then
  mensaje="falta ${plist_firebase} en el repo (el GoogleService-Info.plist de la app de iOS «com.colportores.mobile${SUFIJO:-}» del proyecto de Firebase; lo genera FlutterFire y se commitea, docs/firebase.md). Sin él la app sale sin push remotas"
  if [ "$entorno" = production ]; then falla "${mensaje}, y producción no puede salir así."; else aviso "${mensaje}."; fi
fi

# --- Google (respaldo en Drive) ----------------------------------------------------------------
if [ -z "${GOOGLE_IOS_CLIENT_ID:-}" ]; then
  mensaje="falta la variable GOOGLE_IOS_CLIENT_ID (cliente OAuth de tipo iOS del proyecto de Google Cloud, para el bundle id «com.colportores.mobile${SUFIJO:-}»; docs/google-drive-oauth.md paso 5): $(var GOOGLE_IOS_CLIENT_ID). Sin ella el respaldo en Drive no se puede conectar en iOS"
  if [ "$entorno" = production ]; then falla "${mensaje}, y producción no puede salir así."; else aviso "${mensaje}."; fi
elif ! [[ "$GOOGLE_IOS_CLIENT_ID" =~ ^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$ ]]; then
  falla "GOOGLE_IOS_CLIENT_ID tiene que ser un ID de cliente de Google (<número>-<letras>.apps.googleusercontent.com)."
fi
if [ -n "${GOOGLE_IOS_CLIENT_ID:-}" ] && [ -z "${GOOGLE_SERVER_CLIENT_ID:-}" ]; then
  mensaje="está GOOGLE_IOS_CLIENT_ID pero falta GOOGLE_SERVER_CLIENT_ID (cliente web): sin él la app no ofrece conectar Drive"
  if [ "$entorno" = production ]; then falla "${mensaje}."; else aviso "${mensaje}."; fi
fi

# --- Supabase: las mismas reglas que android-build.yml ------------------------------------------
if [ "$entorno" = production ]; then
  url_nombre=PRODUCTION_SUPABASE_URL; key_nombre=PRODUCTION_SUPABASE_ANON_KEY
else
  url_nombre=SUPABASE_URL; key_nombre=SUPABASE_ANON_KEY
fi
for par in "${url_nombre}:${SUPABASE_URL:-}" "${key_nombre}:${SUPABASE_ANON_KEY:-}"; do
  if [ -z "${par#*:}" ]; then
    mensaje="falta la variable ${par%%:*} en el environment «${entorno}»: $(var "${par%%:*}")"
    if [ "$entorno" = production ]; then falla "${mensaje}."; else aviso "${mensaje}. Se compila sin conexión a Supabase."; fi
  fi
done
case "${SUPABASE_URL:-}" in ""|https://*) ;; *) falla "${url_nombre} tiene que empezar con https:// (iOS bloquea http)." ;; esac
if [ "$entorno" = production ]; then
  [ "${APP_ENV:-}" = production ] || falla "la variable APP_ENV del environment production tiene que valer «production»: sin ella se compilaría con las variables de dev del repo (gh variable set APP_ENV --env production --body production)."
  for ref in "${SUPABASE_REF_DEFECTO:-}" "${SUPABASE_REF_DEV:-}"; do
    [ -n "$ref" ] || continue
    case "${SUPABASE_URL:-}" in *"$ref"*) falla "${url_nombre} apunta a un proyecto de desarrollo: producción necesita su propio proyecto Supabase." ;; esac
  done
  if [ -n "${SUPABASE_ANON_KEY_DEV:-}" ] && [ "${SUPABASE_ANON_KEY:-}" = "$SUPABASE_ANON_KEY_DEV" ]; then
    falla "${key_nombre} es igual a la SUPABASE_ANON_KEY de nivel repositorio (proyecto dev): producción necesita la clave de su propio proyecto."
  fi
  [ -z "${SUFIJO:-}" ] || falla "producción se compila sin sufijo en el bundle id (com.colportores.mobile); el sufijo es de staging."
fi

if [ "$fallas" -gt 0 ]; then
  echo "::error title=iOS ${entorno}::faltan ${fallas} datos para firmar la app de iOS. No se compiló ni se firmó nada. La lista completa, con cómo conseguir cada uno, está en docs/ios-deploy.md."
  exit 1
fi
echo "Configuración de iOS para «${entorno}»: completa."
