import Foundation
import UniformTypeIdentifiers

// Motor de varredura do módulo "Grandes e antigos". Não depende de interface: roda fora da main actor
// e entrega o que encontra em lotes por um AsyncStream.

/// Grupos de tipo usados na lista e nos filtros.
enum LargeFilesKind: Int, CaseIterable, Identifiable, Sendable, Comparable {
    case video, installer, archive, audio, document, other

    var id: Int { rawValue }

    static func < (a: LargeFilesKind, b: LargeFilesKind) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .video: "Vídeos"
        case .installer: "Imagens de disco e instaladores"
        case .archive: "Arquivos compactados"
        case .audio: "Áudio"
        case .document: "Documentos"
        case .other: "Outros"
        }
    }

    var shortTitle: String {
        switch self {
        case .video: "Vídeos"
        case .installer: "Instaladores"
        case .archive: "Compactados"
        case .audio: "Áudio"
        case .document: "Documentos"
        case .other: "Outros"
        }
    }

    var symbol: String {
        switch self {
        case .video: "film"
        case .installer: "opticaldiscdrive"
        case .archive: "doc.zipper"
        case .audio: "waveform"
        case .document: "doc.text"
        case .other: "shippingbox"
        }
    }

    private static let installerExtensions: Set<String> = ["dmg", "pkg", "mpkg", "iso", "img", "sparseimage",
                                                           "sparsebundle", "toast", "cdr", "xip"]
    private static let archiveExtensions: Set<String> = ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz",
                                                         "zst", "lz", "lzma", "cab", "sit", "sitx"]
    private static let videoExtensions: Set<String> = ["mkv", "webm", "avi", "flv", "wmv", "m2ts", "mts", "vob",
                                                       "ts", "m4v", "mov", "mp4", "mpg", "mpeg", "3gp"]
    private static let audioExtensions: Set<String> = ["flac", "ogg", "opus", "ape", "wav", "aiff", "aif", "m4a",
                                                       "mp3", "alac", "wma"]
    /// Extensões genéricas que o sistema classifica de forma enganosa (ex.: .bin como arquivo MacBinary).
    private static let genericExtensions: Set<String> = ["bin", "dat", "raw", "img2"]

    /// Classifica pela extensão, com UTType e uma lista de reserva para extensões que o sistema não conhece.
    static func classify(extension ext: String) -> LargeFilesKind {
        let e = ext.lowercased()
        if installerExtensions.contains(e) { return .installer }
        if archiveExtensions.contains(e) { return .archive }
        if videoExtensions.contains(e) { return .video }
        if audioExtensions.contains(e) { return .audio }
        guard !e.isEmpty, !genericExtensions.contains(e), let t = UTType(filenameExtension: e) else { return .other }
        if t.conforms(to: .diskImage) { return .installer }
        if let pkg = UTType("com.apple.installer-package-archive"), t.conforms(to: pkg) { return .installer }
        if t.conforms(to: .movie) || t.conforms(to: .video) { return .video }
        if t.conforms(to: .audio) { return .audio }
        if t.conforms(to: .archive) { return .archive }
        if t.conforms(to: .pdf) || t.conforms(to: .presentation) || t.conforms(to: .spreadsheet)
            || t.conforms(to: .text) || t.conforms(to: .epub)
            || t.conforms(to: UTType("com.microsoft.word.doc") ?? .text)
            || t.conforms(to: UTType("org.openxmlformats.wordprocessingml.document") ?? .text) {
            return .document
        }
        return .other
    }
}

/// Um arquivo grande encontrado.
struct LargeFilesItem: Identifiable, Sendable, Hashable {
    let path: String
    let name: String
    /// Espaço ocupado em disco (tamanho alocado).
    let size: Int64
    /// Tamanho lógico, usado para achar cópias com o mesmo nome e tamanho.
    let logicalSize: Int64
    let accessed: Date?
    let modified: Date?
    let kind: LargeFilesKind

    var id: String { path }

    var folder: String { (path as NSString).deletingLastPathComponent }

    /// Último uso conhecido: o mais recente entre acesso e modificação.
    var lastUsed: Date? {
        switch (accessed, modified) {
        case let (a?, m?): max(a, m)
        case let (a?, nil): a
        case let (nil, m?): m
        default: nil
        }
    }

    /// Chave para detectar cópias: mesmo nome (sem diferenciar maiúsculas) e mesmo tamanho.
    var duplicateKey: String { "\(name.lowercased())|\(logicalSize)" }
}

