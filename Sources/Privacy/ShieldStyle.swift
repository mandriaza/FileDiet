import SwiftUI

/// Cartão estilo widget (borda a 8%, gradiente leve do tint). Sem vidro: vidro é só para controles.
struct WidgetCardStyle: ViewModifier {
    let tint: Color
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .center))
                .allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)).allowsHitTesting(false))
    }
}

extension View {
    func widgetCard(_ tint: Color, radius: CGFloat = 20) -> some View {
        modifier(WidgetCardStyle(tint: tint, radius: radius))
    }
}

/// Quadrado colorido com símbolo branco (ícone de linha e de cartão).
struct TintTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .shadow(color: tint.opacity(0.35), radius: size * 0.15, y: size * 0.07)
    }
}

/// Ilustração de herói: ícone grande do módulo com dois símbolos que saem de trás dele, flutuando devagar.
struct LayeredSymbolHero: View {
    let module: Module
    let left: String
    let right: String
    var working = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(module.tint.opacity(0.16)).frame(width: 190, height: 190).blur(radius: 26)
            Circle().strokeBorder(module.tint.opacity(0.18), lineWidth: 1).frame(width: 170, height: 170)
            Circle().strokeBorder(module.tint.opacity(0.10), lineWidth: 1).frame(width: 220, height: 220)
            floating(left, x: -78, y: 22, delay: 0)
            floating(right, x: 80, y: -18, delay: 0.5)
            ModuleIcon(module: module, size: 112)
                .symbolEffect(.pulse, isActive: working && !reduceMotion)
        }
        .frame(width: 260, height: 220)
    }

    @ViewBuilder private func floating(_ symbol: String, x: CGFloat, y: CGFloat, delay: Double) -> some View {
        let chip = TintTile(symbol: symbol, tint: module.tint, size: 46).opacity(0.85).offset(x: x, y: y)
        if reduceMotion { chip } else {
            chip.phaseAnimator([0.0, 1.0]) { v, p in v.offset(y: p * -7 + delay * 2) }
                animation: { _ in .easeInOut(duration: 2.4 + delay) }
        }
    }
}

/// Herói do estado inicial ou de carregamento.
struct ModuleHeroState: View {
    let module: Module
    let left: String
    let right: String
    let title: String
    let text: String
    var loading = false
    var buttonTitle: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 18) {
            LayeredSymbolHero(module: module, left: left, right: right, working: loading)
            Text(title).font(.system(size: 32, weight: .bold, design: .rounded)).multilineTextAlignment(.center)
            Text(text).font(.title3).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 480)
            if loading {
                ProgressView().controlSize(.large).padding(.top, 4)
            } else if let b = buttonTitle {
                Button(action: action) { Label(b, systemImage: "arrow.clockwise").font(.title3.weight(.semibold)) }
                    .heroPrimary().controlSize(.large).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
    }
}

extension View {
    /// Botão principal; nos renders sem janela (FILEDIET_RENDER_SIZE) o vidro lava a imagem, então usa o estilo simples.
    @ViewBuilder func heroPrimary() -> some View {
        if ProcessInfo.processInfo.environment["FILEDIET_RENDER_SIZE"] != nil {
            self.buttonStyle(LegacyPrimaryButtonStyle())
        } else {
            self.primaryActionStyle()
        }
    }
}
