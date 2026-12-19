import AppKit
import SwiftUI

enum LargeFilesSort: String, CaseIterable, Identifiable, Sendable {
    case size, lastUsed, name
    var id: String { rawValue }
    var title: String {
        switch self {
        case .size: "Tamanho"
        case .lastUsed: "Último acesso"
        case .name: "Nome"
        }
    }
}

enum LargeFilesAge: Int, CaseIterable, Identifiable, Sendable {
    case any, sixMonths, oneYear
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .any: "Qualquer data"
        case .sixMonths: "Sem abrir há 6+ meses"
        case .oneYear: "Sem abrir há 1+ ano"
        }
    }
    var cutoff: Date? {
        let cal = Calendar.current
        switch self {
        case .any: return nil
        case .sixMonths: return cal.date(byAdding: .month, value: -6, to: Date())
        case .oneYear: return cal.date(byAdding: .year, value: -1, to: Date())
        }
    }
}

enum LargeFilesPhase: Equatable, Sendable {
    case idle, scanning, done, cancelled
}

/// Motivos para destacar um arquivo como bom candidato a sair.
struct LargeFilesBadges: OptionSet, Sendable {
    let rawValue: Int
    static let installerInDownloads = LargeFilesBadges(rawValue: 1)
    static let duplicate = LargeFilesBadges(rawValue: 2)
}

struct LargeFilesGroup: Identifiable {
    let kind: LargeFilesKind
    let items: [LargeFilesItem]
    var id: Int { kind.rawValue }
    var total: Int64 { items.reduce(0) { $0 + $1.size } }
}

@MainActor
final class LargeFilesModel: ObservableObject {
    static let sizeOptions: [(label: String, bytes: Int64)] = [
        ("50 MB", 50_000_000), ("100 MB", 100_000_000), ("500 MB", 500_000_000), ("1 GB", 1_000_000_000),
    ]

    // Opções da varredura
    @Published var root: URL = FileManager.default.homeDirectoryForCurrentUser
    @Published var minSize: Int64 = 100_000_000
    @Published var includeLibrary = false
    @Published var includeHiddenAndDev = false

    // Estado da varredura
    @Published private(set) var phase: LargeFilesPhase = .idle
    @Published private(set) var checked = 0
    @Published private(set) var currentFolder = ""
    @Published private(set) var denied = 0
    @Published private(set) var seconds: Double = 0
    @Published private(set) var items: [LargeFilesItem] = [] { didSet { invalidate(duplicates: true) } }
    /// Opções da última varredura concluída, para avisar quando mudaram.
    @Published private(set) var scannedMinSize: Int64 = 0

    // Lista
    @Published var sort: LargeFilesSort = .size { didSet { invalidate() } }
    @Published var ascending = false { didSet { invalidate() } }
    @Published var grouped = true
    @Published var kindFilter: LargeFilesKind? { didSet { invalidate() } }
    @Published var age: LargeFilesAge = .any { didSet { invalidate() } }
    @Published var onlyCandidates = false { didSet { invalidate() } }
    @Published var selection: Set<String> = []

    // Remoção
    @Published private(set) var trashing = false
    @Published var resultMessage: String?
    @Published var resultIsWarning = false

    private var duplicateKeys: Set<String> = []
    /// "Ver em Duplicados": ligado pela janela (abre Duplicados conferindo o conteúdo, não só nome e tamanho).
    var showInDuplicates: ((LargeFilesItem) -> Void)?
    private var duplicatesDirty = true
    /// Resultado filtrado e ordenado, guardado até itens, filtros ou ordenação mudarem.
    private struct ListCache {
        var base: [LargeFilesItem]
        var visible: [LargeFilesItem]
        var groups: [LargeFilesGroup]
        var summary: [LargeFilesKind: (count: Int, bytes: Int64)]
    }
    private var cache: ListCache?
    /// Achados que chegaram e ainda não entraram em `items` (entram em lote, no máximo a cada 0,25 s).
    private var pending: [LargeFilesItem] = []
    private var lastFlush = Date.distantPast
    private var scanTask: Task<Void, Never>?
    /// Muda a cada varredura: eventos de uma varredura antiga (já cancelada) são ignorados.
    private var scanGeneration = 0
    private var quickLook: Process?
    private var iconCache: [String: NSImage] = [:]
    private let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path + "/"

    init() {}

    // MARK: Varredura

    var isScanning: Bool { phase == .scanning }

    var rootDisplay: String { LargeFilesModel.abbreviate(root.path) }

    var isHomeRoot: Bool {
        root.standardizedFileURL.path == FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
    }

