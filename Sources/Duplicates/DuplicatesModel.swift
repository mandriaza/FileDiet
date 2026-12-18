import AppKit
import SwiftUI

enum DuplicatesMode: String, CaseIterable, Identifiable, Sendable {
    case files, versions, photos
    var id: String { rawValue }
    var title: String {
        switch self {
        case .files: "Arquivos idênticos"
        case .versions: "Versões repetidas"
        case .photos: "Fotos semelhantes"
        }
    }
}

enum DuplicatesPhase: Equatable, Sendable {
    case idle, scanning, done, cancelled
}

/// Quão parecidas duas fotos precisam ser para entrar no mesmo grupo.
enum PhotoSimilarity: Int, CaseIterable, Identifiable, Sendable {
    case high, medium, low
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .high: "Quase iguais"
        case .medium: "Parecidas"
        case .low: "Mais soltas"
        }
    }
    /// Distância máxima da impressão digital do Vision (0 = idênticas).
    var threshold: Float {
        switch self {
        case .high: 0.15
        case .medium: 0.25
        case .low: 0.38
        }
    }
    var help: String {
        switch self {
        case .high: "Cópias, versões redimensionadas ou recomprimidas da mesma foto."
        case .medium: "Também fotos em sequência (rajadas) e pequenos recortes ou edições."
        case .low: "Cenas parecidas. Confira cada grupo: pode juntar fotos diferentes."
        }
    }
}

@MainActor
final class DuplicatesModel: ObservableObject {
    static let sizeOptions: [(label: String, bytes: Int64)] = [
        ("100 KB", 100_000), ("1 MB", 1_000_000), ("10 MB", 10_000_000), ("100 MB", 100_000_000),
    ]

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    static var defaultFileRoots: [URL] { [home] }
    static var defaultPhotoRoots: [URL] {
        ["Pictures", "Desktop", "Downloads"].map { home.appendingPathComponent($0) }
    }

    // Opções
    @Published var mode: DuplicatesMode = .files
    @Published var fileRoots: [URL] = DuplicatesModel.defaultFileRoots
    @Published var photoRoots: [URL] = DuplicatesModel.defaultPhotoRoots
    @Published var minSize: Int64 = 1_000_000
    @Published var versionMinSize: Int64 = 100_000_000
    @Published var similarity: PhotoSimilarity = .high {
        didSet { if oldValue != similarity { regroupPhotos() } }
    }

    // Estado da varredura (do modo em andamento)
    @Published private(set) var phase: DuplicatesPhase = .idle
    @Published private(set) var scanningMode: DuplicatesMode = .files
    @Published private(set) var stage = ""
    @Published private(set) var done = 0
    @Published private(set) var total = 0
    @Published private(set) var current = ""
    @Published private(set) var denied = 0
    @Published private(set) var truncated = false
    @Published private(set) var seconds: Double = 0

    // Resultados
    @Published private(set) var fileGroups: [DupGroup] = []
    @Published private(set) var photoGroups: [DupGroup] = []
    @Published private(set) var versionGroups: [DupGroup] = []
    @Published private var versionSelection: Set<String> = []
    @Published private(set) var scannedModes: Set<DuplicatesMode> = []
    private var photoData: PhotoScanData?
    /// Fotos já enviadas para a Lixeira: não voltam ao reagrupar em outro nível de semelhança.
    private var removedPhotos: Set<String> = []
    @Published private var fileSelection: Set<String> = []
    @Published private var photoSelection: Set<String> = []

    // Remoção
    @Published private(set) var trashing = false
    @Published var resultMessage: String?
    @Published var resultIsWarning = false
    /// Cópias que mudaram (ou sumiram) depois da varredura e por isso saíram da seleção na última remoção.
    @Published private(set) var changedSinceScan = 0

    private var scanTask: Task<Void, Never>?
    private var scanGeneration = 0
    private var iconCache: [String: NSImage] = [:]
    private var quickLook: Process?

    init() {}

    // MARK: Estado por modo

    var isScanning: Bool { phase == .scanning }

    var roots: [URL] {
        get { mode == .photos ? photoRoots : fileRoots }
        set { if mode == .photos { photoRoots = newValue } else { fileRoots = newValue } }
    }

    var groups: [DupGroup] {
        switch mode {
        case .files: fileGroups
        case .versions: versionGroups
        case .photos: photoGroups
        }
    }

    var selection: Set<String> {
        get {
            switch mode {
            case .files: fileSelection
            case .versions: versionSelection
            case .photos: photoSelection
            }
        }
        set {
            switch mode {
            case .files: fileSelection = newValue
            case .versions: versionSelection = newValue
            case .photos: photoSelection = newValue
            }
        }
    }

