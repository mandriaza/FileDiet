// Desenho compartilhado do ícone do FileDiet (usado por make-icon.swift e make-banner.swift).
// Conceito: uma folha de documento "de cintura fina", apertada por uma fita métrica verde —
// arquivos fazendo dieta, o disco ficando mais leve.
// Este arquivo não roda sozinho; veja o comando no topo de cada script.
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ stops: [(UInt32, CGFloat, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: stops.map { color($0.0, $0.1) } as CFArray,
               locations: stops.map { $0.2 })!
}

/// Forma "squircle" (superelipse) no estilo dos ícones do macOS.
func squirclePath(_ r: CGRect, exponent n: CGFloat = 4.6) -> CGPath {
    let p = CGMutablePath()
    let a = r.width / 2, b = r.height / 2, cx = r.midX, cy = r.midY
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = cy + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
    }
    p.closeSubpath()
    return p
}

/// Silhueta da folha: larga em cima e embaixo, com cintura fina no meio e canto dobrado.
func pagePath(fold: CGFloat) -> CGPath {
    let left: CGFloat = 300, right: CGFloat = 724, top: CGFloat = 816, bottom: CGFloat = 208
    let waistY: CGFloat = 486, pinch: CGFloat = 92, rad: CGFloat = 44
    let p = CGMutablePath()
    // Começa no canto inferior esquerdo, sentido anti-horário.
    p.move(to: CGPoint(x: left + rad, y: bottom))
    p.addLine(to: CGPoint(x: right - rad, y: bottom))
    p.addQuadCurve(to: CGPoint(x: right, y: bottom + rad), control: CGPoint(x: right, y: bottom))
    // Lado direito: sobe, entra na cintura e volta a abrir.
    p.addLine(to: CGPoint(x: right, y: waistY - 170))
    p.addCurve(to: CGPoint(x: right - pinch, y: waistY),
               control1: CGPoint(x: right, y: waistY - 90), control2: CGPoint(x: right - pinch, y: waistY - 70))
    p.addCurve(to: CGPoint(x: right, y: waistY + 170),
               control1: CGPoint(x: right - pinch, y: waistY + 70), control2: CGPoint(x: right, y: waistY + 90))
    p.addLine(to: CGPoint(x: right, y: top - fold))
    p.addLine(to: CGPoint(x: right - fold, y: top))
    p.addLine(to: CGPoint(x: left + rad, y: top))
    p.addQuadCurve(to: CGPoint(x: left, y: top - rad), control: CGPoint(x: left, y: top))
    p.addLine(to: CGPoint(x: left, y: waistY + 170))
    p.addCurve(to: CGPoint(x: left + pinch, y: waistY),
               control1: CGPoint(x: left, y: waistY + 90), control2: CGPoint(x: left + pinch, y: waistY + 70))
    p.addCurve(to: CGPoint(x: left, y: waistY - 170),
               control1: CGPoint(x: left + pinch, y: waistY - 70), control2: CGPoint(x: left, y: waistY - 90))
    p.addLine(to: CGPoint(x: left, y: bottom + rad))
    p.addQuadCurve(to: CGPoint(x: left + rad, y: bottom), control: CGPoint(x: left, y: bottom))
    p.closeSubpath()
    return p
}