    func startScan() {
        if FolderAccess.needsAsking { FolderAccess.ask { [weak self] in self?.startScan() }; return }
        guard !trashing else { return }
        scanTask?.cancel()
        scanGeneration += 1
        let gen = scanGeneration
        pending = []
        items = []
        selection = []
        resultMessage = nil
        checked = 0
        denied = 0
        seconds = 0
        currentFolder = root.path
        phase = .scanning
        scannedMinSize = minSize

        let options = LargeFilesScanOptions(root: root, minSize: minSize, includeLibrary: includeLibrary,
                                            includeHiddenAndDev: includeHiddenAndDev)
        scanTask = Task { [weak self] in
            for await event in LargeFilesScanner.scan(options) {
                guard let self, gen == self.scanGeneration, !Task.isCancelled else { return }
                switch event {
                case let .progress(checked, folder, found):
                    self.checked = checked
                    self.currentFolder = folder
                    self.pending.append(contentsOf: found)
                    if !self.pending.isEmpty, Date().timeIntervalSince(self.lastFlush) >= 0.25 { self.flushPending() }
                case let .finished(checked, denied, cancelled, seconds):
                    self.flushPending()
                    self.checked = checked
                    self.denied = denied
                    self.seconds = seconds
                    self.phase = cancelled ? .cancelled : .done
                }
            }
            // Se a tarefa foi cancelada antes do evento final, o stream termina sem ele.
            if let self, gen == self.scanGeneration, self.phase == .scanning { self.phase = .cancelled }
        }
    }

    private func flushPending() {
        lastFlush = Date()
        guard !pending.isEmpty else { return }
        let batch = pending
        pending = []
        items.append(contentsOf: batch)
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        scanGeneration += 1
        flushPending()
        if phase == .scanning { phase = .cancelled }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = root
        panel.prompt = "Escolher"
        panel.message = "Escolha a pasta onde procurar arquivos grandes."
        if panel.runModal() == .OK, let url = panel.url {
            root = url
        }
    }

    func resetRoot() { root = FileManager.default.homeDirectoryForCurrentUser }

    // MARK: Lista

    private func invalidate(duplicates: Bool = false) {
        cache = nil
        if duplicates { duplicatesDirty = true }
    }

    private func recomputeDuplicates() {
        var counts: [String: Int] = [:]
        for i in items { counts[i.duplicateKey, default: 0] += 1 }
        duplicateKeys = Set(counts.filter { $0.value > 1 }.keys)
        duplicatesDirty = false
    }

    func badges(for item: LargeFilesItem) -> LargeFilesBadges {
        if duplicatesDirty { recomputeDuplicates() }
        var b: LargeFilesBadges = []
        if item.kind == .installer, item.path.hasPrefix(downloads) { b.insert(.installerInDownloads) }
        if duplicateKeys.contains(item.duplicateKey) { b.insert(.duplicate) }
        return b
    }

    /// Calcula uma vez por mudança de itens/filtros/ordenação; os corpos das views só leem o resultado.
    private var lists: ListCache {
        if let cache { return cache }
        let cutoff = age.cutoff
        let base = items.filter { item in
            if let cutoff {
                guard let used = item.lastUsed, used < cutoff else { return false }
            }
            if onlyCandidates, badges(for: item).isEmpty { return false }
            return true
        }
        var list = base
        if let k = kindFilter { list = list.filter { $0.kind == k } }
        let visible = sorted(list)
        let groups = Dictionary(grouping: visible, by: \.kind)
            .map { LargeFilesGroup(kind: $0.key, items: $0.value) }
            .sorted { $0.kind < $1.kind }
        var summary: [LargeFilesKind: (count: Int, bytes: Int64)] = [:]
        for i in base {
            let cur = summary[i.kind] ?? (0, 0)
            summary[i.kind] = (cur.count + 1, cur.bytes + i.size)
        }
        let built = ListCache(base: base, visible: visible, groups: groups, summary: summary)
        cache = built
        return built
    }

    var visibleItems: [LargeFilesItem] { lists.visible }

    var visibleGroups: [LargeFilesGroup] { lists.groups }

    /// Quantidade e tamanho por tipo, respeitando os outros filtros.
    func kindSummary() -> [LargeFilesKind: (count: Int, bytes: Int64)] { lists.summary }

    private func sorted(_ list: [LargeFilesItem]) -> [LargeFilesItem] {
        let asc = ascending
        switch sort {
        case .size:
            return list.sorted { asc ? $0.size < $1.size : $0.size > $1.size }
        case .name:
            return list.sorted {
                let c = $0.name.localizedStandardCompare($1.name)
                return asc ? c == .orderedAscending : c == .orderedDescending
            }
        case .lastUsed:
            // "Crescente" = mais antigos primeiro. Sem data vai para o fim.
            return list.sorted {
                let a = $0.lastUsed ?? .distantFuture, b = $1.lastUsed ?? .distantFuture
                return asc ? a < b : a > b
            }
        }
    }

