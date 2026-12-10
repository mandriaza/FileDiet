// Gera Resources/AppIcon.icns: pilha de barras que encolhem, com uma seta para baixo.
// Uso: swift Tools/make-icon.swift [--preview saida.png]   (usa o iconutil do macOS)
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Desenha o ícone numa tela de 1024 unidades, escalada para `pixels`.
func draw(into cg: CGContext, pixels: CGFloat) {
    let k = pixels / 1024
    cg.scaleBy(x: k, y: k)

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: color(0x000000, 0.4).cgColor)
    cg.addPath(bodyPath)
    cg.setFillColor(color(0x1B1E26).cgColor)
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(bodyPath)
    cg.clip()
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let bg = CGGradient(colorsSpace: space,
                        colors: [color(0x323746).cgColor, color(0x13151B).cgColor] as CFArray,
                        locations: [0, 1])!
    cg.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // Barras: de cima (larga, cinza) para baixo (estreita, verde).
    let bars: [(width: CGFloat, hex: UInt32)] = [(520, 0x5A6072), (370, 0x3FA7A0), (280, 0x34C77B)]
    var y: CGFloat = 640
    for b in bars {
        let r = CGRect(x: 250, y: y, width: b.width, height: 96)
        cg.addPath(CGPath(roundedRect: r, cornerWidth: 30, cornerHeight: 30, transform: nil))
        cg.setFillColor(color(b.hex).cgColor)
        cg.fillPath()
        y -= 150
    }

    // Seta para baixo à direita das barras menores.
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: 690, y: 560))
    arrow.addLine(to: CGPoint(x: 690, y: 330))
    cg.addPath(arrow)
    cg.setStrokeColor(color(0x34C77B).cgColor)
    cg.setLineWidth(56)
    cg.setLineCap(.round)
    cg.strokePath()
    let head = CGMutablePath()
    head.move(to: CGPoint(x: 590, y: 380))
    head.addLine(to: CGPoint(x: 690, y: 260))
    head.addLine(to: CGPoint(x: 790, y: 380))
    cg.addPath(head)
    cg.setLineJoin(.round)
    cg.strokePath()

    cg.restoreGState()

    cg.addPath(bodyPath)
    cg.setLineWidth(4)
    cg.setStrokeColor(color(0xFFFFFF, 0.12).cgColor)
    cg.strokePath()
}
func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    draw(into: ctx.cgContext, pixels: CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let root = URL(fileURLWithPath: fm.currentDirectoryPath)
let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(ProcessInfo.processInfo.processIdentifier).iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset) }

for base in [16, 32, 128, 256, 512] {
    try png(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let out = root.appendingPathComponent("Resources/AppIcon.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try p.run()
p.waitUntilExit()
guard p.terminationStatus == 0 else { fatalError("iconutil falhou") }
if CommandLine.arguments.contains("--preview") {
    try png(pixels: 1024).write(to: URL(fileURLWithPath: CommandLine.arguments.last!))
}
print("OK: \(out.path)")
