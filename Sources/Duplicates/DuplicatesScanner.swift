import AppKit
import CryptoKit
import Foundation
import ImageIO
@preconcurrency import Vision

// Varredura do módulo Duplicados: arquivos idênticos (tamanho → 64 KB → SHA-256 completo) e fotos
// semelhantes (impressão digital de imagem do Vision). Nada aqui depende da interface.

/// Um arquivo candidato (idêntico ou foto semelhante).
struct DupFile: Identifiable, Sendable, Hashable {
    let path: String
    let name: String
    /// Tamanho lógico (para comparar conteúdo).
    let size: Int64
    /// Espaço ocupado em disco (o que de fato se libera).
    let allocated: Int64
    let modified: Date?
    /// Largura × altura em pixels (só fotos; 0 nas demais).
    var pixels: Int = 0
    var width: Int = 0
    var height: Int = 0
    /// Identificador de clone APFS ("volume:id"): arquivos com a mesma chave compartilham os mesmos blocos.
    /// nil = sem clone (ou o volume não informa).
    var cloneKey: String?
    /// Compartilha blocos com a cópia que fica: mandar este para a Lixeira não libera espaço.
    /// Preenchido pelo grupo, em relação à cópia sugerida para ficar.
    var sharesStorage: Bool = false

    var id: String { path }
    var folder: String { (path as NSString).deletingLastPathComponent }
}

/// Um conjunto de cópias do mesmo conteúdo (ou de fotos parecidas) e qual delas manter.
struct DupGroup: Identifiable, Sendable {
    let id: Int
    let files: [DupFile]
    /// A cópia sugerida para ficar: a mais antiga (idênticos) ou a de maior resolução (fotos).
    let keeper: DupFile

    /// Espaço que de fato se libera apagando tudo menos a cópia sugerida (clones dela não contam).
    var reclaimable: Int64 { freed(removing: Set(files.map(\.path).filter { $0 != keeper.path })) }

    /// Quantas cópias (fora a sugerida) compartilham blocos com a que fica: apagá-las não libera espaço.
    var sharedCopies: Int { files.filter { $0.sharesStorage && $0.path != keeper.path }.count }

    init(id: Int, files: [DupFile], photos: Bool, newest: Bool = false) {
        self.id = id
        let keeper = newest ? DupGroup.newest(files) : DupGroup.chooseKeeper(files, photos: photos)
        self.keeper = keeper
        // Marca os clones da cópia que fica (mesma chave de clone APFS).
        self.files = files.map { f in
            var f = f
            f.sharesStorage = f.path != keeper.path && f.cloneKey != nil && f.cloneKey == keeper.cloneKey
            return f
        }
    }

    /// Espaço liberado ao apagar `removed` deste grupo. Clones APFS dividem blocos: uma família de clones só
    /// libera espaço (uma vez) quando todos os seus membros do grupo vão embora; apagar só parte dela libera 0.
    func freed(removing removed: Set<String>) -> Int64 {
        var total: Int64 = 0
        var families: [String: [DupFile]] = [:]
        for f in files {
            if let k = f.cloneKey { families[k, default: []].append(f) } else if removed.contains(f.path) { total += f.allocated }
        }
        for (_, fam) in families where fam.allSatisfy({ removed.contains($0.path) }) {
            total += fam.map(\.allocated).max() ?? 0
        }
        return total
    }

    /// Versões repetidas: fica a mais recente (a última exportação).
    static func newest(_ files: [DupFile]) -> DupFile {
        files.max { ($0.modified ?? .distantPast) < ($1.modified ?? .distantPast) } ?? files[0]
    }

    static func chooseKeeper(_ files: [DupFile], photos: Bool) -> DupFile {
        files.min { a, b in
            if photos, a.pixels != b.pixels { return a.pixels > b.pixels }
            if photos, a.size != b.size { return a.size > b.size }
            let da = a.modified ?? .distantFuture, db = b.modified ?? .distantFuture
            if da != db { return da < db }
            return a.path.count != b.path.count ? a.path.count < b.path.count : a.path < b.path
        } ?? files[0]
    }
}

