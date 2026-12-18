import AppKit
import SwiftUI

/// Acesso Total ao Disco. O macOS não tem janela de "Permitir" para ele: a pessoa liga o app nos Ajustes.
/// Para facilitar: tentar ler um arquivo protegido já põe o FileDiet na lista (desligado); os Ajustes abrem
/// direto nela; um guia explica o único clique que falta; o app percebe sozinho quando o acesso chega.
enum FullDiskAccess {
    /// Arquivo que só abre com Acesso Total ao Disco (banco de permissões do usuário).
    static var probePath: String { CleanupCatalog.h("Library/Application Support/com.apple.TCC/TCC.db") }

    /// Lê o arquivo protegido. Também é isso que faz o FileDiet aparecer na lista dos Ajustes.
    static func isGranted() -> Bool {
        guard let h = FileHandle(forReadingAtPath: probePath) else { return false }
        try? h.close()
        return true
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Guia mostrado sobre a janela enquanto a pessoa libera o acesso.
@MainActor
final class FullDiskAccessGuide: ObservableObject {
    static let shared = FullDiskAccessGuide()

    @Published var isShowing = false
    @Published private(set) var granted = FullDiskAccess.isGranted()
    /// Muda a cada vez que o acesso passa a ser concedido (para medir de novo).
    @Published private(set) var grantedCount = 0
    private var poll: Task<Void, Never>?

    /// Abre o guia e os Ajustes, e fica conferindo a cada 2 s (por até 10 min).
    func show() {
        granted = FullDiskAccess.isGranted()
        isShowing = true
        guard !granted else { return }
        FullDiskAccess.openSettings()
        poll?.cancel()
        poll = Task { [weak self] in
            for _ in 0..<300 {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                if FullDiskAccess.isGranted() {
                    self.granted = true
                    self.grantedCount += 1
                    return
                }
            }
        }
    }

    func close() {
        poll?.cancel()
        isShowing = false
    }

    func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
}

struct FullDiskAccessSheet: View {
    @ObservedObject var guide: FullDiskAccessGuide

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: guide.granted ? "checkmark.shield.fill" : "lock.shield")
                    .font(.system(size: 30)).foregroundStyle(Theme.gradient)
                VStack(alignment: .leading, spacing: 2) {
                    Text(guide.granted ? "Acesso liberado" : "Liberar Acesso Total ao Disco").font(.title3.bold())
                    Text(guide.granted ? "O FileDiet já consegue ler todas as pastas. Medindo de novo…"
                                       : "O macOS não deixa nenhum app pedir isso: é você quem liga, uma vez só.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !guide.granted {
                VStack(alignment: .leading, spacing: 10) {
                    step(1, "Os Ajustes do Sistema abriram na lista Acesso Total ao Disco.")
                    step(2, "Ligue a chave do FileDiet. Se ele não estiver na lista, clique em + e escolha o FileDiet em Aplicativos.")
                    step(3, "Se os Ajustes oferecerem \"Sair e Reabrir\", aceite. O FileDiet percebe sozinho quando o acesso chegar.")
                }
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Esperando o acesso…").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                if !guide.granted {
                    Button("Abrir Ajustes de novo") { FullDiskAccess.openSettings() }
                    Button("Mostrar o FileDiet no Finder") { guide.revealApp() }
                }
                Spacer()
                Button(guide.granted ? "Pronto" : "Fechar") { guide.close() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.callout.bold()).frame(width: 22, height: 22)
                .background(Theme.green.opacity(0.18), in: Circle())
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}
