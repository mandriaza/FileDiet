import SwiftUI

/// Cartão estilo widget (mesmo desenho da tela inicial): cantos de 20 pt, borda sutil, gradiente leve do tint.
struct MxCardStyle: ViewModifier {
    let tint: Color
    var radius: CGFloat = 20
    var emphasized = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Theme.panel, in: shape)
            .overlay(shape.fill(LinearGradient(colors: [tint.opacity(emphasized ? 0.20 : 0.10), .clear],
                                               startPoint: .topLeading, endPoint: .center)))
            .overlay(shape.strokeBorder(emphasized ? tint.opacity(0.5) : Color.primary.opacity(0.08)))
    }
}

extension View {
    func mxCard(tint: Color, radius: CGFloat = 20, emphasized: Bool = false) -> some View {
        modifier(MxCardStyle(tint: tint, radius: radius, emphasized: emphasized))
    }
}

/// Ícone em quadrado colorido (como nas listas do app).
struct MxTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 40
    var active = true

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tint.opacity(active ? 0.75 : 0.35), tint.opacity(active ? 1 : 0.5)],
                                       startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .shadow(color: tint.opacity(active ? 0.35 : 0), radius: 6, y: 3)
    }
}

/// Herói: ícone do módulo grande, rodeado de símbolos em camadas. Respira devagar (animação declarativa).
struct MxHero: View {
    let module: Module
    let satellites: [String]
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let tint = module.tint
        ZStack {
            Circle().fill(tint.opacity(0.10)).frame(width: 150, height: 150)
            Circle().strokeBorder(tint.opacity(0.18), lineWidth: 1).frame(width: 150, height: 150)
            Circle().strokeBorder(tint.opacity(0.10), lineWidth: 1).frame(width: 112, height: 112)
            if satellites.count > 0 { sat(satellites[0], tint, x: -62, y: 30, angle: -10) }
            if satellites.count > 1 { sat(satellites[1], tint, x: 64, y: -22, angle: 8) }
            if satellites.count > 2 { sat(satellites[2], tint, x: 46, y: 52, angle: 12) }
            ModuleIcon(module: module, size: 84)
                .modifier(MxBreath(enabled: !reduce))
        }
        .frame(width: 190, height: 170)
    }

    private func sat(_ s: String, _ tint: Color, x: CGFloat, y: CGFloat, angle: Double) -> some View {
        MxTile(symbol: s, tint: tint, size: 34)
            .rotationEffect(.degrees(angle))
            .offset(x: x, y: y)
    }
}

struct MxBreath: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content.phaseAnimator([1.0, 1.04]) { v, s in v.scaleEffect(s) } animation: { _ in .easeInOut(duration: 2.4) }
        } else { content }
    }
}
