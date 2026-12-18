import Foundation

/// Antes do Acesso Total: os 3 pedidos de pasta do macOS (Mesa, Documentos, Downloads), um "Permitir" cada.
/// Ficam salvos para sempre e já cobrem Grandes e antigos, Duplicados e Mapa do disco. Pede uma vez só.
@MainActor
enum FolderAccess {
    private static let key = "folders.asked.v1"
    nonisolated static let folders = ["Desktop", "Documents", "Downloads"]

    static var needsAsking: Bool {
        !UserDefaults.standard.bool(forKey: key) && !FullDiskAccess.isGranted()
    }

    /// Mostra os pedidos (um por vez; cada leitura espera a resposta) e depois segue com `then`.
    static func ask(then: @escaping @MainActor () -> Void) {
        UserDefaults.standard.set(true, forKey: key)
        let home = NSHomeDirectory()
        Task.detached(priority: .userInitiated) {
            for f in folders { _ = try? FileManager.default.contentsOfDirectory(atPath: home + "/" + f) }
            await MainActor.run { then() }
        }
    }
}
