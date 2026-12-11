// Gera docs/banner.png (1280×640): banner do README e "social preview" do GitHub.
// Reaproveita o desenho do ícone de Tools/IconArt.swift, por isso os dois arquivos são concatenados:
//
//   cat Tools/IconArt.swift Tools/make-banner.swift | swift - [saida.png]
//
// Sem argumento, grava em docs/banner.png.
import AppKit

let W: CGFloat = 1280, H: CGFloat = 640
let slogan = "Libere espaço no seu Mac, sem mistério."
let modules: [(String, UInt32)] = [("Limpeza do sistema", 0x34C77B), ("Desinstalador", 0x3FA7A0),
                                   ("Grandes e antigos", 0x8A93A8), ("Mapa do disco", 0x34C77B),
                                   ("Itens de início", 0x3FA7A0), ("Manutenção", 0x8A93A8),
                                   ("Privacidade", 0x34C77B), ("Duplicados", 0x3FA7A0),
                                   ("Segurança", 0x8A93A8), ("Atualizações de apps", 0x34C77B)]

func nsColor(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor { NSColor(cgColor: color(hex, alpha))! }

func text(_ s: String, size: CGFloat, weight: NSFont.Weight, hex: UInt32, alpha: CGFloat = 1,
          kern: CGFloat = 0) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                               .foregroundColor: nsColor(hex, alpha), .kern: kern])
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

// Fundo: gradiente diagonal escuro com brilhos teal e verde.
cg.drawLinearGradient(gradient([(0x232733, 1, 0), (0x1B1E26, 1, 0.5), (0x111318, 1, 1)]),
                      start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])
cg.drawRadialGradient(gradient([(0x3FA7A0, 0.26, 0), (0x3FA7A0, 0, 1)]),
                      startCenter: CGPoint(x: 290, y: 250), startRadius: 0,
                      endCenter: CGPoint(x: 290, y: 250), endRadius: 460, options: [])
cg.drawRadialGradient(gradient([(0x34C77B, 0.12, 0), (0x34C77B, 0, 1)]),
                      startCenter: CGPoint(x: 1100, y: 80), startRadius: 0,
                      endCenter: CGPoint(x: 1100, y: 80), endRadius: 480, options: [])

// Textura: grade de pontos que some em direção à direita.
for gx in stride(from: CGFloat(20), to: W, by: 32) {
    for gy in stride(from: CGFloat(20), to: H, by: 32) {
        let a = 0.10 * (1 - gx / W) + 0.02
        cg.setFillColor(color(0xFFFFFF, a))
        cg.fillEllipse(in: CGRect(x: gx - 1.2, y: gy - 1.2, width: 2.4, height: 2.4))
    }
}

// Ícone à esquerda.
let iconSize: CGFloat = 420
cg.saveGState()
cg.translateBy(x: 80, y: (H - iconSize) / 2)
cg.scaleBy(x: iconSize / 1024, y: iconSize / 1024)
drawIcon(cg)
cg.restoreGState()

// Textos à direita.
let tx: CGFloat = 540
let caption = text("PARA macOS", size: 18, weight: .bold, hex: 0x3FA7A0, kern: 3)
caption.draw(at: CGPoint(x: tx, y: 530))
let title = NSMutableAttributedString(attributedString: text("File", size: 128, weight: .heavy, hex: 0xFFFFFF, kern: -2))
title.append(text("Diet", size: 128, weight: .heavy, hex: 0x34C77B, kern: -2))
title.draw(at: CGPoint(x: tx - 6, y: 370))
let sub = text(slogan, size: 33, weight: .medium, hex: 0xC4CBD8)
sub.draw(at: CGPoint(x: tx, y: 318))

// Pílulas com os módulos, quebrando a linha quando não cabem.
var px = tx, py: CGFloat = 238
for m in modules {
    let label = text(m.0, size: 19, weight: .semibold, hex: 0xE6EAF0)
    let sz = label.size()
    if px + sz.width + 56 > 1240 { px = tx; py -= 52 }
    let pill = CGRect(x: px, y: py, width: sz.width + 56, height: 40)
    let path = CGPath(roundedRect: pill, cornerWidth: 20, cornerHeight: 20, transform: nil)
    cg.addPath(path)
    cg.setFillColor(color(0x242833, 0.92))
    cg.fillPath()
    cg.addPath(path)
    cg.setStrokeColor(color(m.1, 0.45))
    cg.setLineWidth(1.5)
    cg.strokePath()
    cg.setFillColor(color(m.1))
    cg.fillEllipse(in: CGRect(x: px + 18, y: py + 15, width: 10, height: 10))
    label.draw(at: CGPoint(x: px + 38, y: py + (40 - sz.height) / 2))
    px += pill.width + 12
}

NSGraphicsContext.restoreGraphicsState()

let outPath = CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") } ?? "docs/banner.png"
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: outPath))
print("OK: \(outPath)")
