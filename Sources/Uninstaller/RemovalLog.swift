import Foundation

// Histórico de remoções do Desinstalador: registro em JSON e restauração a partir da Lixeira.
// Lógica sem interface; os caminhos são parâmetros para permitir testes com pastas de mentira.

enum RemovalAction: String, Sendable, CaseIterable {
    case uninstall, reset, leftovers, `extension`

    var title: String {
        switch self {
        case .uninstall: "Desinstalação"
        case .reset: "Reset"
        case .leftovers: "Sobras"
        case .extension: "Extensão"
        }
    }

    var symbol: String {
        switch self {
        case .uninstall: "trash"
        case .reset: "arrow.counterclockwise"
        case .leftovers: "folder.badge.minus"
        case .extension: "puzzlepiece.extension"
        }
    }
}

struct RemovalEntry: Codable, Identifiable, Sendable, Hashable {
    var id: UUID
    var date: Date
    var app: String
    /// Valor bruto de `RemovalAction` (texto, para aceitar tipos futuros sem perder o registro).
    var action: String
    var paths: [String]
    var bytes: Int64

    init(id: UUID = UUID(), date: Date = Date(), app: String, action: RemovalAction, paths: [String], bytes: Int64) {
        self.id = id
        self.date = date
        self.app = app
        self.action = action.rawValue
        self.paths = paths
        self.bytes = bytes
    }

    var kind: RemovalAction? { RemovalAction(rawValue: action) }
}

enum RestoreResult: Equatable, Sendable {
    case restored(String)
    case notInTrash
    case destinationBusy
    case failed(String)
}

enum RemovalLog {
    static let maxEntries = 200

    static var defaultURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/FileDiet/removals.json")
    }

    static var defaultTrash: String {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    /// Lê o histórico, do mais novo para o mais antigo. Arquivo ausente, corrompido ou com entradas
    /// inválidas nunca dá erro: o que não puder ser lido é ignorado.
    static func load(from url: URL = defaultURL) -> [RemovalEntry] {
        guard let data = try? Data(contentsOf: url),
              let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var out: [RemovalEntry] = []
        for raw in array {
            guard JSONSerialization.isValidJSONObject(raw),
                  let d = try? JSONSerialization.data(withJSONObject: raw),
                  let e = try? decoder.decode(RemovalEntry.self, from: d) else { continue }
            out.append(e)
        }
        return out.sorted { $0.date > $1.date }
    }

    /// Se o arquivo existe mas não dá para entender o conteúdo.
    static func isCorrupt(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) as? [Any] == nil
    }

    /// Grava de forma atômica, mantendo só as `maxEntries` mais recentes.
    @discardableResult
    static func save(_ entries: [RemovalEntry], to url: URL = defaultURL) -> Bool {
        let kept = Array(entries.sorted { $0.date > $1.date }.prefix(maxEntries))
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try encoder().encode(kept).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Acrescenta uma entrada. Se o arquivo atual estiver corrompido, guarda uma cópia ao lado antes de recomeçar.
    @discardableResult
    static func append(_ entry: RemovalEntry, to url: URL = defaultURL) -> [RemovalEntry] {
        if isCorrupt(at: url) {
            let backup = url.deletingLastPathComponent().appendingPathComponent("removals.corrompido.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: url, to: backup)
        }
        let all = [entry] + load(from: url)
        save(all, to: url)
        return Array(all.sorted { $0.date > $1.date }.prefix(maxEntries))
    }

    // MARK: - Restauração

    /// Procura na Lixeira o item que veio de `original`. Aceita o nome exato e as variações que o macOS cria
    /// quando já existe um igual ("nome 2", "nome 10.31.05"). Só considera o que entrou depois de `since`.
    static func trashedCopy(of original: String, in trash: String = defaultTrash, since: Date? = nil) -> String? {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: trash) else { return nil }
        let base = (original as NSString).lastPathComponent
        let ext = (base as NSString).pathExtension
        let stem = (base as NSString).deletingPathExtension

        func matches(_ n: String) -> Bool {
            if n == base { return true }
            let nExt = (n as NSString).pathExtension
            guard nExt == ext else { return false }
            let nStem = (n as NSString).deletingPathExtension
            guard nStem.hasPrefix(stem + " ") else { return false }
            let rest = nStem.dropFirst(stem.count + 1)
            return !rest.isEmpty && rest.allSatisfy { $0.isNumber || $0 == "." || $0 == " " }
        }

        var best: (path: String, added: Date)?
        for n in names where matches(n) {
            let full = (trash as NSString).appendingPathComponent(n)
            let added = (try? URL(fileURLWithPath: full).resourceValues(forKeys: [.addedToDirectoryDateKey]))?
                .addedToDirectoryDate ?? .distantPast
            if let since, added != .distantPast, added < since.addingTimeInterval(-120) { continue }
            if best == nil || added > best!.added { best = (full, added) }
        }
        return best?.path
    }

    /// Devolve o item da Lixeira ao caminho original, só se o destino estiver livre.
    static func restore(original: String, trash: String = defaultTrash, since: Date? = nil) -> RestoreResult {
        let fm = FileManager.default
        guard let source = trashedCopy(of: original, in: trash, since: since) else { return .notInTrash }
        // lstat: um link quebrado também ocupa o lugar.
        if (try? fm.attributesOfItem(atPath: original)) != nil || fm.fileExists(atPath: original) {
            return .destinationBusy
        }
        do {
            let parent = (original as NSString).deletingLastPathComponent
            try fm.createDirectory(atPath: parent, withIntermediateDirectories: true)
            try fm.moveItem(atPath: source, toPath: original)
            return .restored(original)
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
