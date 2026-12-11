import AppKit
import SwiftUI

/// Abas do módulo.
enum UninstallerSection: String, CaseIterable, Identifiable, Sendable {
    case apps, extensions, history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apps: "Apps"
        case .extensions: "Extensões"
        case .history: "Histórico"
        }
    }

    var symbol: String {
        switch self {
        case .apps: "app.badge.checkmark"
        case .extensions: "puzzlepiece.extension"
        case .history: "clock.arrow.circlepath"
        }
    }
}

// MARK: - Histórico

@MainActor
final class RemovalLogModel: ObservableObject {
    @Published var entries: [RemovalEntry] = []
    /// Itens (entrada + caminho) que ainda estão na Lixeira.
    @Published private(set) var inTrash: Set<String> = []
    @Published var loaded = false
    @Published var message: String?
    @Published var messageIsError = false
    @Published var expanded: Set<UUID> = []

    func toggleExpanded(_ e: RemovalEntry) {
        if expanded.contains(e.id) { expanded.remove(e.id) } else { expanded.insert(e.id) }
    }

    let url: URL
    let trash: String

    init(url: URL = RemovalLog.defaultURL, trash: String = RemovalLog.defaultTrash) {
        self.url = url
        self.trash = trash
    }

    private static func key(_ e: RemovalEntry, _ path: String) -> String { e.id.uuidString + "|" + path }

    func isInTrash(_ e: RemovalEntry, _ path: String) -> Bool { inTrash.contains(Self.key(e, path)) }

    /// Verdadeiro nos dados de mentira do SelfTest: `reload` não troca por leitura do disco.
    private var fixed = false

    func reload() async {
        guard !fixed else { return }
        let url = self.url, trash = self.trash
        let result = await Task.detached(priority: .userInitiated) { () -> ([RemovalEntry], Set<String>) in
            let list = RemovalLog.load(from: url)
            var found = Set<String>()
            for e in list {
                for p in e.paths where RemovalLog.trashedCopy(of: p, in: trash, since: e.date) != nil {
                    found.insert(RemovalLog.keyString(e, p))
                }
            }
            return (list, found)
        }.value
        entries = result.0
        inTrash = result.1
        loaded = true
    }

    /// Registra uma remoção. Não faz nada se nada foi movido.
    func record(app: String, action: RemovalAction, paths: [String], bytes: Int64) {
        guard !paths.isEmpty else { return }
        let entry = RemovalEntry(app: app, action: action, paths: paths, bytes: bytes)
        let url = self.url
        entries = RemovalLog.append(entry, to: url)
        for p in paths { inTrash.insert(Self.key(entry, p)) }
    }

    func restore(_ e: RemovalEntry, path: String) {
        let r = RemovalLog.restore(original: path, trash: trash, since: e.date)
        apply(r, name: (path as NSString).lastPathComponent, entry: e, path: path)
    }

    func restoreAll(_ e: RemovalEntry) {
        var ok = 0, busy = 0, gone = 0, failed = 0
        for p in e.paths where isInTrash(e, p) {
            switch RemovalLog.restore(original: p, trash: trash, since: e.date) {
            case .restored: ok += 1; inTrash.remove(Self.key(e, p))
            case .destinationBusy: busy += 1
            case .notInTrash: gone += 1; inTrash.remove(Self.key(e, p))
            case .failed: failed += 1
            }
        }
        var parts: [String] = []
        if ok > 0 { parts.append("\(ok) item(ns) de volta ao lugar") }
        if busy > 0 { parts.append("\(busy) não voltou: já existe algo no local original") }
        if gone > 0 { parts.append("\(gone) não está mais na Lixeira") }
        if failed > 0 { parts.append("\(failed) com erro") }
        message = parts.isEmpty ? "Nada para colocar de volta." : parts.joined(separator: " · ") + "."
        messageIsError = busy + failed + gone > 0 && ok == 0
    }

    private func apply(_ r: RestoreResult, name: String, entry: RemovalEntry, path: String) {
        switch r {
        case .restored:
            inTrash.remove(Self.key(entry, path))
            message = "“\(name)” voltou ao lugar original."
            messageIsError = false
        case .destinationBusy:
            message = "“\(name)” não voltou: já existe algo no local original. Mova ou renomeie o que está lá e tente de novo."
            messageIsError = true
        case .notInTrash:
            inTrash.remove(Self.key(entry, path))
            message = "“\(name)” não está mais na Lixeira."
            messageIsError = true
        case .failed(let why):
            message = "Não foi possível colocar “\(name)” de volta: \(why)"
            messageIsError = true
        }
    }

