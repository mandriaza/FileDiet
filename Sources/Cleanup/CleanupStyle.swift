import SwiftUI

/// Cartão estilo widget (mesmo desenho da tela inicial): cantos 20, borda leve e gradiente do tint.
extension View {
    func widgetCard(tint: Color, radius: CGFloat = 20, tintOpacity: Double = 0.12) -> some View {
        self
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(tintOpacity), .clear],
                                     startPoint: .topLeading, endPoint: .center))
                .allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Ícone num quadrado colorido (glifo branco sobre gradiente do tint).
struct TintedSquareIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .shadow(color: tint.opacity(0.3), radius: 5, y: 2)
    }
}

/// Ilustração em camadas: ícone do módulo grande, com ícones menores flutuando atrás dele.
struct LayeredHeroIllustration: View {
    let module: Module
    let satellites: [(String, Color)]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [module.tint.opacity(0.28), .clear],
                                         center: .center, startRadius: 4, endRadius: 140))
                .frame(width: 280, height: 280)
            Circle().strokeBorder(module.tint.opacity(0.18), lineWidth: 1).frame(width: 190, height: 190)
            Circle().strokeBorder(module.tint.opacity(0.10), lineWidth: 1).frame(width: 250, height: 250)
            ForEach(Array(satellites.enumerated()), id: \.offset) { i, s in
                Floating(index: i, reduceMotion: reduceMotion) {
                    TintedSquareIcon(symbol: s.0, tint: s.1, size: i % 2 == 0 ? 40 : 34)
                }
                .offset(Self.position(i, of: satellites.count))
            }
            ModuleIcon(module: module, size: 104)
                .shadow(color: module.tint.opacity(0.4), radius: 18, y: 8)
        }
        .frame(width: 300, height: 260)
    }

    private static func position(_ i: Int, of n: Int) -> CGSize {
        let angle = (-90.0 + 360.0 / Double(max(n, 1)) * Double(i) + 40) * .pi / 180
        return CGSize(width: cos(angle) * 112, height: sin(angle) * 92)
    }

    private struct Floating<C: View>: View {
        let index: Int
        let reduceMotion: Bool
        @ViewBuilder let content: () -> C
        var body: some View {
            if reduceMotion {
                content()
            } else {
                content().phaseAnimator([-4.0, 4.0]) { v, dy in v.offset(y: dy) }
                    animation: { _ in .easeInOut(duration: 2.4 + Double(index) * 0.35) }
            }
        }
    }
}
