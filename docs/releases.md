# Releases, versionado y despliegue de producción

La app se publica **solo** desde un GitHub Release `vX.Y.Z`. La versión la calcula
[release-please](https://github.com/googleapis/release-please) desde los commits (SemVer) y el Release dispara el
despliegue: Google Play (Android) y TestFlight (iOS, cuando exista `ios-release.yml`, #780). Todo vive en
`.github/workflows/production.yml`; las variables y los secretos, en el environment `production` de GitHub.

```
feature/* ──squash──▶ develop ──(staging: solo evaluadores)
                         │
                         └──merge commit──▶ production ──▶ release-please abre/actualiza el «Release PR»
                                                │
                       Cristian mergea el Release PR
                                                │
                                                ▼
                          tag vX.Y.Z + GitHub Release (notas desde los commits)
                                                │  (misma corrida de production.yml)
                    ┌───────────────┬───────────┴───────────┬────────────────────┐
                 android          play                  release                ios
              AAB + APK      AAB → Google Play     AAB, APK y SHA256SUMS   ios-release.yml
              firmados       (PLAY_TRACK, draft)   al GitHub Release       → TestFlight (#780)
```

## Cómo se versiona

- **SemVer** `MAJOR.MINOR.PATCH`, en `version:` del `pubspec.yaml`. Lo escribe release-please en el Release PR; nadie
  lo toca a mano. La `0.1.0` (08/12/2026) y la `0.1.1` (09/12/2026, #879) se publicaron a mano (tag `vX.Y.Z` + Release;
  la `0.1.0` con Production y `dry_run=false`) para subir las primeras versiones a Play, así que
  `.release-please-manifest.json` declara la última como línea base (`{".": "0.1.1"}`): release-please cuenta los commits
  **desde el Release `v0.1.1`** y propone la versión siguiente. Con el manifiesto vacío (`{}`) proponía otra vez `0.1.0`
  (`initial-version`) con toda la historia, y al mergear ese Release PR chocaba con el tag y el Release que ya existen.
  release-please busca entre los Releases el que coincide **exactamente** con la versión del manifiesto (17.6.0,
  `manifest.js`): si el manifiesto queda atrás de la última versión publicada, toma el Release viejo como base,
  repite en el CHANGELOG lo que ya salió y propone un número equivocado. **Cada vez que se publique a mano un
  Release, hay que subir el manifiesto a esa versión** (los Release PR de release-please lo hacen solos).
- El **número de build** no sale del pubspec (el `+N` de ahí lo incrementa release-please y la CI lo ignora): es
  `VERSION_CODE_BASE` (variable del repositorio, por defecto **100**) **+ el número de corrida de `production.yml`**,
  monotónico, y es el mismo para las dos plataformas:
  Android `versionCode` = iOS `CFBundleVersion` = `VERSION_CODE_BASE + github.run_number`. La base existe porque la
  primera versión (1.0.0, `versionCode` **1**) se subió a mano a Play en prueba interna: el de CI tiene que ser siempre
  mayor (con la base por defecto, la primera corrida da 101). Volver a desplegar un tag (corrida manual) usa un
  número nuevo, así que Play nunca recibe un `versionCode` repetido. El cálculo y su validación (entero positivo,
  máximo 2100000000 de Play, mensaje que dice qué corregir) están en `scripts/version_code.sh`, con su prueba en
  `scripts/test_version_code.sh` (corre en el job `estatico` del CI). El job `android` además exige que el número
  supere la base que ve su environment, para detectar una variable distinta en el repo y en `production`.
  **iOS comparte este número** (lo recibe como `numero-build`); `ios-release.yml` (#780) no se tocó: si ahí se quiere
  un contador propio, es una decisión pendiente de #780, no de este cálculo. Staging usa su propio contador (`staging.yml`) y
  otro `applicationId` (`.staging`), así que no se pisan.
- La app muestra `APP_VERSION` = `X.Y.Z+N-production` (`lib/plataforma/identidad_instalacion.dart`).

### Qué sube cada commit

Los PR se mergean a develop con **squash**: el título del PR es el commit que cuenta. El check **«Título del PR»**
(`.github/workflows/titulo-pr.yml`) exige [Conventional Commits](https://www.conventionalcommits.org/es/v1.0.0/).

| Commit | Sube | Aparece en las notas como |
|---|---|---|
| `feat(alcance): …` | minor (0.**2**.0) | **Novedades** |
| `fix(alcance): …` | patch (0.1.**1**) | **Correcciones** |
| `perf(alcance): …` | patch | **Rendimiento** |
| `revert: …` | patch | **Reversiones** |
| `feat!: …`, `fix!: …` o pie `BREAKING CHANGE: …` | major (**1**.0.0, también desde 0.x) | **⚠ BREAKING CHANGES** (título fijo de release-please) |
| `chore`, `docs`, `ci`, `test`, `refactor`, `build`, `style` | nada | no aparecen. Si un release solo tiene estos, no hay release |

- Sin `bump-minor-pre-major`: con la configuración por defecto de release-please un cambio incompatible pasa a `1.0.0`
  aunque estemos en `0.x`. Para forzar una versión (por ejemplo el `1.0.0` de la salida pública) se agrega al cuerpo de
  un commit el pie `Release-As: 1.0.0`.
- Cómo se ve: el commit `feat(mapa): nota del depto que queda en el teléfono (vista 11, HU-UBI-007, #290) (#776)` queda en
  `CHANGELOG.md` y en las notas del Release así:

  ```markdown
  ## [0.2.0](https://github.com/Colportores/front-colportores-mobile/compare/v0.1.0...v0.2.0) (2026-12-03)

  ### Novedades

  * **mapa:** nota del depto que queda en el teléfono (vista 11, HU-UBI-007, [#290](…)) ([#776](…)) ([4f1c2ab](…))
  ```

- **Lotes de integración** (un PR que junta varios): con squash, el lote es un solo commit y se pierden las entradas de
  cada PR. El título del lote tiene que ser Conventional (`chore: lote de integración 2 (#762, #764)` pasa el check) y el
  cuerpo del PR lleva las entradas reales para release-please:

  ```
  BEGIN_COMMIT_OVERRIDE
  feat(mapa): … (#762)

  fix(sync): … (#764)
  END_COMMIT_OVERRIDE
  ```

## Cómo se corta un release, paso a paso

1. **Promover develop a production**: PR `develop → production`, mergeado con **«Create a merge commit»** (no squash:
   con squash release-please vería un solo commit y el CHANGELOG quedaría con una línea). El ruleset de production lo
   permite (merge o squash, con una aprobación).
2. El push a production corre `production.yml` → job **Release PR / GitHub Release**: release-please abre (o actualiza)
   el PR `chore(production): release X.Y.Z` desde la rama `release-please--branches--production--components--colportores_mobile`, con el CHANGELOG y el
   pubspec. Ese push **no despliega nada** (el job «Qué se despliega» lo avisa).
3. **Revisar el Release PR**: la versión propuesta y las notas. Si algo no va, se corrige el commit en develop (o se usa
   `Release-As`) y se vuelve a promover; release-please reescribe el PR. El PR lo crea el `GITHUB_TOKEN`, así que **no
   corre el CI** (el código ya pasó el CI en develop y en el push a production).
4. **Mergear el Release PR** (squash o merge, da igual). En ese push, release-please crea el tag `vX.Y.Z` y el GitHub
   Release, y la misma corrida despliega:
   - **android** (environment production → espera la aprobación de Cristian): valida variables y secretos, compila el
     AAB y el APK firmados con la clave de subida, desde el tag.
   - **play** (otra aprobación): sube el AAB a la pista `PLAY_TRACK` (hoy `internal`) con estado `PLAY_RELEASE_STATUS`
     (hoy `draft`: queda en borrador en Play Console, hay que confirmarlo ahí).
   - **release**: adjunta `colportores-X.Y.Z-buildN.aab`, `…apk` y `SHA256SUMS.txt` al Release y agrega al pie de las
     notas el `versionCode`.
   - **ios**: si el tag trae `.github/workflows/ios-release.yml`, lo lanza con el mismo tag y número de build. Si no,
     deja un aviso y sigue.
5. **Volver a develop**: PR `production → develop` (squash, título `chore: traer la versión X.Y.Z de production`)
   para que develop tenga el `CHANGELOG.md`, el pubspec y `.release-please-manifest.json` nuevos. Sin esto, la próxima
   promoción choca en esos archivos.

### Ensayo (dry run) y redespliegue

`Actions → Production → Run workflow` desde la rama **production** (el environment no acepta otra), o
`gh workflow run production.yml --ref production -f tag=vX.Y.Z -f dry_run=true`:

- `dry_run: true` (por defecto): valida el tag (forma, que esté en production, que el pubspec diga esa versión) y las
  variables, compila y firma el AAB y el APK y los deja como artefacto `colportores-production` (30 días). No sube a
  Play, no toca el Release y lanza iOS también en ensayo.
- `dry_run: false`: redespliega un tag ya publicado (por ejemplo si Play falló), con un número de build nuevo.
- `ios: false`: solo Android.

**Primera subida a Play**: una app nueva no se puede crear por API; la primera versión se sube a mano en Play Console.
Usá el AAB del ensayo de `v0.1.0`: ya sale firmado con la clave de subida y con un `versionCode` de este contador, así
que el siguiente release automático lo supera.

Lo que se prueba sin tocar producción (hecho en el PR que trajo esto): `actionlint` de los workflows y
`release-please release-pr --dry-run` (release-please 17.6.0, el de la acción v5.0.0) contra la rama del PR, que tiene
toda la historia de develop: propone `chore(<rama>): release 0.1.0` con 371 commits, las notas en las secciones de
arriba e ignora los pre-releases `staging-<n>` y los commits que no son Conventional («Lote de integración …»).

```
docker run --rm -e GH_TOKEN node:22-bookworm sh -c 'cd /tmp && npm i -s release-please@17.6.0 && \
  npx release-please release-pr --dry-run --token="$GH_TOKEN" --repo-url=Colportores/front-colportores-mobile \
  --target-branch=<rama> --config-file=release-please-config.json --manifest-file=.release-please-manifest.json'
```

## Hotfix y rollback

- **Hotfix**: rama `hotfix/<descripcion>` desde `production`, commit `fix(...): …`, PR a `production` (merge commit).
  release-please propone `X.Y.(Z+1)`; se mergea el Release PR como siempre. Después, PR `production → develop` para
  que el arreglo no se pierda en la próxima promoción.
- **Rollback**: Play y App Store no aceptan bajar de versión. Se vuelve atrás **hacia adelante**:
  `revert: …` del commit malo (hotfix como arriba), que sale como patch nuevo. Mientras tanto, en Play Console se puede
  detener el lanzamiento o volver a promover a la pista el AAB anterior (sigue en «Biblioteca de apps» y adjunto al
  Release anterior); en TestFlight, expirar el build.
- **No** se borra un tag ni un Release publicados: release-please los usa para calcular la próxima versión.

## Variables y secretos (environment `production`)

Solo nombres; los valores los carga Cristian (Settings → Environments → production, o
`gh variable set NOMBRE --env production` / `gh secret set NOMBRE --env production`). Si falta uno obligatorio, el job
falla al empezar con un mensaje que dice cuál y cómo cargarlo; nunca imprime valores. Detalle y ejemplos:
`docs/ci-variables.md`. Estado al 30/11/2026 (`gh api repos/Colportores/front-colportores-mobile/environments/production/variables` y `…/secrets`, solo nombres).

| Nombre | Tipo | Workflow / job | Para qué | Quién | ¿Cargada? |
|---|---|---|---|---|---|
| `VERSION_CODE_BASE` | variable **de repositorio** | production → plan (y android la verifica) | Piso del número de build: `versionCode = VERSION_CODE_BASE + github.run_number`. Opcional, entero positivo, por defecto 100 (el `versionCode` 1 de la primera versión manual ya se usó en Play). Si se cambia, subirla, nunca bajarla; si se carga también en el environment, tiene que valer lo mismo. `gh variable set VERSION_CODE_BASE --body 100` | Cristian | no (opcional) |
| `APP_ENV` | variable | production → android | Marca de environment configurado; vale `production` | Cristian | sí |
| `PRODUCTION_SUPABASE_URL` | variable | production → android | Proyecto Supabase de producción (`tiybkoltyxqzjoxmkqtt`); falla si es el de dev | Cristian | sí |
| `PRODUCTION_SUPABASE_ANON_KEY` | variable | production → android | Clave pública del proyecto de producción | Cristian | sí |
| `GOOGLE_SERVER_CLIENT_ID` | variable | production → android | Cliente OAuth web del respaldo en Drive (`colportores-66b3b`) | Cristian | sí |
| `SOPORTE_WHATSAPP`, `SOPORTE_WHATSAPP_VISIBLE`, `LOG_LEVEL` | variable | production → android | Opcionales (si faltan, el default del código) | Cristian | no (opcionales) |
| `SUPABASE_REF_DEV` | variable | production → android | Opcional: otro ref que producción no puede usar | Cristian | no (opcional) |
| `ANDROID_KEYSTORE_BASE64` | secreto | production → android | Clave de subida `.jks` en base64 | Cristian | sí |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | secreto | production → android | Contraseñas y alias de la clave de subida | Cristian | sí |
| `PLAY_PACKAGE_NAME` | variable | production → play | `applicationId` (`com.colportores.mobile`, #799); el job play falla si es otro | Cristian | sí |
| `PLAY_TRACK` | variable | production → play | Pista: `internal` → `alpha` (prueba cerrada) → `production` (decisión del 30/11 en #781) | Cristian | sí |
| `PLAY_RELEASE_STATUS` | variable | production → play | `draft` o `completed` | Cristian | sí |
| `PLAY_SERVICE_ACCOUNT_JSON` | secreto | production → play | Cuenta de servicio de Play con permiso de publicar | Cristian | sí |
| `FIREBASE_ANDROID_APP_ID` | variable | production → android (y staging) | App ID de Firebase de la app Android del entorno. `android-build.yml` verifica que el cliente del `applicationId` en `google-services.json` sea esa app (#799). La de staging se actualiza a la app de `com.colportores.mobile.staging` cuando la migración llegue a la rama `staging` (hasta entonces el build de staging solo avisa) | Cristian | sí |
| iOS: los define `ios-release.yml` (#780) | variable / secreto | ios-release (TestFlight) | Team ID, API key de App Store Connect, firma, `GoogleService-Info.plist` | Cristian | ver `docs/ios-deploy.md` de #780 |

Además, aunque no es un secreto: **`android/app/google-services.json` tiene que traer la app de producción**
(`com.colportores.mobile`) junto con la de staging, las dos del proyecto Firebase `colportores-66b3b` (#799,
[`firebase.md`](firebase.md)). Con `exigir-entorno`, el job android falla si el archivo no tiene la app o si su cliente
no es la app de `FIREBASE_ANDROID_APP_ID`. No tiene claves privadas: los `api_key` y los `client_id` son públicos.

### Contrato con iOS (#780)

`production.yml` lanza, por `workflow_dispatch` sobre la rama `production`:

```
gh workflow run ios-release.yml --ref production -f tag=vX.Y.Z -f numero-build=N -f dry_run=false
```

`ios-release.yml` tiene que declarar esas tres entradas (`tag`: string `vX.Y.Z`; `numero-build`: string, el
`CFBundleVersion`; `dry_run`: boolean), compilar **el tag** (`actions/checkout` con `ref: inputs.tag`), tomar la versión
del pubspec y usar el environment `production`. Con `dry_run: true` compila y firma sin subir a TestFlight. Se lanza
por `workflow_dispatch` (y no por `on: release`) porque un Release creado con el `GITHUB_TOKEN` no dispara workflows y
el environment `production` solo acepta la rama `production`.

## Configuración del repo que hace falta (Cristian)

- **Settings → Actions → General → «Allow GitHub Actions to create and approve pull requests»**: hoy está apagado y
  release-please no puede abrir el Release PR (el job falla con «GitHub Actions is not permitted to create or approve
  pull requests»).
- **Ruleset «nomenclatura de ramas»**: la rama del Release PR es `release-please--branches--production--components--colportores_mobile` y no cumple
  `tipo/descripcion`; hay que excluir `refs/heads/release-please--*` (o dar bypass a GitHub Actions). Si no, el job falla
  al crear la rama.
- Environment `production`: ya tiene revisor requerido (Cristian) y solo la rama `production`. Cada job que lo usa
  (android y play) espera su aprobación.
- Opcional: marcar «título Conventional Commits» como check requerido en el ruleset de develop.