    /// Só para o SelfTest: histórico de mentira, sem tocar no disco.
    func loadDemo(_ list: [RemovalEntry], inTrash keys: [(Int, Int)]) {
        fixed = true
        entries = list
        inTrash = Set(keys.map { Self.key(list[$0.0], list[$0.0].paths[$0.1]) })
        loaded = true
    }
}

extension RemovalLog {
    nonisolated static func keyString(_ e: RemovalEntry, _ path: String) -> String { e.id.uuidString + "|" + path }
}

// MARK: - Extensões

@MainActor
final class ExtensionsModel: ObservableObject {
    @Published var items: [ExtensionItem] = []
    @Published var loading = false
    @Published var loaded = false
    @Published var filter: ExtensionKind?
    @Published var query = ""
    @Published var busy = false
    @Published var message: String?
    @Published var messageIsError = false

    let history: RemovalLogModel

    init(history: RemovalLogModel) { self.history = history }

    func loadIfNeeded() async {
        if !loaded && !loading { await reload() }
    }

    func reload() async {
        guard !loading else { return }
        loading = true
        items = await Task.detached(priority: .userInitiated) { ExtensionScanner.scan() }.value
        loading = false
        loaded = true
    }

    /// Só para o SelfTest: varredura de verdade (somente leitura), feita na hora.
    func loadNow() {
        items = ExtensionScanner.scan()
        loaded = true
    }

    var visible: [ExtensionItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return items.filter { i in
            if let f = filter, i.kind != f { return false }
            if !q.isEmpty, !i.name.localizedCaseInsensitiveContains(q), !i.owner.localizedCaseInsensitiveContains(q) { return false }
            return true
        }
    }

    func count(_ kind: ExtensionKind) -> Int { items.filter { $0.kind == kind }.count }

    func isBrowserRunning(_ item: ExtensionItem) -> Bool {
        guard let id = item.browserBundleID else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { !$0.isTerminated }.isEmpty
    }

    /// Navegadores abertos que têm extensões listadas.
    var runningBrowsers: [String] {
        var names: [String] = []
        for i in items where i.kind == .browser && isBrowserRunning(i) && !names.contains(i.owner) { names.append(i.owner) }
        return names
    }

    func trash(_ item: ExtensionItem) {
        guard !busy, item.removable else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard item.path.hasPrefix(home + "/Library/"), !FileOps.isProtected(item.path) else {
            message = "Este item fica fora da sua pasta pessoal e não pode ser removido daqui."
            messageIsError = true
            return
        }
        var text = "• \(item.name)\(item.version.map { " \($0)" } ?? "") — \(formatBytes(item.size))\n  \(item.owner)"
        if item.kind == .browser {
            text += "\n\nRemover a pasta pode fazer o navegador reinstalar a extensão ou marcá-la como corrompida. "
                + "O jeito mais limpo é removê-la dentro do próprio navegador."
            if isBrowserRunning(item) {
                text += "\n\n\(item.owner) está aberto: a extensão só some depois de reiniciar o navegador."
            }
        }
        text += "\n\nO item vai para a Lixeira."
        guard FileOps.confirm(title: "Remover a extensão “\(item.name)”?", message: text) else { return }

        busy = true
        let path = item.path
        Task {
            let r = await Task.detached(priority: .userInitiated) { FileOps.trash([path]) }.value
            busy = false
            if r.moved.isEmpty {
                message = "Não foi possível remover “\(item.name)”: \(r.failed.first?.reason ?? "erro desconhecido")."
                messageIsError = true
                return
            }
            items.removeAll { $0.id == item.id }
            history.record(app: item.name, action: .extension, paths: r.moved, bytes: r.freed)
            if item.kind == .browser, isBrowserRunning(item) {
                message = "“\(item.name)” foi para a Lixeira. Reinicie o \(item.owner): enquanto ele estiver aberto, a extensão continua carregada."
            } else {
                message = "“\(item.name)” foi para a Lixeira (\(formatBytes(r.freed)))."
            }
            messageIsError = false
        }
    }
}