/// Desenha o ícone completo numa tela de 1024×1024 unidades (o contexto já deve estar escalado).
func drawIcon(_ cg: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squirclePath(body)

    // Sombra padrão dos ícones do macOS.
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: color(0x000000, 0.45))
    cg.addPath(shape)
    cg.setFillColor(color(0x1B1E26))
    cg.fillPath()
    cg.restoreGState()

    // Fundo: gradiente vertical escuro + brilho teal no alto.
    cg.saveGState()
    cg.addPath(shape)
    cg.clip()
    cg.drawLinearGradient(gradient([(0x2E3442, 1, 0), (0x1B1E26, 1, 0.55), (0x111318, 1, 1)]),
                          start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    cg.drawRadialGradient(gradient([(0x3FA7A0, 0.38, 0), (0x3FA7A0, 0, 1)]),
                          startCenter: CGPoint(x: 512, y: 700), startRadius: 0,
                          endCenter: CGPoint(x: 512, y: 700), endRadius: 470, options: [])
    cg.drawRadialGradient(gradient([(0x34C77B, 0.20, 0), (0x34C77B, 0, 1)]),
                          startCenter: CGPoint(x: 512, y: 470), startRadius: 0,
                          endCenter: CGPoint(x: 512, y: 470), endRadius: 300, options: [])
    drawSymbol(cg)
    cg.restoreGState()

    // Acabamento: luz na borda superior e contorno sutil.
    cg.saveGState()
    cg.addPath(shape)
    cg.clip()
    cg.addPath(shape)
    cg.setLineWidth(6)
    cg.replacePathWithStrokedPath()
    cg.clip()
    cg.drawLinearGradient(gradient([(0xFFFFFF, 0.30, 0), (0xFFFFFF, 0.06, 0.45), (0xFFFFFF, 0.02, 1)]),
                          start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    cg.restoreGState()
}

/// Folha + fita métrica.
func drawSymbol(_ cg: CGContext) {
    let fold: CGFloat = 120
    let page = pagePath(fold: fold)

    // Sombra projetada da folha.
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 34, color: color(0x000000, 0.55))
    cg.addPath(page)
    cg.setFillColor(color(0xE9EEF3))
    cg.fillPath()
    cg.restoreGState()

    // Corpo da folha com gradiente.
    cg.saveGState()
    cg.addPath(page)
    cg.clip()
    cg.drawLinearGradient(gradient([(0xFFFFFF, 1, 0), (0xEDF1F5, 1, 0.5), (0xC9D2DC, 1, 1)]),
                          start: CGPoint(x: 512, y: 816), end: CGPoint(x: 512, y: 208), options: [])
    // Linhas de texto discretas na metade de cima.
    cg.setFillColor(color(0x5A6072, 0.22))
    for (i, w) in [(0, 250), (1, 300), (2, 200)] as [(Int, CGFloat)] {
        let y = 730 - CGFloat(i) * 58
        cg.addPath(CGPath(roundedRect: CGRect(x: 360, y: y, width: w - CGFloat(i == 0 ? 60 : 0), height: 26),
                          cornerWidth: 13, cornerHeight: 13, transform: nil))
    }
    cg.fillPath()
    cg.restoreGState()

    // Canto dobrado.
    let corner = CGMutablePath()
    corner.move(to: CGPoint(x: 724 - fold, y: 816))
    corner.addLine(to: CGPoint(x: 724 - fold, y: 816 - fold + 18))
    corner.addQuadCurve(to: CGPoint(x: 724 - fold + 18, y: 816 - fold), control: CGPoint(x: 724 - fold, y: 816 - fold))
    corner.addLine(to: CGPoint(x: 724, y: 816 - fold))
    corner.closeSubpath()
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: -6, height: -6), blur: 14, color: color(0x000000, 0.25))
    cg.addPath(corner)
    cg.setFillColor(color(0xB9C3CE))
    cg.fillPath()
    cg.restoreGState()

    drawTape(cg)
}

/// Fita métrica verde abraçando a cintura da folha.
func drawTape(_ cg: CGContext) {
    let y: CGFloat = 486, h: CGFloat = 104
    let x0: CGFloat = 384, x1: CGFloat = 640
    let sag: CGFloat = 26   // curvatura que sugere a fita envolvendo a folha
    let band = CGMutablePath()
    band.move(to: CGPoint(x: x0, y: y + h / 2))
    band.addQuadCurve(to: CGPoint(x: x1, y: y + h / 2), control: CGPoint(x: 512, y: y + h / 2 - sag))
    band.addLine(to: CGPoint(x: x1, y: y - h / 2))
    band.addQuadCurve(to: CGPoint(x: x0, y: y - h / 2), control: CGPoint(x: 512, y: y - h / 2 - sag))
    band.closeSubpath()

    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(0x0B3D24, 0.5))
    cg.addPath(band)
    cg.setFillColor(color(0x34C77B))
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(band)
    cg.clip()
    cg.drawLinearGradient(gradient([(0x6FE6A6, 1, 0), (0x34C77B, 1, 0.45), (0x229A5E, 1, 1)]),
                          start: CGPoint(x: 512, y: y + h / 2), end: CGPoint(x: 512, y: y - h / 2 - sag), options: [])
    // Marcas da régua.
    cg.setStrokeColor(color(0x0E4A2C, 0.6))
    cg.setLineCap(.round)
    for k in -3...3 {
        let x = 512 + CGFloat(k) * 34
        let t = (x - x0) / (x1 - x0)
        let topY = y + h / 2 - 2 * t * (1 - t) * sag - 10   // acompanha a curva da fita
        let len: CGFloat = k == 0 ? 40 : (k % 2 == 0 ? 30 : 18)
        cg.setLineWidth(k % 2 == 0 ? 7 : 5)
        cg.move(to: CGPoint(x: x, y: topY))
        cg.addLine(to: CGPoint(x: x, y: topY - len))
        cg.strokePath()
    }
    cg.restoreGState()

    // Sombreamento cilíndrico nas pontas: a fita some por trás da folha.
    cg.saveGState()
    cg.addPath(band)
    cg.clip()
    cg.drawLinearGradient(gradient([(0x0B3D24, 0.42, 0), (0x0B3D24, 0, 0.16), (0xFFFFFF, 0.10, 0.5),
                                    (0x0B3D24, 0, 0.84), (0x0B3D24, 0.42, 1)]),
                          start: CGPoint(x: x0, y: y), end: CGPoint(x: x1, y: y), options: [])
    cg.restoreGState()
}