struct PhotoEdge: Sendable {
    let a: Int32
    let b: Int32
    let distance: Float
}

/// Resultado da varredura de fotos: as imagens e as distâncias entre as parecidas (para reagrupar
/// em outro nível de semelhança sem escanear de novo).
struct PhotoScanData: Sendable {
    var photos: [DupFile] = []
    var edges: [PhotoEdge] = []
}

enum DupEvent: Sendable {
    case progress(stage: String, done: Int, total: Int, current: String)
    case group([DupFile])
    case photos(PhotoScanData)
    case finished(checked: Int, denied: Int, truncated: Bool, cancelled: Bool, seconds: Double)
}

final class DupCancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    func cancel() { lock.lock(); flag = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return flag }
}

private final class DupCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func bump() { lock.lock(); n += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}

enum DuplicatesScanner {
    private static let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey,
                                                 .totalFileAllocatedSizeKey, .fileSizeKey,
                                                 .contentModificationDateKey]

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp"]
    /// Limite de fotos por varredura (a comparação é quadrática).
    static let maxPhotos = 6000
    /// Distância máxima guardada entre fotos; os níveis de semelhança ficam abaixo dela.
    static let maxEdgeDistance: Float = 0.45
    private static let minPhotoBytes: Int64 = 30_000

    // MARK: Entrada

    static func scanFiles(roots: [URL], minSize: Int64) -> AsyncStream<DupEvent> {
        AsyncStream(bufferingPolicy: .unbounded) { continuation in
            let flag = DupCancelFlag()
            let task = Task.detached(priority: .userInitiated) {
                runFiles(roots: roots, minSize: minSize, flag: flag) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in flag.cancel(); task.cancel() }
        }
    }

    static func scanVersions(roots: [URL], minSize: Int64) -> AsyncStream<DupEvent> {
        AsyncStream(bufferingPolicy: .unbounded) { continuation in
            let flag = DupCancelFlag()
            let task = Task.detached(priority: .userInitiated) {
                runVersions(roots: roots, minSize: minSize, flag: flag) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in flag.cancel(); task.cancel() }
        }
    }

    static func scanPhotos(roots: [URL]) -> AsyncStream<DupEvent> {
        AsyncStream(bufferingPolicy: .unbounded) { continuation in
            let flag = DupCancelFlag()
            let task = Task.detached(priority: .userInitiated) {
                runPhotos(roots: roots, flag: flag) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in flag.cancel(); task.cancel() }
        }
    }

    // MARK: Listagem

    /// Tira pastas que já estão dentro de outra da lista (para não ver o mesmo arquivo duas vezes).
    static func pruned(_ roots: [URL]) -> [URL] {
        let std = roots.map(\.standardizedFileURL)
        return std.filter { r in
            !std.contains { o in o != r && r.path.hasPrefix(o.path.hasSuffix("/") ? o.path : o.path + "/") }
        }
        .reduce(into: [URL]()) { acc, r in if !acc.contains(r) { acc.append(r) } }
    }

    private static func shouldSkipDirectory(path: String, name: String, home: String) -> Bool {
        path == home + "/Library" || path == home + "/.Trash"
            || LargeFilesScanner.systemSkips.contains(path)
            || LargeFilesScanner.devFolderNames.contains(name)
            || name.hasSuffix(".app")
    }

    /// Lista arquivos regulares, sem links, de cada pasta (pulando as de sistema, Library, Lixeira e desenvolvimento).
    private static func enumerate(roots: [URL], flag: DupCancelFlag, denied: DupCounter,
                                  onFile: (URL, URLResourceValues) -> Void,
                                  onFolder: (String) -> Void) -> Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        let keySet = Set(keys)
        for root in pruned(roots) {
            guard let e = fm.enumerator(at: root, includingPropertiesForKeys: keys,
                                        options: [.skipsPackageDescendants, .skipsHiddenFiles],
                                        errorHandler: { _, _ in denied.bump(); return true })
            else { denied.bump(); continue }
            for case let url as URL in e {
                if flag.isCancelled { return false }
                guard let v = try? url.resourceValues(forKeys: keySet) else { continue }
                if v.isDirectory == true {
                    if url.path != root.path, ProtectedPaths.isBlocked(url.path) {
                        e.skipDescendants(); denied.bump(); continue
                    }
                    if shouldSkipDirectory(path: url.path, name: url.lastPathComponent, home: home) {
                        e.skipDescendants()
                    } else {
                        onFolder(url.path)
                    }
                    continue
                }
                guard v.isRegularFile == true, v.isSymbolicLink != true else { continue }
                onFile(url, v)
            }
        }
        return true
    }

    // MARK: Versões repetidas

    /// Nome-base de um arquivo sem as marcas de cópia que o macOS, navegadores e exportadores acrescentam:
    /// "Video(3).mov", "Video (3).mov", "Video copy.mov", "Video cópia 2.mov" → "video.mov".
    /// Números sem parênteses ficam ("Aula 1" e "Aula 2" são arquivos diferentes, não versões).
    static func versionKey(_ name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        var base = (name as NSString).deletingPathExtension.lowercased()
        let marks = [#"\s*\(\d+\)$"#, #"\s*[-_]?\s*(copy|cópia|copia)(\s*\d+)?$"#]
        var changed = true
        while changed {
            changed = false
            for m in marks {
                if let r = base.range(of: m, options: .regularExpression) { base.removeSubrange(r); changed = true }
            }
        }
        base = base.trimmingCharacters(in: .whitespaces)
        return ext.isEmpty ? base : base + "." + ext
    }

    /// Agrupa arquivos da mesma pasta com o mesmo nome-base (`versionKey`), de `minSize` ou mais.
    static func groupVersions(_ files: [DupFile]) -> [[DupFile]] {
        var byKey: [String: [DupFile]] = [:]
        for f in files { byKey[f.folder + "/" + versionKey(f.name), default: []].append(f) }
        return byKey.values.filter { $0.count > 1 }.map { $0.sorted { $0.name < $1.name } }
    }

    static func runVersions(roots: [URL], minSize: Int64, flag: DupCancelFlag, emit: @Sendable (DupEvent) -> Void) {
        let start = Date()
        let denied = DupCounter()
        var files: [DupFile] = []
        var checked = 0
        var folder = ""
        var lastEmit = Date()
        let completed = enumerate(roots: roots, flag: flag, denied: denied, onFile: { url, v in
            checked += 1
            let size = Int64(v.fileSize ?? 0)
            let allocated = Int64(v.totalFileAllocatedSize ?? 0)
            if size >= minSize, allocated > 0 {
                files.append(DupFile(path: url.path, name: url.lastPathComponent, size: size,
                                     allocated: allocated, modified: v.contentModificationDate))
            }
            let now = Date()
            if now.timeIntervalSince(lastEmit) > 0.15 {
                emit(.progress(stage: "Listando arquivos", done: checked, total: 0, current: folder))
                lastEmit = now
            }
        }, onFolder: { folder = $0 })
        if completed {
            for g in groupVersions(files) {
                let unique = uniqueByInode(g)
                if unique.count > 1 { emit(.group(withCloneKeys(unique))) }
            }
        }
        emit(.finished(checked: checked, denied: denied.value, truncated: false, cancelled: !completed,
                       seconds: Date().timeIntervalSince(start)))
    }

    // MARK: Arquivos idênticos

    static func runFiles(roots: [URL], minSize: Int64, flag: DupCancelFlag, emit: @Sendable (DupEvent) -> Void) {
        let start = Date()
        let denied = DupCounter()
        var bySize: [Int64: [DupFile]] = [:]
        var checked = 0
        var folder = ""
        var lastEmit = Date()

        let completed = enumerate(roots: roots, flag: flag, denied: denied, onFile: { url, v in
            checked += 1
            let size = Int64(v.fileSize ?? 0)
            let allocated = Int64(v.totalFileAllocatedSize ?? 0)
            // Arquivos só na nuvem (sem dados no disco) ocupam 0: baixar para comparar seria um custo escondido.
            if size >= minSize, allocated > 0 {
                bySize[size, default: []].append(DupFile(path: url.path, name: url.lastPathComponent, size: size,
                                                         allocated: allocated, modified: v.contentModificationDate))
            }
            let now = Date()
            if now.timeIntervalSince(lastEmit) > 0.15 {
                emit(.progress(stage: "Listando arquivos", done: checked, total: 0, current: folder))
                lastEmit = now
            }
        }, onFolder: { folder = $0 })

        func finish(_ cancelled: Bool) {
            emit(.finished(checked: checked, denied: denied.value, truncated: false, cancelled: cancelled,
                           seconds: Date().timeIntervalSince(start)))
        }
        guard completed else { return finish(true) }

        let buckets = bySize.filter { $0.value.count > 1 }.sorted { $0.key > $1.key }
        let total = buckets.reduce(0) { $0 + $1.value.count }
        var done = 0
        for (_, files) in buckets {
            // 1) primeiros 64 KB
            var partial: [Data: [DupFile]] = [:]
            for f in files {
                if flag.isCancelled { return finish(true) }
                done += 1
                emit(.progress(stage: "Comparando arquivos", done: done, total: total, current: f.name))
                if let h = digest(of: f.path, limit: 64 * 1024, flag: flag) {
                    partial[h, default: []].append(f)
                } else if !flag.isCancelled {
                    denied.bump() // leitura falhou (permissão, arquivo sumiu...): fica de fora, mas é contado
                }
            }
            // 2) conteúdo inteiro
            for (_, same) in partial where same.count > 1 {
                var full: [Data: [DupFile]] = [:]
                for f in same {
                    if flag.isCancelled { return finish(true) }
                    emit(.progress(stage: "Comparando arquivos", done: done, total: total, current: f.name))
                    if let h = digest(of: f.path, limit: nil, flag: flag) {
                        full[h, default: []].append(f)
                    } else if !flag.isCancelled {
                        denied.bump()
                    }
                }
                for (_, copies) in full where copies.count > 1 {
                    let unique = uniqueByInode(copies)
                    if unique.count > 1 { emit(.group(withCloneKeys(unique))) }
                }
            }
        }
        finish(false)
    }

    /// SHA-256 do começo (`limit`) ou do arquivo todo, lido em blocos de 1 MB. nil se não der para ler.
    static func digest(of path: String, limit: Int?, flag: DupCancelFlag) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        var remaining = limit ?? Int.max
        while remaining > 0 {
            if flag.isCancelled { return nil }
            let want = min(remaining, 1 << 20)
            // nil = fim do arquivo; erro de leitura = sem hash (nunca um hash parcial, que poderia igualar arquivos diferentes).
            let chunk: Data?
            do { chunk = try handle.read(upToCount: want) } catch { return nil }
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
            remaining -= chunk.count
        }
        return Data(hasher.finalize())
    }

    /// Lê o identificador de clone APFS (getattrlist com ATTR_CMNEXT_CLONEID, macOS 10.13+) e a chave do volume.
    /// Devolve nil se o volume não oferece clones (HFS+, exFAT, rede...) ou se a leitura falhar: nesse caso o
    /// arquivo é tratado como sem clone, ou seja, o espaço liberável segue o tamanho em disco, como antes.
    static func cloneKey(of path: String) -> String? {
        var list = attrlist()
        list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        list.commonattr = attrgroup_t(ATTR_CMN_RETURNED_ATTRS)
        list.forkattr = attrgroup_t(ATTR_CMNEXT_CLONEID)
        // Resposta: comprimento (4) + attribute_set_t (20) + clone id (8).
        var buf = [UInt8](repeating: 0, count: 64)
        let r = buf.withUnsafeMutableBytes { raw in
            getattrlist(path, &list, raw.baseAddress, raw.count, UInt32(FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED))
        }
        guard r == 0 else { return nil }
        let length = buf.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self) }
        guard length >= 32 else { return nil }
        // attribute_set_t: commonattr, volattr, dirattr, fileattr, forkattr (cada um 4 bytes).
        let returnedFork = buf.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4 + 16, as: UInt32.self) }
        guard returnedFork & UInt32(ATTR_CMNEXT_CLONEID) != 0 else { return nil }
        let id = buf.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 24, as: UInt64.self) }
        var st = stat()
        guard id != 0, lstat(path, &st) == 0 else { return nil }
        return "\(st.st_dev):\(id)"
    }

    /// Acrescenta a chave de clone a cada arquivo.
    static func withCloneKeys(_ files: [DupFile]) -> [DupFile] {
        files.map { f in
            var f = f
            f.cloneKey = cloneKey(of: f.path)
            return f
        }
    }

    /// Links físicos (mesmo inode) são o mesmo arquivo: apagar um não libera espaço.
    static func uniqueByInode(_ files: [DupFile]) -> [DupFile] {
        var seen = Set<String>()
        var out: [DupFile] = []
        for f in files {
            let a = try? FileManager.default.attributesOfItem(atPath: f.path)
            let dev = (a?[.systemNumber] as? NSNumber)?.uint64Value ?? 0
            let ino = (a?[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0
            if ino == 0 || seen.insert("\(dev):\(ino)").inserted { out.append(f) }
        }
        return out
    }

    // MARK: Fotos semelhantes

    private final class PhotoBox: @unchecked Sendable {
        private let lock = NSLock()
        var prints: [VNFeaturePrintObservation?]
        var sizes: [(Int, Int)]
        var done = 0
        var edges: [PhotoEdge] = []

        init(count: Int) {
            prints = Array(repeating: nil, count: count)
            sizes = Array(repeating: (0, 0), count: count)
        }

        func store(_ i: Int, print: VNFeaturePrintObservation?, size: (Int, Int)) -> Int {
            lock.lock(); defer { lock.unlock() }
            prints[i] = print
            sizes[i] = size
            done += 1
            return done
        }

        func add(_ e: [PhotoEdge]) { lock.lock(); edges.append(contentsOf: e); lock.unlock() }
    }

    static func runPhotos(roots: [URL], flag: DupCancelFlag, emit: @Sendable (DupEvent) -> Void) {
        let start = Date()
        let denied = DupCounter()
        var files: [DupFile] = []
        var checked = 0
        var truncated = false
        var folder = ""
        var lastEmit = Date()

        let completed = enumerate(roots: roots, flag: flag, denied: denied, onFile: { url, v in
            checked += 1
            guard imageExtensions.contains(url.pathExtension.lowercased()) else { return }
            let size = Int64(v.fileSize ?? 0), allocated = Int64(v.totalFileAllocatedSize ?? 0)
            guard size >= minPhotoBytes, allocated > 0 else { return }
            if files.count >= maxPhotos { truncated = true; return }
            files.append(DupFile(path: url.path, name: url.lastPathComponent, size: size, allocated: allocated,
                                 modified: v.contentModificationDate))
            let now = Date()
            if now.timeIntervalSince(lastEmit) > 0.15 {
                emit(.progress(stage: "Listando fotos", done: files.count, total: 0, current: folder))
                lastEmit = now
            }
        }, onFolder: { folder = $0 })

        func finish(_ cancelled: Bool) {
            emit(.finished(checked: checked, denied: denied.value, truncated: truncated, cancelled: cancelled,
                           seconds: Date().timeIntervalSince(start)))
        }
        guard completed else { return finish(true) }

        // 1) impressão digital de cada foto, em paralelo
        let n = files.count
        let box = PhotoBox(count: n)
        let paths = files.map(\.path)
        DispatchQueue.concurrentPerform(iterations: n) { i in
            if flag.isCancelled { return }
            let (print, size) = featurePrint(path: paths[i])
            let done = box.store(i, print: print, size: size)
            if done % 8 == 0 || done == n {
                emit(.progress(stage: "Analisando fotos", done: done, total: n,
                               current: (paths[i] as NSString).lastPathComponent))
            }
        }
        if flag.isCancelled { return finish(true) }

        // 2) distância entre as fotos (só guarda as parecidas)
        let prints = box.prints
        let rowsDone = DupCounter()
        DispatchQueue.concurrentPerform(iterations: n) { i in
            if flag.isCancelled { return }
            var local: [PhotoEdge] = []
            if let a = prints[i] {
                var j = i + 1
                while j < n {
                    if let b = prints[j] {
                        var d: Float = 0
                        if (try? a.computeDistance(&d, to: b)) != nil, d <= maxEdgeDistance {
                            local.append(PhotoEdge(a: Int32(i), b: Int32(j), distance: d))
                        }
                    }
                    j += 1
                }
            }
            if !local.isEmpty { box.add(local) }
            rowsDone.bump()
            if i % 50 == 0 {
                emit(.progress(stage: "Comparando fotos", done: rowsDone.value, total: n, current: ""))
            }
        }
        if flag.isCancelled { return finish(true) }

        for i in 0..<n {
            files[i].width = box.sizes[i].0
            files[i].height = box.sizes[i].1
            files[i].pixels = box.sizes[i].0 * box.sizes[i].1
        }
        files = withCloneKeys(files)
        emit(.photos(PhotoScanData(photos: files, edges: box.edges)))
        finish(false)
    }

    /// Impressão digital do Vision numa miniatura da foto (e as dimensões originais).
    private static func featurePrint(path: String) -> (VNFeaturePrintObservation?, (Int, Int)) {
        let url = URL(fileURLWithPath: path) as CFURL
        guard let source = CGImageSourceCreateWithURL(url, nil) else { return (nil, (0, 0)) }
        var dims = (0, 0)
        if let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            dims = ((p[kCGImagePropertyPixelWidth] as? Int) ?? 0, (p[kCGImagePropertyPixelHeight] as? Int) ?? 0)
        }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 448]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return (nil, dims) }
        let request = VNGenerateImageFeaturePrintRequest()
        request.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(cgImage: thumb, options: [:])
        guard (try? handler.perform([request])) != nil,
              let obs = request.results?.first else { return (nil, dims) }
        return (obs, dims)
    }

    // MARK: Agrupamento de fotos

    /// Junta fotos ligadas por distância ≤ `threshold` (componentes conexos).
    static func groupPhotos(_ data: PhotoScanData, threshold: Float) -> [DupGroup] {
        let n = data.photos.count
        guard n > 1 else { return [] }
        var parent = Array(0..<n)
        func find(_ x: Int) -> Int {
            var r = x
            while parent[r] != r { r = parent[r] }
            var c = x
            while parent[c] != r { let next = parent[c]; parent[c] = r; c = next }
            return r
        }
        for e in data.edges where e.distance <= threshold {
            let ra = find(Int(e.a)), rb = find(Int(e.b))
            if ra != rb { parent[ra] = rb }
        }
        var members: [Int: [DupFile]] = [:]
        for i in 0..<n { members[find(i), default: []].append(data.photos[i]) }
        return members.values
            .filter { $0.count > 1 }
            .map { DupGroup(id: 0, files: $0, photos: true) }
            .sorted { $0.reclaimable > $1.reclaimable }
            .enumerated().map { DupGroup(id: $0.offset, files: $0.element.files, photos: true) }
    }
}
