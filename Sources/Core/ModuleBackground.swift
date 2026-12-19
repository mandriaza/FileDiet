import SwiftUI

extension Module {
    /// Símbolo do ícone colorido (versões cheias, sem moldura própria, que ficam melhor no quadrado).
    var iconSymbol: String {
        switch self {
        case .smartScan: "sparkles"
        case .cleanup: "trash.fill"
        case .uninstaller: "xmark.bin.fill"
        case .largeFiles: "doc.badge.clock.fill"
        case .duplicates: "doc.on.doc.fill"
        case .diskMap: "chart.pie.fill"
        case .startup: "power"
        case .maintenance: "wrench.and.screwdriver.fill"
        case .privacy: "hand.raised.fill"
        case .security: "lock.shield.fill"
        case .appUpdates: "arrow.triangle.2.circlepath"
        }
    }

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
            WindowBlur()
            Theme.background.opacity(Design.Material.contentOpacity)
            ModuleGlow(tint: module.tint)
                .id(module)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.6), value: module)
        .ignoresSafeArea()
        .extendsUnderSidebar()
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
                RadialGradient(colors: [Theme.teal.opacity(0.06), .clear], center: UnitPoint(x: 0.9, y: 0.05),
                               startRadius: 0, endRadius: r * 0.4)
                LinearGradient(colors: [.clear, .black.opacity(0.10)], startPoint: .center, endPoint: .bottom)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Ícone do módulo com profundidade: quadrado arredondado na cor do módulo, luz no topo, sombra embaixo
/// e o símbolo em branco. Usado na barra lateral e no cabeçalho de cada módulo.
struct ModuleIcon: View {
    let module: Module
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        ZStack {
            shape.fill(module.tint)
                .shadow(color: module.tint.opacity(0.4), radius: size * 0.18, y: size * 0.07)
            shape.fill(LinearGradient(colors: [.white.opacity(0.32), .clear, .black.opacity(0.14)],
                                      startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(.white.opacity(0.18), lineWidth: max(0.5, size * 0.025))
            Image(systemName: module.iconSymbol)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.2), radius: size * 0.05, y: size * 0.03)
        }
        .frame(width: size, height: size)
    }
}

/// Desfoque do que está atrás da janela (HIG › Materials): o fundo do conteúdo fica translúcido, não opaco.
/// Desenho estático do sistema; não gasta CPU parado. Nos renders sem janela cai no fundo normal.
/// O desfoque "behind window" obriga o sistema a refazer o fundo a cada pixel que a janela anda, o que
/// trava o arrasto: enquanto a janela se move ou é redimensionada ele fica desligado e volta ao parar.
struct WindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> BlurView { BlurView() }
    func updateNSView(_ v: BlurView, context: Context) {}

    final class BlurView: NSVisualEffectView {
        private var observers: [NSObjectProtocol] = []
        private var settle: DispatchWorkItem?

        init() {
            super.init(frame: .zero)
            material = .underWindowBackground
            blendingMode = .behindWindow
            state = .followsWindowActiveState
        }
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let w = window else { return }
            let nc = NotificationCenter.default
            for name in [NSWindow.didMoveNotification, NSWindow.willStartLiveResizeNotification,
                         NSWindow.didResizeNotification] {
                observers.append(nc.addObserver(forName: name, object: w, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.motion() }
                })
            }
        }

        private func motion() {
            if state != .inactive { state = .inactive }
            settle?.cancel()
            let item = DispatchWorkItem { [weak self] in self?.state = .followsWindowActiveState }
            settle = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
        }
    }
}
