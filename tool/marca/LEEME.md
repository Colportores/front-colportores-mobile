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
| `splash-android12-claro.png`, `splash-android12-oscuro.png` | `png/simbolo-*-1024.png`, recortado a su caja y reescalado | Android 12 o más recorta el ícono en un círculo de 192 dp: el símbolo entero cabe en 768 px de diámetro sobre un lienzo de 1152 px, transparente |
