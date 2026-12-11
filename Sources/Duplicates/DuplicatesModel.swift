import AppKit
import SwiftUI

enum DuplicatesMode: String, CaseIterable, Identifiable, Sendable {
    case files, photos
    var id: String { rawValue }
    var title: String {
        switch self {
        case .files: "Arquivos idênticos"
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

    private var scanTask: Task<Void, Never>?
    private var scanGeneration = 0
    private var iconCache: [String: NSImage] = [:]
    private var quickLook: Process?

    init() {}

    // MARK: Estado por modo

    var isScanning: Bool { phase == .scanning }

    var roots: [URL] {
        get { mode == .files ? fileRoots : photoRoots }
        set { if mode == .files { fileRoots = newValue } else { photoRoots = newValue } }
    }

    var groups: [DupGroup] { mode == .files ? fileGroups : photoGroups }

    var selection: Set<String> {
        get { mode == .files ? fileSelection : photoSelection }
        set { if mode == .files { fileSelection = newValue } else { photoSelection = newValue } }
    }

    /// O modo atual já foi escaneado pelo menos uma vez.
    var hasScannedCurrentMode: Bool { scannedModes.contains(mode) }

    var totalReclaimable: Int64 { groups.reduce(0) { $0 + $1.reclaimable } }
    var totalCopies: Int { groups.reduce(0) { $0 + $1.files.count - 1 } }

    // MARK: Pastas

    func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Adicionar"
        panel.message = mode == .files ? "Escolha as pastas onde procurar arquivos repetidos."
                                       : "Escolha as pastas com fotos para comparar."
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !roots.contains(url) { roots.append(url) }
    }

    func removeFolder(_ url: URL) {
        roots.removeAll { $0 == url }
    }

    func resetFolders() {
        roots = mode == .files ? DuplicatesModel.defaultFileRoots : DuplicatesModel.defaultPhotoRoots
    }

    static func abbreviate(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }

    // MARK: Varredura

    func startScan() {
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
        } else {
            photoGroups = []; photoSelection = []; photoData = nil; removedPhotos = []
        }

        let stream = scanMode == .files
            ? DuplicatesScanner.scanFiles(roots: roots, minSize: minSize)
            : DuplicatesScanner.scanPhotos(roots: roots)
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
    var selectedBytes: Int64 { selectedFiles.reduce(0) { $0 + $1.allocated } }

    // MARK: Remoção

    func trashSelected() {
        let chosen = selectedFiles
        guard !chosen.isEmpty, !trashing else { return }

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

        let bytes = chosen.reduce(0) { $0 + $1.allocated }
        let names = chosen.prefix(6).map { "• \($0.name) (\(DuplicatesModel.abbreviate($0.folder)))" }.joined(separator: "\n")
        let more = chosen.count > 6 ? "\n… e mais \(chosen.count - 6)" : ""
        let what = mode == .files ? "cópia" : "foto"
        let title = chosen.count == 1 ? "Mover 1 \(what) para a Lixeira?" : "Mover \(chosen.count) \(what)s para a Lixeira?"
        let message = """
        \(formatBytes(bytes)) serão liberados. Em cada grupo, pelo menos uma \(what) fica no lugar.

        \(names)\(more)

        Os arquivos podem ser recuperados da Lixeira até você esvaziá-la.
        """
        guard FileOps.confirm(title: title, message: message) else { return }

        trashing = true
        let paths = chosen.map(\.path)
        let trashedMode = mode
        Task {
            let result = await Task.detached(priority: .userInitiated) { FileOps.trash(paths) }.value
            let moved = Set(result.moved)
            applyTrashed(moved, mode: trashedMode)
            trashing = false
            let n = result.moved.count
            let count = n == 1 ? "1 arquivo" : "\(n) arquivos"
            if result.failed.isEmpty {
                resultIsWarning = false
                resultMessage = "\(formatBytes(result.freed)) liberados: \(count) na Lixeira."
            } else {
                resultIsWarning = true
                let first = result.failed.first.map { "\(($0.path as NSString).lastPathComponent): \($0.reason)" } ?? ""
                resultMessage = "\(formatBytes(result.freed)) liberados (\(count)). "
                    + "\(result.failed.count) não puderam ser movidos — \(first)"
            }
        }
    }

    private func applyTrashed(_ moved: Set<String>, mode m: DuplicatesMode) {
        func prune(_ groups: [DupGroup], photos: Bool) -> [DupGroup] {
            groups.compactMap { g in
                let left = g.files.filter { !moved.contains($0.path) }
                return left.count > 1 ? DupGroup(id: g.id, files: left, photos: photos) : nil
            }
        }
        if m == .files {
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
