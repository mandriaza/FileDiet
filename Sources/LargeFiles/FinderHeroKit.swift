import SwiftUI

/// Peças visuais compartilhadas por Grandes e antigos e Duplicados: herói vazio, progresso e cartão de destaque.

/// Cartão estilo widget (sem vidro): painel, gradiente leve do tint e borda a 8%.
extension View {
    func heroCard(tint: Color, radius: CGFloat = 20) -> some View {
        self
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [tint.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .center))
                .allowsHitTesting(false))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }
}

/// Ficha flutuante de SF Symbol em quadrado colorido.
private struct HeroChip: View {
    let symbol: String
    let tint: Color
    let size: CGFloat

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .strokeBorder(.white.opacity(0.3), lineWidth: 0.8))
            .shadow(color: tint.opacity(0.4), radius: 8, y: 4)
    }
}

private struct HeroBob: ViewModifier {
    let enabled: Bool
    let phase: Double
    func body(content: Content) -> some View {
        if enabled {
            content.phaseAnimator([false, true]) { v, up in
                v.offset(y: up ? -5 : 5).rotationEffect(.degrees(up ? 3 : -3))
            } animation: { _ in .easeInOut(duration: 2.2 + phase * 0.3) }
        } else {
            content
        }
    }
}

/// Estado vazio/inicial: ilustração em camadas, frase curta e botão principal grande.
struct FinderHero: View {
    let module: Module
    let chips: [(symbol: String, tint: Color)]
    let title: String
    let message: String
    var buttonTitle: String? = nil
    var buttonSymbol: String = "magnifyingglass"
    var buttonDisabled = false
    var action: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var intro = HeroIntroState()

    private let slots: [(x: CGFloat, y: CGFloat, size: CGFloat)] = [(-112, -34, 44), (116, -40, 40), (0, -92, 36)]

    var body: some View {
        // Janela baixa: a versão compacta (sem ilustração) entra no lugar, nada fica cortado.
        ViewThatFits(in: .vertical) {
            hero(compact: false)
            hero(compact: true)
            ScrollView { hero(compact: true).padding(.vertical, 12) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { intro.out = true }
    }

    @ViewBuilder
    private func hero(compact: Bool) -> some View {
        VStack(spacing: compact ? 12 : 16) {
            if compact {
                ModuleIcon(module: module, size: 64)
            } else {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [module.tint.opacity(0.28), module.tint.opacity(0.08), .clear],
                                         center: .center, startRadius: 10, endRadius: 150))
                    .frame(width: 300, height: 300)
                ForEach(0..<2, id: \.self) { i in
                    Circle()
                        .strokeBorder(module.tint.opacity(0.22 - Double(i) * 0.08), lineWidth: 1.2)
                        .frame(width: 150 + CGFloat(i) * 56, height: 150 + CGFloat(i) * 56)
                }
                ForEach(0..<min(chips.count, slots.count), id: \.self) { i in
                    let s = slots[i]
                    HeroChip(symbol: chips[i].symbol, tint: chips[i].tint, size: s.size)
                        .drawingGroup()
                        .modifier(HeroBob(enabled: !reduceMotion, phase: Double(i)))
                        .scaleEffect(intro.out ? 1 : 0.3)
                        .opacity(intro.out ? 1 : 0)
                        .offset(x: intro.out ? s.x : 0, y: intro.out ? s.y : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.65)
                            .delay(0.1 + Double(i) * 0.07), value: intro.out)
                }
                ModuleIcon(module: module, size: 92)
            }
            .frame(width: 300, height: 220)
            .allowsHitTesting(false)
            }

            VStack(spacing: 8) {
                Text(title).font(.system(size: 28, weight: .bold, design: .rounded))
                Text(message).font(.title3).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 520)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let buttonTitle {
                Button(action: action) {
                    Label(buttonTitle, systemImage: buttonSymbol)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 14).padding(.vertical, 4)
                }
                .finderPrimaryAction()
                .controlSize(.large)
                .disabled(buttonDisabled)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

final class HeroIntroState: ObservableObject { @Published var out = false }

/// Carregando: cartão com ícone do módulo, número grande e barra de progresso.
struct FinderProgressCard<Extra: View>: View {
    let module: Module
    let title: String
    let bytes: Int64
    let bytesCaption: String
    var fraction: Double? = nil
    let detail: String
    let path: String
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        HStack(spacing: 18) {
            ModuleIcon(module: module, size: 56)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if bytes > 0 {
                        CountingBytes(bytes: bytes)
                            .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.gradient)
                        Text(bytesCaption).font(.callout).foregroundStyle(.secondary)
                    } else {
                        Text(title).font(.system(size: 22, weight: .bold, design: .rounded))
                    }
                }
                if let fraction {
                    ProgressView(value: fraction).tint(module.tint)
                } else {
                    ProgressView().progressViewStyle(.linear).tint(module.tint)
                }
                Text(detail).font(.callout.weight(.medium)).monospacedDigit().lineLimit(1)
                if !path.isEmpty {
                    Text(path).font(.caption.monospaced()).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            extra()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroCard(tint: module.tint)
    }
}

/// Cartão de destaque dos resultados: número grande, legenda e conteúdo à direita.
struct FinderStatCard<Trailing: View>: View {
    let module: Module
    let bytes: Int64
    let caption: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 16) {
            ModuleIcon(module: module, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                CountingBytes(bytes: bytes)
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.gradient)
                    .lineLimit(1)
                Text(caption).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(16)
        .heroCard(tint: module.tint)
    }
}

/// Ícone de arquivo dentro de um quadrado suave, para as linhas arejadas.
struct FileIconTile: View {
    let image: NSImage
    let tint: Color
    var body: some View {
        Image(nsImage: image).resizable().interpolation(.high)
            .padding(6)
            .frame(width: 42, height: 42)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

extension View {
    /// Botão principal; nos renders sem janela o vidro lava a imagem inteira, então usa o estilo simples.
    @ViewBuilder
    func finderPrimaryAction() -> some View {
        if ProcessInfo.processInfo.environment["FILEDIET_RENDER_SIZE"] != nil {
            self.buttonStyle(.borderedProminent).tint(Theme.green)
        } else {
            self.primaryActionStyle()
        }
    }
}