struct LargeFilesScanOptions: Sendable {
    var root: URL
    var minSize: Int64
    var includeLibrary: Bool
    /// Inclui pastas ocultas e pastas de ferramentas de desenvolvimento.
    var includeHiddenAndDev: Bool
}

enum LargeFilesScanEvent: Sendable {
    case progress(checked: Int, folder: String, found: [LargeFilesItem])
    case finished(checked: Int, denied: Int, cancelled: Bool, seconds: Double)
}

enum LargeFilesScanner {
    /// Pastas de ferramentas que se regeneram sozinhas e cujos arquivos não devem ser apagados um a um.
    static let devFolderNames: Set<String> = ["node_modules", ".git", ".svn", ".hg", "Pods", ".build",
                                              "DerivedData", "__pycache__", ".venv", "venv", ".gradle",
                                              ".tox", "bower_components"]

    /// Caminhos absolutos nunca percorridos (sistema, outros volumes).
    static let systemSkips: Set<String> = ["/System", "/Volumes", "/dev", "/net", "/home", "/private/var/vm",
                                           "/private/var/db", "/Library/Caches"]

    private static let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
                                                 .totalFileAllocatedSizeKey, .fileSizeKey,
                                                 .contentAccessDateKey, .contentModificationDateKey]

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func bump() { lock.lock(); n += 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return n }
    }

    /// Começa a varredura numa tarefa separada. Cancelar a tarefa que consome o stream interrompe a varredura.
    static func scan(_ options: LargeFilesScanOptions) -> AsyncStream<LargeFilesScanEvent> {
        AsyncStream(bufferingPolicy: .unbounded) { continuation in
            let task = Task.detached(priority: .userInitiated) {
                run(options, emit: { continuation.yield($0) })
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Varredura síncrona. Chame fora da main actor. Confere Task.isCancelled periodicamente.
    static func run(_ options: LargeFilesScanOptions, emit: (LargeFilesScanEvent) -> Void) {
        let start = Date()
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        let root = options.root.standardizedFileURL
        let skipLibrary = options.includeLibrary ? nil : home + "/Library"
        let trash = home + "/.Trash"
        let denied = Counter()

        var enumOptions: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
        if !options.includeHiddenAndDev { enumOptions.insert(.skipsHiddenFiles) }

        guard let e = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: enumOptions,
                                    errorHandler: { _, _ in denied.bump(); return true })
        else {
            emit(.finished(checked: 0, denied: 1, cancelled: false, seconds: 0))
            return
        }

        var checked = 0
        var visited = 0
        var found: [LargeFilesItem] = []
        var folder = root.path
        var lastEmit = Date()
        var cancelled = false
        let keySet = Set(keys)

        for case let url as URL in e {
            // Pasta protegida dentro da escolhida: sem Acesso Total ao Disco, pular evita o pedido solto do macOS.
            if url.path != root.path, ProtectedPaths.isBlocked(url.path) {
                e.skipDescendants(); denied.bump(); continue
            }
            visited += 1
            if visited & 0xFF == 0 {
                if Task.isCancelled { cancelled = true; break }
                let now = Date()
                if now.timeIntervalSince(lastEmit) > 0.15 {
                    emit(.progress(checked: checked, folder: folder, found: found))
                    found.removeAll(keepingCapacity: true)
                    lastEmit = now
                }
            }
            guard let v = try? url.resourceValues(forKeys: keySet) else { continue }

            if v.isDirectory == true {
                let path = url.path
                let name = url.lastPathComponent
                if path == skipLibrary || path == trash || systemSkips.contains(path)
                    || (!options.includeHiddenAndDev && devFolderNames.contains(name))
                    || name.hasSuffix(".app") {
                    e.skipDescendants()
                } else {
                    folder = path
                }
                continue
            }

            guard v.isRegularFile == true, v.isSymbolicLink != true else { continue }
            checked += 1
            let allocated = Int64(v.totalFileAllocatedSize ?? v.fileSize ?? 0)
            if allocated >= options.minSize {
                let name = url.lastPathComponent
                found.append(LargeFilesItem(path: url.path, name: name, size: allocated,
                                            logicalSize: Int64(v.fileSize ?? 0),
                                            accessed: v.contentAccessDate, modified: v.contentModificationDate,
                                            kind: LargeFilesKind.classify(extension: url.pathExtension)))
            }
        }

        emit(.progress(checked: checked, folder: folder, found: found))
        emit(.finished(checked: checked, denied: denied.value, cancelled: cancelled,
                       seconds: Date().timeIntervalSince(start)))
    }
}