    /// O modo atual já foi escaneado pelo menos uma vez.
    var hasScannedCurrentMode: Bool { scannedModes.contains(mode) }

    var totalReclaimable: Int64 { groups.reduce(0) { $0 + $1.reclaimable } }
    var totalCopies: Int { groups.reduce(0) { $0 + $1.files.count - 1 } }
    /// Cópias que são clones APFS da cópia que fica: apagá-las não libera espaço (já não entram em `totalReclaimable`).
    var totalSharedCopies: Int { groups.reduce(0) { $0 + $1.sharedCopies } }
    /// Texto sugerido para a tela quando `totalSharedCopies > 0`; nil caso contrário.
    var sharedNote: String? {
        let n = totalSharedCopies
        guard n > 0 else { return nil }
        return n == 1 ? "1 cópia é um clone (compartilha o espaço com outra): apagá-la não libera espaço."
                      : "\(n) cópias são clones (compartilham o espaço com outra): apagá-las não libera espaço."
    }

    // MARK: Pastas

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Adicionar"
        panel.message = mode != .photos ? "Escolha as pastas onde procurar arquivos repetidos."
                                       : "Escolha as pastas com fotos para comparar."
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !roots.contains(url) { roots.append(url) }
    }

    func removeFolder(_ url: URL) {
        roots.removeAll { $0 == url }
    }

    func resetFolders() {
        roots = mode != .photos ? DuplicatesModel.defaultFileRoots : DuplicatesModel.defaultPhotoRoots
    }

    static func abbreviate(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    // MARK: Varredura

    func startScan() {
        if FolderAccess.needsAsking { FolderAccess.ask { [weak self] in self?.startScan() }; return }
        guard !trashing, !roots.isEmpty else { return }
        scanTask?.cancel()
        scanGeneration += 1
        let gen = scanGeneration
        let scanMode = mode
        scanningMode = scanMode
        resultMessage = nil
        stage = "Preparando"
        done = 0; total = 0; current = ""; denied = 0; seconds = 0; truncated = false
        phase = .scanning
        if scanMode == .files {
            fileGroups = []; fileSelection = []
        } else if scanMode == .versions {
            versionGroups = []; versionSelection = []
        } else {
            photoGroups = []; photoSelection = []; photoData = nil; removedPhotos = []
        }

        let stream = switch scanMode {
        case .files: DuplicatesScanner.scanFiles(roots: roots, minSize: minSize)
        case .versions: DuplicatesScanner.scanVersions(roots: roots, minSize: versionMinSize)
        case .photos: DuplicatesScanner.scanPhotos(roots: roots)
        }
        scanTask = Task { [weak self] in
            for await event in stream {
                guard let self, gen == self.scanGeneration, !Task.isCancelled else { return }
                self.handle(event, mode: scanMode)
            }
            if let self, gen == self.scanGeneration, self.phase == .scanning { self.phase = .cancelled }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        scanGeneration += 1
        if phase == .scanning { phase = .cancelled }
    }

    private func handle(_ event: DupEvent, mode scanMode: DuplicatesMode) {
        switch event {
        case let .progress(stage, done, total, current):
            self.stage = stage; self.done = done; self.total = total; self.current = current
        case let .group(files) where scanMode == .versions:
            // Versões têm conteúdo diferente: nada vem marcado; a mais recente é sugerida para ficar.
            versionGroups.append(DupGroup(id: versionGroups.count, files: files, photos: false, newest: true))
        case let .group(files):
            let g = DupGroup(id: fileGroups.count, files: files, photos: false)
            fileGroups.append(g)
            // Idênticos: tudo menos o mais antigo já vem marcado.
            fileSelection.formUnion(files.map(\.path).filter { $0 != g.keeper.path })
        case let .photos(data):
            photoData = data
            regroupPhotos()
        case let .finished(_, denied, truncated, cancelled, seconds):
            self.denied = denied
            self.truncated = truncated
            self.seconds = seconds
            if scanMode == .versions {
                versionGroups = versionGroups.sorted { $0.reclaimable > $1.reclaimable }
                    .enumerated().map { DupGroup(id: $0.offset, files: $0.element.files, photos: false, newest: true) }
            }
            if scanMode == .files {
                fileGroups = fileGroups.sorted { $0.reclaimable > $1.reclaimable }
                    .enumerated().map { DupGroup(id: $0.offset, files: $0.element.files, photos: false) }
            }
            if !cancelled { scannedModes.insert(scanMode) }
            phase = cancelled ? .cancelled : .done
        }
    }

    private func regroupPhotos() {
        guard let data = photoData else { return }
        let removed = removedPhotos
        let all = DuplicatesScanner.groupPhotos(data, threshold: similarity.threshold).compactMap { g -> DupGroup? in
            let left = g.files.filter { !removed.contains($0.path) }
            return left.count > 1 ? DupGroup(id: g.id, files: left, photos: true) : nil
        }
        photoGroups = all
        // Mantém só marcações que ainda existem e deixa sempre uma foto sem marcar por grupo.
        let valid = Set(all.flatMap { $0.files.map(\.path) })
        photoSelection = photoSelection.intersection(valid)
        for g in all where g.files.allSatisfy({ photoSelection.contains($0.path) }) {
            photoSelection.remove(g.keeper.path)
        }
    }

    // MARK: Seleção

    func isSelected(_ f: DupFile) -> Bool { selection.contains(f.path) }

    /// Marca ou desmarca uma cópia. Nunca deixa um grupo sem nenhuma cópia fora da seleção.
    func toggle(_ f: DupFile, in group: DupGroup) {
        var s = selection
        if s.contains(f.path) {
            s.remove(f.path)
        } else {
            let others = group.files.filter { $0.path != f.path && !s.contains($0.path) }
            guard !others.isEmpty else {
                resultIsWarning = true
                resultMessage = "Mantenha pelo menos uma cópia em cada grupo."
                return
            }
            s.insert(f.path)
        }
        resultMessage = nil
        selection = s
    }

    /// Marca, em todos os grupos, tudo menos a cópia sugerida.
    func selectAllButKeepers() {
        selection = Set(groups.flatMap { g in g.files.map(\.path).filter { $0 != g.keeper.path } })
        resultMessage = nil
    }

    func clearSelection() { selection = [] }

    var selectedFiles: [DupFile] {
        groups.flatMap { $0.files }.filter { selection.contains($0.path) }
    }
    /// Espaço realmente liberado pela seleção atual (clones que dividem blocos não contam).
    var selectedBytes: Int64 { groups.reduce(0) { $0 + $1.freed(removing: selection) } }
    /// Cópias marcadas que são clones: vão para a Lixeira, mas não liberam espaço.
    var selectedSharedCount: Int { groups.reduce(0) { acc, g in acc + g.files.filter { selection.contains($0.path) && $0.sharesStorage }.count } }

    // MARK: Remoção

    /// O arquivo continua como na varredura? (existe, mesmo tamanho e mesma data de modificação)
    private static func unchanged(_ f: DupFile) -> Bool {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let v = try? URL(fileURLWithPath: f.path).resourceValues(forKeys: keys),
              v.isRegularFile == true else { return false }
        return Int64(v.fileSize ?? -1) == f.size && v.contentModificationDate == f.modified
    }

    /// Reconfere o disco antes de apagar: tira da seleção as cópias que mudaram ou sumiram desde a varredura
    /// e, se nenhuma cópia mantida de um grupo continua igual à da varredura, cancela a marcação do grupo
    /// (não há mais como garantir que sobrou um idêntico). Devolve quantas marcações caíram.
    private func dropStaleSelections() -> Int {
        var dropped = 0
        var sel = selection
        for g in groups {
            let marked = g.files.filter { sel.contains($0.path) }
            guard !marked.isEmpty else { continue }
            let keptOK = g.files.contains { !sel.contains($0.path) && DuplicatesModel.unchanged($0) }
            for f in marked where !keptOK || !DuplicatesModel.unchanged(f) {
                sel.remove(f.path)
                dropped += 1
            }
        }
        if dropped > 0 { selection = sel }
        return dropped
    }

    func trashSelected() {
        guard !selectedFiles.isEmpty, !trashing else { return }
        changedSinceScan = 0
        let stale = dropStaleSelections()
        changedSinceScan = stale
        let chosen = selectedFiles
        guard !chosen.isEmpty else {
            resultIsWarning = true
            resultMessage = stale == 1 ? "1 arquivo mudou desde a busca e saiu da seleção. Nada foi movido; procure de novo."
                                       : "\(stale) arquivos mudaram desde a busca e saíram da seleção. Nada foi movido; procure de novo."
            return
        }

        // Confere de novo que cada grupo mantém uma cópia que ainda existe no disco.
        let fm = FileManager.default
        for g in groups {
            let kept = g.files.filter { !selection.contains($0.path) }
            guard kept.contains(where: { fm.fileExists(atPath: $0.path) }) else {
                resultIsWarning = true
                resultMessage = "Em um dos grupos nenhuma cópia mantida existe mais no disco. Procure de novo."
                return
            }
        }

        let bytes = selectedBytes
        let names = chosen.prefix(6).map { "• \($0.name) (\(DuplicatesModel.abbreviate($0.folder)))" }.joined(separator: "\n")
        let more = chosen.count > 6 ? "\n… e mais \(chosen.count - 6)" : ""
        let what = switch mode { case .files: "cópia"; case .versions: "versão"; case .photos: "foto" }
        let whats = mode == .versions ? "versões" : what + "s"
        let title = chosen.count == 1 ? "Mover 1 \(what) para a Lixeira?" : "Mover \(chosen.count) \(whats) para a Lixeira?"
        let message = """
        \(formatBytes(bytes)) serão liberados. \(selectedSharedCount > 0 ? "Clones não liberam espaço, mas ficam na Lixeira. " : "")Em cada grupo, pelo menos uma \(what) fica no lugar.

        \(names)\(more)

        Os arquivos podem ser recuperados da Lixeira até você esvaziá-la.
        """
        guard FileOps.confirm(title: title, message: message) else { return }

        // Última checagem, já depois da confirmação (o diálogo pode ter ficado aberto um tempo).
        let late = dropStaleSelections()
        changedSinceScan += late
        let finalChosen = selectedFiles
        guard !finalChosen.isEmpty else {
            resultIsWarning = true
            resultMessage = "Os arquivos mudaram desde a busca. Nada foi movido; procure de novo."
            return
        }

        trashing = true
        let finalBytes = selectedBytes // já sem clones que dividem blocos
        let paths = finalChosen.map(\.path)
        let trashedMode = mode
        Task {
            let result = await Task.detached(priority: .userInitiated) { FileOps.trash(paths) }.value
            let moved = Set(result.moved)
            applyTrashed(moved, mode: trashedMode)
            trashing = false
            let n = result.moved.count
            let count = n == 1 ? "1 arquivo" : "\(n) arquivos"
            let skipped = changedSinceScan
            let skippedNote = skipped == 0 ? ""
                : skipped == 1 ? " 1 arquivo mudou desde a busca e foi deixado de fora."
                               : " \(skipped) arquivos mudaram desde a busca e foram deixados de fora."
            if result.failed.isEmpty {
                resultIsWarning = skipped > 0
                resultMessage = "\(formatBytes(finalBytes)) liberados: \(count) na Lixeira.\(skippedNote)"
            } else {
                resultIsWarning = true
                let first = result.failed.first.map { "\(($0.path as NSString).lastPathComponent): \($0.reason)" } ?? ""
                resultMessage = "\(formatBytes(result.freed)) liberados (\(count)). "
                    + "\(result.failed.count) não puderam ser movidos — \(first).\(skippedNote)"
            }
        }
    }

    private func applyTrashed(_ moved: Set<String>, mode m: DuplicatesMode) {
        func prune(_ groups: [DupGroup], photos: Bool, newest: Bool = false) -> [DupGroup] {
            groups.compactMap { g in
                let left = g.files.filter { !moved.contains($0.path) }
                return left.count > 1 ? DupGroup(id: g.id, files: left, photos: photos, newest: newest) : nil
            }
        }
        if m == .versions {
            versionGroups = prune(versionGroups, photos: false, newest: true)
            versionSelection.subtract(moved)
        } else if m == .files {
            fileGroups = prune(fileGroups, photos: false)
            fileSelection.subtract(moved)
        } else {
            removedPhotos.formUnion(moved)
            photoGroups = prune(photoGroups, photos: true)
            photoSelection.subtract(moved)
        }
    }

    // MARK: Utilidades de linha

    func quickLook(_ f: DupFile) {
        quickLook?.terminate()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
        p.arguments = ["-p", f.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        quickLook = p
    }

    func icon(for f: DupFile) -> NSImage {
        if let i = iconCache[f.path] { return i }
        let i = NSWorkspace.shared.icon(forFile: f.path)
        iconCache[f.path] = i
        return i
    }

    static func sizeLabel(_ bytes: Int64) -> String {
        sizeOptions.first { $0.bytes == bytes }?.label ?? formatBytes(bytes)
    }

    static func count(_ n: Int) -> String {
        n.formatted(.number.locale(Locale(identifier: "pt_BR")))
    }

    private static let absolute: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    static func dateLabel(_ d: Date?) -> String {
        guard let d else { return "Data desconhecida" }
        return absolute.string(from: d)
    }
}
