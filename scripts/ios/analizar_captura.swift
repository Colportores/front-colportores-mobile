// Analiza una captura del simulador (#780, «ninguna pantalla en negro»): cuánto de la pantalla es un
// solo color y qué texto se lee. Imprime un JSON en una línea.
//
//   swiftc -O scripts/ios/analizar_captura.swift -o analizar_captura
//   ./analizar_captura captura.png
//   → {"ancho":1206,"alto":2622,"dominante":0.93,"colorDominante":"#FAFAF7","colores":41,
//      "luminancia":0.95,"textos":["COLPORTAJE","Iniciá tu jornada",…],"ocr":"ok"}
//
// - `dominante`: fracción de píxeles del color más repetido, sin la barra de estado (8 % de arriba) ni
//   el indicador de inicio (5 % de abajo), que iOS dibuja aunque la app esté en blanco. Una pantalla
//   en negro o en blanco da 1,0.
// - `colores`: cuántos colores distintos (5 bits por canal) ocupan al menos el 0,02 % de la pantalla.
// - `textos`: lo que reconoce Vision (OCR), para comprobar que se ve la pantalla que se esperaba y no
//   solo «algo que no es liso».
import CoreGraphics
import Foundation
import ImageIO
import Vision

guard CommandLine.arguments.count >= 2 else {
  FileHandle.standardError.write("uso: analizar_captura <png>\n".data(using: .utf8)!)
  exit(2)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let fuente = CGImageSourceCreateWithURL(url as CFURL, nil),
  let imagen = CGImageSourceCreateImageAtIndex(fuente, 0, nil)
else {
  FileHandle.standardError.write("no se pudo leer la imagen\n".data(using: .utf8)!)
  exit(2)
}
let ancho = imagen.width
let alto = imagen.height
var pixeles = [UInt8](repeating: 0, count: ancho * alto * 4)
guard
  let contexto = CGContext(
    data: &pixeles, width: ancho, height: alto, bitsPerComponent: 8, bytesPerRow: ancho * 4,
    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else {
  FileHandle.standardError.write("no se pudo crear el contexto\n".data(using: .utf8)!)
  exit(2)
}
contexto.draw(imagen, in: CGRect(x: 0, y: 0, width: ancho, height: alto))

let desde = Int(Double(alto) * 0.08)
let hasta = Int(Double(alto) * 0.95)
var histograma = [UInt32: Int]()
var muestra = [UInt32: (UInt8, UInt8, UInt8)]()
var total = 0
var luminancia = 0.0
for y in stride(from: desde, to: hasta, by: 2) {
  for x in stride(from: 0, to: ancho, by: 2) {
    let i = (y * ancho + x) * 4
    let r = pixeles[i]
    let g = pixeles[i + 1]
    let b = pixeles[i + 2]
    let clave = UInt32(r >> 3) << 10 | UInt32(g >> 3) << 5 | UInt32(b >> 3)
    histograma[clave, default: 0] += 1
    if muestra[clave] == nil { muestra[clave] = (r, g, b) }
    total += 1
    luminancia += (0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)) / 255.0
  }
}
let mayor = histograma.max { $0.value < $1.value }!
let rgb = muestra[mayor.key]!
let minimo = max(1, total / 5000)
let colores = histograma.values.filter { $0 >= minimo }.count

var textos = [String]()
var ocr = "ok"
let pedido = VNRecognizeTextRequest()
pedido.recognitionLevel = .accurate
pedido.recognitionLanguages = ["es-ES", "en-US"]
pedido.usesLanguageCorrection = false
do {
  try VNImageRequestHandler(cgImage: imagen, options: [:]).perform([pedido])
  textos = (pedido.results ?? []).compactMap { $0.topCandidates(1).first?.string }
} catch {
  ocr = "error: \(error.localizedDescription)"
}

let salida: [String: Any] = [
  "ancho": ancho,
  "alto": alto,
  "dominante": (Double(mayor.value) / Double(total) * 10000).rounded() / 10000,
  "colorDominante": String(format: "#%02X%02X%02X", rgb.0, rgb.1, rgb.2),
  "colores": colores,
  "luminancia": (luminancia / Double(total) * 1000).rounded() / 1000,
  "textos": textos,
  "ocr": ocr,
]
let datos = try JSONSerialization.data(withJSONObject: salida, options: [.sortedKeys])
print(String(data: datos, encoding: .utf8)!)