    func setSort(_ s: LargeFilesSort) {
        if sort == s {
            ascending.toggle()
        } else {
            sort = s
            ascending = (s == .name || s == .lastUsed)
        }
    }

    var totalFound: Int64 { items.reduce(0) { $0 + $1.size } }

    // MARK: Seleção

    func isSelected(_ item: LargeFilesItem) -> Bool { selection.contains(item.path) }

    func toggle(_ item: LargeFilesItem) {
        if selection.contains(item.path) { selection.remove(item.path) } else { selection.insert(item.path) }
    }

    var selectedItems: [LargeFilesItem] { items.filter { selection.contains($0.path) } }
    var selectedBytes: Int64 { selectedItems.reduce(0) { $0 + $1.size } }

    /// Selecionados que não aparecem por causa dos filtros atuais.
    var hiddenSelectedCount: Int {
        let visible = Set(visibleItems.map(\.path))
        return selection.subtracting(visible).count
    }

    func selectAllVisible() { selection.formUnion(visibleItems.map(\.path)) }
    func clearSelection() { selection.removeAll() }

    func selectGroup(_ g: LargeFilesGroup, on: Bool) {
        let paths = g.items.map(\.path)
        if on { selection.formUnion(paths) } else { selection.subtract(paths) }
    }

    func groupState(_ g: LargeFilesGroup) -> Bool? {
        let n = g.items.filter { selection.contains($0.path) }.count
        if n == 0 { return false }
        return n == g.items.count ? true : nil
    }

    // MARK: Ações

    func trashSelected() {
        let chosen = selectedItems
        guard !chosen.isEmpty, !trashing else { return }
        let bytes = chosen.reduce(0) { $0 + $1.size }
        let names = chosen.prefix(6).map { "• \($0.name) (\(formatBytes($0.size)))" }.joined(separator: "\n")
        let more = chosen.count > 6 ? "\n… e mais \(chosen.count - 6)" : ""
        let title = chosen.count == 1 ? "Mover 1 arquivo para a Lixeira?"
                                      : "Mover \(chosen.count) arquivos para a Lixeira?"
        let message = """
        \(formatBytes(bytes)) no total.

        \(names)\(more)

        Os arquivos podem ser recuperados da Lixeira até você esvaziá-la.
        """
        guard FileOps.confirm(title: title, message: message) else { return }

        trashing = true
        let paths = chosen.map(\.path)
        Task {
            let result = await Task.detached(priority: .userInitiated) { FileOps.trash(paths) }.value
            let moved = Set(result.moved)
            items.removeAll { moved.contains($0.path) }
            selection.subtract(moved)
            trashing = false
            if result.failed.isEmpty {
                resultIsWarning = false
                resultMessage = "\(formatBytes(result.freed)) liberados: \(LargeFilesModel.files(result.moved.count)) na Lixeira."
            } else {
                resultIsWarning = true
                let first = result.failed.first.map { "\(($0.path as NSString).lastPathComponent): \($0.reason)" } ?? ""
                resultMessage = "\(formatBytes(result.freed)) liberados (\(LargeFilesModel.files(result.moved.count))). "
                    + "\(result.failed.count) não puderam ser movidos — \(first)"
            }
        }
    }

    func quickLook(_ item: LargeFilesItem) {
        quickLook?.terminate()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
        p.arguments = ["-p", item.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        quickLook = p
    }

    func icon(for item: LargeFilesItem) -> NSImage {
        if let i = iconCache[item.path] { return i }
        let i = NSWorkspace.shared.icon(forFile: item.path)
        iconCache[item.path] = i
        return i
    }

    // MARK: Formatação

    static func sizeLabel(_ bytes: Int64) -> String {
        sizeOptions.first { $0.bytes == bytes }?.label ?? formatBytes(bytes)
    }

    static func files(_ n: Int) -> String { n == 1 ? "1 arquivo" : "\(n) arquivos" }

    static func abbreviate(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.unitsStyle = .full
        return f
    }()

    private static let absolute: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    static func relativeDate(_ d: Date?) -> String {
        guard let d else { return "desconhecido" }
        if Date().timeIntervalSince(d) < 60 { return "agora" }
        return relative.localizedString(for: d, relativeTo: Date())
    }

    static func absoluteDate(_ d: Date?) -> String {
        guard let d else { return "Data desconhecida" }
        return absolute.string(from: d)
    }

    static func count(_ n: Int) -> String {
        n.formatted(.number.locale(Locale(identifier: "pt_BR")))
    }
}
