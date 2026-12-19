// Gera as camadas do ícone em camadas (Resources/FileDietIcon.icon, formato do Icon Composer): fundo e símbolo.
// O macOS 26+ deriva daí as versões clara, escura e tingida. Reaproveita o desenho de Tools/IconArt.swift:
//
//   cat Tools/IconArt.swift Tools/make-icon-layers.swift | swift - 
import AppKit

func layerPNG(_ draw: (CGContext) -> Void) -> Data {
    let px = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.interpolationQuality = .high
    draw(ctx.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let dir = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/FileDietIcon.icon")
let assets = dir.appendingPathComponent("Assets")
try? fm.removeItem(at: dir)
try fm.createDirectory(at: assets, withIntermediateDirectories: true)

// Fundo: quadrado inteiro (o sistema aplica a máscara arredondada e a sombra).
try layerPNG { cg in
    cg.drawLinearGradient(gradient([(0x2E3442, 1, 0), (0x1B1E26, 1, 0.55), (0x111318, 1, 1)]),
                          start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])
    cg.drawRadialGradient(gradient([(0x3FA7A0, 0.38, 0), (0x3FA7A0, 0, 1)]),
                          startCenter: CGPoint(x: 512, y: 740), startRadius: 0,
                          endCenter: CGPoint(x: 512, y: 740), endRadius: 560, options: [])
    cg.drawRadialGradient(gradient([(0x34C77B, 0.20, 0), (0x34C77B, 0, 1)]),
                          startCenter: CGPoint(x: 512, y: 470), startRadius: 0,
                          endCenter: CGPoint(x: 512, y: 470), endRadius: 340, options: [])
}.write(to: assets.appendingPathComponent("fundo.png"))

// Símbolo (folha + fita métrica) sobre transparente.
try layerPNG { cg in drawSymbol(cg) }.write(to: assets.appendingPathComponent("simbolo.png"))

let json = """
{
  "groups" : [
    { "layers" : [
        { "image-name" : "simbolo.png", "name" : "simbolo" },
        { "image-name" : "fundo.png", "name" : "fundo" }
      ],
      "shadow" : { "kind" : "neutral", "opacity" : 0.5 },
      "translucency" : { "enabled" : false, "value" : 0.5 } }
  ],
  "supported-platforms" : { "squares" : "shared" }
}
"""
try json.write(to: dir.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
print("OK: \(dir.path)")
