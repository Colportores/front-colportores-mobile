// Junta las capturas del recorrido de iOS en una sola imagen (#789): una fila por configuración (iPhone
// chico, Pro Max, texto al 200 %, modo oscuro) y una columna por paso, con el nombre del paso arriba y el
// de la configuración a la izquierda. Sin dependencias fuera de macOS (CoreGraphics y AppKit).
//
//   swiftc -O scripts/ios/montaje.swift -o montaje
//   ./montaje salida.png <carpeta con una subcarpeta por configuración> [altoDeCadaCaptura]
//
// Cada subcarpeta tiene `NN-paso.png`; el orden de las columnas sale del nombre del archivo.
import AppKit
import Foundation

let argumentos = CommandLine.arguments
guard argumentos.count >= 3 else {
  FileHandle.standardError.write("uso: montaje <salida.png> <carpeta> [alto]\n".data(using: .utf8)!)
  exit(2)
}
let salida = URL(fileURLWithPath: argumentos[1])
let raiz = URL(fileURLWithPath: argumentos[2])
let altoCaptura = argumentos.count > 3 ? CGFloat(Double(argumentos[3]) ?? 560) : 560
let fm = FileManager.default

let configuraciones = ((try? fm.contentsOfDirectory(atPath: raiz.path)) ?? []).sorted().filter {
  var esCarpeta: ObjCBool = false
  return fm.fileExists(atPath: raiz.appendingPathComponent($0).path, isDirectory: &esCarpeta) && esCarpeta.boolValue
}
var filas: [(String, [(String, NSImage)])] = []
var pasos = Set<String>()
for c in configuraciones {
  let dir = raiz.appendingPathComponent(c)
  let png = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter {
    $0.hasSuffix(".png") && $0.first?.isNumber == true
  }.sorted()
  var imagenes: [(String, NSImage)] = []
  for nombre in png {
    if let imagen = NSImage(contentsOf: dir.appendingPathComponent(nombre)) {
      let paso = String(nombre.dropLast(4))
      imagenes.append((paso, imagen))
      pasos.insert(paso)
    }
  }
  filas.append((c, imagenes))
}
let columnas = pasos.sorted()
guard !filas.isEmpty, !columnas.isEmpty else {
  FileHandle.standardError.write("sin capturas en \(raiz.path)\n".data(using: .utf8)!)
  exit(1)
}

let margen: CGFloat = 16
let rotuloLateral: CGFloat = 130
let rotuloSuperior: CGFloat = 40
// El ancho de cada celda es el de la captura más ancha (a la altura común).
var anchoCelda: CGFloat = 0
for (_, imagenes) in filas {
  for (_, imagen) in imagenes where imagen.size.height > 0 {
    anchoCelda = max(anchoCelda, imagen.size.width * altoCaptura / imagen.size.height)
  }
}
let ancho = rotuloLateral + CGFloat(columnas.count) * (anchoCelda + margen) + margen
let alto = rotuloSuperior + CGFloat(filas.count) * (altoCaptura + margen) + margen

let lienzo = NSImage(size: NSSize(width: ancho, height: alto))
lienzo.lockFocus()
NSColor(white: 0.93, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: ancho, height: alto).fill()
let atributos: [NSAttributedString.Key: Any] = [
  .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
  .foregroundColor: NSColor.black,
]
for (j, paso) in columnas.enumerated() {
  let x = rotuloLateral + CGFloat(j) * (anchoCelda + margen)
  NSString(string: paso).draw(at: NSPoint(x: x, y: alto - rotuloSuperior + 10), withAttributes: atributos)
}
for (i, (configuracion, imagenes)) in filas.enumerated() {
  let y = alto - rotuloSuperior - CGFloat(i + 1) * (altoCaptura + margen)
  NSString(string: configuracion).draw(
    in: NSRect(x: margen, y: y + altoCaptura / 2 - 10, width: rotuloLateral - margen, height: 40),
    withAttributes: atributos)
  for (paso, imagen) in imagenes {
    guard let j = columnas.firstIndex(of: paso), imagen.size.height > 0 else { continue }
    let x = rotuloLateral + CGFloat(j) * (anchoCelda + margen)
    let anchoReal = imagen.size.width * altoCaptura / imagen.size.height
    imagen.draw(
      in: NSRect(x: x, y: y, width: anchoReal, height: altoCaptura),
      from: .zero, operation: .sourceOver, fraction: 1)
  }
}
lienzo.unlockFocus()

guard let tiff = lienzo.tiffRepresentation, let mapa = NSBitmapImageRep(data: tiff),
  let datos = mapa.representation(using: .png, properties: [:])
else {
  FileHandle.standardError.write("no se pudo armar el PNG\n".data(using: .utf8)!)
  exit(1)
}
try datos.write(to: salida)
print("montaje: \(filas.count) configuraciones × \(columnas.count) pasos → \(salida.path)")
