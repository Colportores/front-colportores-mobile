# Entradas de los generadores de la marca (#795)

Estas imágenes son la entrada de `flutter_launcher_icons` (`flutter_launcher_icons.yaml`) y de
`flutter_native_splash` (`flutter_native_splash.yaml`). No se usan en la app: lo que la app muestra
está en `assets/marca/`.

Origen: `docs-organizacion/disenio-vistas/marca/` (paquete del logo 02g, 30/11/2026, manual de marca
en `manual-de-marca.md`). Para actualizarlas se copian de ahí y se regenera (README, «Marca, ícono y
pantalla de arranque»).

| Archivo | De dónde sale | Para qué |
|---|---|---|
| `icono-app-1024.png` | `icono-app-1024.png` | ícono maestro, 1024 × 1024, sin canal alfa |
| `android-primer-plano.png` | `android/res/mipmap-xxxhdpi/ic_launcher_foreground.png` | primer plano del ícono adaptativo (108 dp a 4x) |
| `android-monocromo.png` | `android/res/mipmap-xxxhdpi/ic_launcher_monochrome.png` | capa monocroma del ícono temático (Android 13) |
| `splash-simbolo-claro.png` | `png/simbolo-claro-512.png` | símbolo de la pantalla de arranque, sobre crema `#FAFAF7` |
| `splash-simbolo-oscuro.png` | `png/simbolo-oscuro-512.png` | símbolo de la pantalla de arranque, sobre `#0E1A2B` |
| `icono-app-staging-1024.png` | `dibujar_staging.py` (a partir de `icono-app-1024.png`) | ícono de **staging**: el mismo con un engranaje dorado en el cuadrante inferior izquierdo (#827) |
| `android-primer-plano-staging.png`, `android-monocromo-staging.png` | `dibujar_staging.py` (a partir de las dos capas de arriba) | capas adaptativas de staging; el conjunto pin + engranaje se reduce un 17 % para entrar en el círculo seguro de 66 dp |
| `flutter_launcher_icons-staging.yaml` | a mano | configuración del sabor `staging` de `flutter_launcher_icons` (`scripts/marca/regenerar.sh` la copia a la raíz mientras corre) |
| `splash-android12-claro.png`, `splash-android12-oscuro.png` | `png/simbolo-*-1024.png`, recortado a su caja y reescalado | Android 12 o más recorta el ícono en un círculo de 192 dp: el símbolo entero cabe en 768 px de diámetro sobre un lienzo de 1152 px, transparente |

## Ícono de staging (#827)

Decisión de Cristian (03/12, «Ícono stag.»): staging lleva el mismo ícono con un engranaje en el cuadrante
inferior izquierdo, para distinguirla de producción cuando están las dos instaladas. Es una excepción del
manual de marca § 9 **solo para staging**; producción no cambia.

- `dibujar_staging.py` (Pillow y NumPy; se corre a mano, no en CI ni en Docker) dibuja las tres imágenes
  `*-staging*` a partir de las de producción. Se versiona su salida. Cuando cambia el ícono de producción:
  `python3 -I tool/marca/dibujar_staging.py` y después `scripts/marca/regenerar.sh`.
- `scripts/marca/regenerar.sh` genera el ícono de staging con la misma librería que el de producción
  (`flutter_launcher_icons`, como «sabor» `staging`): `android/app/src/staging/res/` e
  `ios/Runner/Assets.xcassets/AppIcon-staging.appiconset`. No se editan a mano.
- Solo se usa con la identidad de staging: en Android, `android/app/build.gradle.kts` suma
  `src/staging/res` con `COLPORTORES_APP_ID_SUFFIX`; en iOS, la variable `COLPORTORES_APP_ICON_NAME`
  (`ios/Flutter/Identidad.xcconfig`) vale `AppIcon-staging` cuando el workflow pone el sufijo.
