import Flutter
import LocalAuthentication
import UIKit
import UserNotifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Recordatorios de las visitas (HU-NOT-002), flutter_local_notifications: el centro de
    // notificaciones le avisa a este delegado cuando el aviso llega o se toca.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    // Respaldo de la noche con la app cerrada (HU-SYNC-005, #583), workmanager: el identificador se
    // registra acá, antes de que termine el arranque, y es el mismo de `Info.plist`
    // (BGTaskSchedulerPermittedIdentifiers) y de `nombreTareaRespaldoNocturno` en Dart. La app que
    // despierta el sistema corre en un motor sin UI: se le registran los plugins (el Keychain, la
    // conectividad, Google, la DB).
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
      // El respaldo le pregunta a este canal si el build trae la configuración de Google
      // (`googleConfigurado`, #780): sin él, en iOS no usaría Drive. El plugin recibe esto como un
      // puntero a función de C, que no puede capturar `self`: por eso el registro es estático.
      AppDelegate.registrarCanalSeguridadDispositivo(registry)
    }
    WorkmanagerPlugin.registerBGProcessingTask(withIdentifier: "com.colportores.respaldo_nocturno")
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    AppDelegate.registrarCanalSeguridadDispositivo(engineBridge.pluginRegistry)
    registrarCanalAlmacenamientoTiles(engineBridge.pluginRegistry)
    registrarCanalNotificaciones(engineBridge.pluginRegistry)
    registrarCanalBateria(engineBridge.pluginRegistry)
  }

  /// Canal `colportores/bateria` (HU-SYNC-005, R-SY10): el nivel de la batería, para que el backup
  /// automático no corra con menos del 30 %. Del lado de Dart, `NivelBateriaCanal`.
  ///
  /// - `nivel`: el porcentaje (0 a 100, `UIDevice.batteryLevel`) o `nil` si iOS no lo informa (el
  ///   simulador devuelve -1).
  private func registrarCanalBateria(_ registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "NivelBateria") else { return }
    let canal = FlutterMethodChannel(
      name: "colportores/bateria",
      binaryMessenger: registrar.messenger()
    )
    canal.setMethodCallHandler { call, result in
      switch call.method {
      case "nivel":
        DispatchQueue.main.async {
          let dispositivo = UIDevice.current
          dispositivo.isBatteryMonitoringEnabled = true
          let nivel = dispositivo.batteryLevel
          result(nivel < 0 ? nil : Int((nivel * 100).rounded()))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Canal `colportores/notificaciones` (HU-NOT-001, vista 24): el permiso de notificaciones del
  /// sistema. Del lado de Dart, `PermisoNotificacionesCanal`.
  ///
  /// - `estado`: `"activadas"` (autorizadas o provisionales), `"sinPreguntar"` (iOS todavía no le
  ///   preguntó a la persona) o `"apagadas"` (dijo que no, o las apagó en Ajustes).
  /// - `pedir`: muestra el diálogo del sistema y responde cuando la persona contesta, con si
  ///   quedaron activadas. Si iOS ya no puede preguntar, responde enseguida con lo que hay.
  /// - `abrirAjustes`: abre los ajustes de la app (de ahí se llega a Notificaciones).
  /// - `alarmasExactas`: `"noAplica"` (iOS no tiene el permiso «Alarmas y recordatorios» de Android).
  /// - `abrirAjustesAlarmas`: `false`, no hay a dónde ir.
  private func registrarCanalNotificaciones(_ registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "PermisoNotificaciones") else { return }
    let canal = FlutterMethodChannel(
      name: "colportores/notificaciones",
      binaryMessenger: registrar.messenger()
    )
    canal.setMethodCallHandler { call, result in
      let centro = UNUserNotificationCenter.current()
      switch call.method {
      case "estado":
        centro.getNotificationSettings { ajustes in
          let estado: String
          switch ajustes.authorizationStatus {
          case .notDetermined: estado = "sinPreguntar"
          case .denied: estado = "apagadas"
          default: estado = "activadas"
          }
          DispatchQueue.main.async { result(estado) }
        }
      case "pedir":
        centro.requestAuthorization(options: [.alert, .badge, .sound]) { concedido, _ in
          DispatchQueue.main.async { result(concedido) }
        }
      case "abrirAjustes":
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
          result(false)
          return
        }
        DispatchQueue.main.async {
          UIApplication.shared.open(url, options: [:]) { abierta in result(abierta) }
        }
      case "alarmasExactas":
        result("noAplica")
      case "abrirAjustesAlarmas":
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Canal `colportores/almacenamiento_tiles` (HU-SYNC-010, #189): lo que la descarga de los mapas
  /// offline pregunta del almacenamiento. Del lado de Dart, `AlmacenamientoTilesCanal`. Los dos
  /// métodos reciben `{ruta}`.
  ///
  /// - `bytesLibres`: `volumeAvailableCapacityForImportantUsage`, lo que iOS le puede dar a la app
  ///   (incluye lo que el sistema libera solo, como cachés), no el libre crudo del volumen.
  /// - `excluirDeBackup`: marca la carpeta con `isExcludedFromBackup`: los mapas se vuelven a bajar y
  ///   no tienen por qué ir a iCloud.
  private func registrarCanalAlmacenamientoTiles(_ registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "AlmacenamientoTiles") else { return }
    let canal = FlutterMethodChannel(
      name: "colportores/almacenamiento_tiles",
      binaryMessenger: registrar.messenger()
    )
    canal.setMethodCallHandler { call, result in
      guard let argumentos = call.arguments as? [String: Any],
        let ruta = argumentos["ruta"] as? String
      else {
        result(FlutterError(code: "ALMACENAMIENTO_TILES", message: "falta la ruta", details: nil))
        return
      }
      var url = URL(fileURLWithPath: ruta)
      switch call.method {
      case "bytesLibres":
        do {
          let valores = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
          if let libres = valores.volumeAvailableCapacityForImportantUsage {
            result(NSNumber(value: libres))
          } else {
            result(FlutterError(code: "ALMACENAMIENTO_TILES", message: "sin dato", details: nil))
          }
        } catch {
          result(FlutterError(code: "ALMACENAMIENTO_TILES", message: "bytesLibres", details: nil))
        }
      case "excluirDeBackup":
        var valores = URLResourceValues()
        valores.isExcludedFromBackup = true
        do {
          try url.setResourceValues(valores)
          result(true)
        } catch {
          result(FlutterError(code: "ALMACENAMIENTO_TILES", message: "excluirDeBackup", details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Canal `colportores/seguridad_dispositivo` (ADR-006, HU-AUTH-009): lo que la app pregunta del
  /// equipo antes de crear la DB local. Del lado de Dart, `SeguridadDispositivoCanal`.
  ///
  /// - `bloqueoPantalla`: si hay código, Touch ID o Face ID (`deviceOwnerAuthentication`). Solo
  ///   pregunta si se puede evaluar: no le pide nada al usuario.
  /// - `nivelAlmacen`: siempre `"hardware"`. El Keychain de iOS está respaldado por hardware; el
  ///   Supuesto S10 (Keystore por software) es solo de Android.
  /// - `abrirAjustesApp`: abre la pantalla de la app en Ajustes (permisos de cámara y ubicación),
  ///   «Abrir ajustes» sin permiso de cámara (vista 29 C), y devuelve si pudo.
  /// - `abrirEnlace`: abre `{url}` con el sistema (chat de soporte por WhatsApp, vista 13) y devuelve
  ///   si pudo. Solo `https://wa.me/...`, igual que en Android: cualquier otro enlace se rechaza.
  /// - `marcarTelefono`: abre `tel:{numero}`; iOS pregunta antes de llamar, no llama solo. `false` si
  ///   el número no es de dígitos con un `+` al comienzo o si el equipo no llama (simulador, iPad).
  /// - `abrirAjustesSeguridad` / `abrirAjustesAlmacenamiento` / `abrirAjustesRed`: `false`. iOS no
  ///   deja que una app abra esas pantallas de Ajustes; del lado de Dart, `false` deja el aviso que
  ///   dice dónde ir a mano.
  /// - `googleConfigurado`: con `{clienteIos}` (puede venir vacío), si este build puede abrir la
  ///   pantalla de Google sin romperse: hay ID de cliente (el que llega o `GIDClientID` del
  ///   `Info.plist`) y su esquema URL invertido está en `CFBundleURLTypes`. El SDK de Google lanza
  ///   una excepción nativa, que cierra la app, si falta cualquiera de los dos (#780).
  private static func registrarCanalSeguridadDispositivo(_ registry: FlutterPluginRegistry) {
    guard let registrar = registry.registrar(forPlugin: "SeguridadDispositivo") else { return }
    let canal = FlutterMethodChannel(
      name: "colportores/seguridad_dispositivo",
      binaryMessenger: registrar.messenger()
    )
    canal.setMethodCallHandler { call, result in
      switch call.method {
      case "bloqueoPantalla":
        var error: NSError?
        result(LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error))
      case "nivelAlmacen":
        result("hardware")
      case "abrirAjustesApp":
        abrirConElSistema(URL(string: UIApplication.openSettingsURLString), result)
      case "abrirEnlace":
        guard let argumentos = call.arguments as? [String: Any],
          let texto = argumentos["url"] as? String,
          let url = URL(string: texto),
          url.scheme == "https", url.host == "wa.me"
        else {
          result(false)
          return
        }
        abrirConElSistema(url, result)
      case "marcarTelefono":
        guard let argumentos = call.arguments as? [String: Any],
          let numero = argumentos["numero"] as? String,
          numero.range(of: "^\\+?[0-9]{1,20}$", options: .regularExpression) != nil
        else {
          result(false)
          return
        }
        abrirConElSistema(URL(string: "tel:\(numero)"), result)
      case "abrirAjustesSeguridad", "abrirAjustesAlmacenamiento", "abrirAjustesRed":
        result(false)
      case "googleConfigurado":
        let argumentos = call.arguments as? [String: Any]
        result(googleConfigurado(clienteIos: argumentos?["clienteIos"] as? String))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Abre [url] con el sistema y responde si se abrió. Sin URL responde `false`.
private func abrirConElSistema(_ url: URL?, _ result: @escaping FlutterResult) {
  guard let url = url else {
    result(false)
    return
  }
  DispatchQueue.main.async {
    UIApplication.shared.open(url, options: [:]) { abierta in result(abierta) }
  }
}

/// Si este build tiene lo que el SDK de Google exige para abrir su pantalla: un ID de cliente de iOS
/// (`clienteIos`, o `GIDClientID` del `Info.plist`) y su esquema URL invertido registrado en
/// `CFBundleURLTypes`. El ID es `<algo>.apps.googleusercontent.com` y el esquema,
/// `com.googleusercontent.apps.<algo>`.
private func googleConfigurado(clienteIos: String?) -> Bool {
  let info = Bundle.main.infoDictionary ?? [:]
  let delPlist = info["GIDClientID"] as? String
  let candidatos = [clienteIos, delPlist].compactMap { $0 }.filter { !$0.isEmpty }
  guard let cliente = candidatos.first else { return false }
  let sufijo = ".apps.googleusercontent.com"
  guard cliente.hasSuffix(sufijo), cliente.count > sufijo.count else { return false }
  let invertido = "com.googleusercontent.apps." + String(cliente.dropLast(sufijo.count))
  let tipos = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
  for tipo in tipos {
    let esquemas = tipo["CFBundleURLSchemes"] as? [String] ?? []
    if esquemas.contains(where: { $0.caseInsensitiveCompare(invertido) == .orderedSame }) {
      return true
    }
  }
  return false
}
