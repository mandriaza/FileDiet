import SwiftUI

/// Boas-vindas na primeira abertura: explica o único pedido importante (Acesso Total ao Disco) antes de
/// qualquer varredura, como pede a HIG › Privacy (tela explicativa antes do pedido do sistema).
/// Some para sempre quando a pessoa libera o acesso ou toca em "Agora não".
@MainActor
final class WelcomeState: ObservableObject {
    static let shared = WelcomeState()
    private static let key = "welcome.done"

    @Published var isShowing: Bool

    private init() {
        isShowing = !UserDefaults.standard.bool(forKey: Self.key) && !FullDiskAccess.isGranted()
    }

    func finish(openGuide: Bool) {
        UserDefaults.standard.set(true, forKey: Self.key)
        isShowing = false
        guard openGuide else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(400)) // deixa a folha fechar antes de abrir o guia
            FullDiskAccessGuide.shared.show()
        }
    }
}

struct WelcomeSheet: View {
    var start: () -> Void
    var later: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            CleanupHeroIcon(size: 72)
            VStack(spacing: 6) {
                Text("Bem-vindo ao FileDiet").font(.title.bold())
                Text("Para achar o espaço perdido em todo o Mac, o FileDiet precisa de uma permissão só.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            VStack(alignment: .leading, spacing: 12) {
                row("lock.shield", "Acesso Total ao Disco",
                    "Deixa medir Downloads, Documentos, Mesa, caches de outros apps e anexos do Mail, sem um pedido para cada pasta.")
                row("hand.raised", "Nada sai sem você",
                    "Escanear só mede. Apagar sempre pede a sua confirmação, e quase tudo vai para a Lixeira.")
                row("arrow.uturn.backward", "Dá para mudar depois",
                    "Sem o acesso, o app funciona com o que o macOS deixa ler e avisa onde falta.")
            }
            .padding(16)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
            HStack {
                Button("Agora não", action: later)
                Spacer()
                Button("Liberar acesso", action: start)
                    .buttonStyle(.borderedProminent).tint(Theme.green)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 480)
    }

    private func row(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.green).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.bold())
                Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
