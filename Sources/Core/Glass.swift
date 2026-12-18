import SwiftUI

/// Liquid Glass (macOS 26 ou mais novo), só na camada de controles e navegação (HIG › Materials: nunca na
/// camada de conteúdo). Nos macOS anteriores, cada modificador mantém o visual de antes.
extension View {
    /// Elemento flutuante sobre o conteúdo (faixa de atualização, selo da celebração).
    @ViewBuilder
    func floatingGlass(cornerRadius: CGFloat, fallback: Color = Theme.panel) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(fallback, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    /// Fundo da área de conteúdo que continua por baixo da barra lateral de vidro.
    @ViewBuilder
    func extendsUnderSidebar() -> some View {
        if #available(macOS 26, *) {
            self.backgroundExtensionEffect()
        } else {
            self
        }
    }

    /// Botão de ação principal: vidro com destaque verde no macOS 26, gradiente verde antes.
    @ViewBuilder
    func primaryActionStyle() -> some View {
        // O render sem janela (testes) sai todo em branco com vidro: lá usa o botão antigo.
        if #available(macOS 26, *), ProcessInfo.processInfo.environment["FILEDIET_RENDER_SIZE"] == nil {
            self.buttonStyle(GlassPrimaryButtonStyle())
        } else {
            self.buttonStyle(LegacyPrimaryButtonStyle())
        }
    }
}

/// Vidro com tinta verde aplicada direto (não some em janela inativa, ao contrário do `.glassProminent`).
@available(macOS 26, *)
struct GlassPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 10)
            .glassEffect(.regular.tint(Theme.green).interactive(), in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
