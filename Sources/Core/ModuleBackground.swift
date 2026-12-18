import SwiftUI

extension Module {
    /// Cor própria do módulo, usada no fundo vivo da janela.
    var tint: Color {
        switch self {
        case .smartScan: Theme.green
        case .cleanup: Theme.teal
        case .uninstaller: Color(red: 0.93, green: 0.36, blue: 0.45)
        case .largeFiles: Color(red: 0.96, green: 0.62, blue: 0.27)
        case .duplicates: Color(red: 0.62, green: 0.45, blue: 0.95)
        case .diskMap: Color(red: 0.30, green: 0.58, blue: 0.98)
        case .startup: Color(red: 0.98, green: 0.80, blue: 0.30)
        case .maintenance: Color(red: 0.45, green: 0.50, blue: 0.98)
        case .privacy: Color(red: 0.25, green: 0.78, blue: 0.90)
        case .security: Color(red: 0.20, green: 0.75, blue: 0.62)
        case .appUpdates: Color(red: 0.35, green: 0.70, blue: 1.00)
        }
    }
}

/// Fundo da área de conteúdo: o escuro do tema com dois brilhos suaves na cor do módulo.
/// Ao trocar de módulo, o brilho novo entra por cima do antigo (troca suave). Desenho estático:
/// nada anima enquanto o módulo não muda, então não gasta CPU parado.
struct ModuleBackground: View {
    let module: Module

    var body: some View {
        ZStack {
            Theme.background
            ModuleGlow(tint: module.tint)
                .id(module)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.6), value: module)
        .ignoresSafeArea()
    }
}

private struct ModuleGlow: View {
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let r = max(geo.size.width, geo.size.height)
            ZStack {
                RadialGradient(colors: [tint.opacity(0.20), .clear], center: UnitPoint(x: 0.15, y: 0.0),
                               startRadius: 0, endRadius: r * 0.75)
                RadialGradient(colors: [tint.opacity(0.09), .clear], center: UnitPoint(x: 1.0, y: 1.0),
                               startRadius: 0, endRadius: r * 0.6)
            }
        }
        .allowsHitTesting(false)
    }
}
