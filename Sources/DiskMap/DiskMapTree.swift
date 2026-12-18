import Foundation

/// Nó da árvore de tamanhos. Montado inteiro em segundo plano; depois de entregue à interface,
/// só é alterado na main actor (remoção de itens movidos para a Lixeira).
final class DiskMapNode: Identifiable, @unchecked Sendable {
    enum Kind: Sendable { case folder, file, package, group }

    /// Nome do item. Na raiz é o caminho absoluto.
    let name: String
    let kind: Kind
    weak var parent: DiskMapNode?
    /// Bytes realmente alocados em disco.
    var size: Int64 = 0
    /// Quantidade de arquivos dentro (1 para arquivo).
    var fileCount = 0
    /// Filhos ordenados do maior para o menor.
    var children: [DiskMapNode] = []
    /// Alguma parte não pôde ser lida (o tamanho pode estar subestimado).
    var partial = false

    // Rascunho da varredura: arquivos pequenos somados sem virar nó próprio.
    fileprivate var smallBytes: Int64 = 0
    fileprivate var smallCount = 0
    fileprivate var keptSmall = 0

    var id: ObjectIdentifier { ObjectIdentifier(self) }

    init(name: String, kind: Kind, parent: DiskMapNode?) {
        self.name = name
        self.kind = kind
        self.parent = parent
    }

    var isFolder: Bool { kind == .folder }
    var isRoot: Bool { parent == nil }

    /// Caminho absoluto. Para o grupo de arquivos pequenos, o da pasta que o contém.
    var path: String {
        if kind == .group { return parent?.path ?? name }
        var parts: [String] = []
        var n: DiskMapNode? = self
        while let c = n {
            parts.append(c.name)
            n = c.parent
        }
        var result = parts.removeLast()
        for p in parts.reversed() {
            result += result.hasSuffix("/") ? p : "/" + p
        }
        return result
    }

    /// Cadeia da raiz até este nó (inclusive).
    var trail: [DiskMapNode] {
        var out: [DiskMapNode] = []
        var n: DiskMapNode? = self
        while let c = n {
            out.append(c)
            n = c.parent
        }
        return out.reversed()
    }

    func isDescendant(of other: DiskMapNode) -> Bool {
        var n: DiskMapNode? = self
        while let c = n {
            if c === other { return true }
            n = c.parent
        }
        return false
    }

    /// Tira o nó da árvore e desconta o tamanho dele de todos os ancestrais.
    func detach() {
        guard let p = parent else { return }
        p.children.removeAll { $0 === self }
        var a: DiskMapNode? = p
        while let n = a {
            n.size = max(0, n.size - size)
            n.fileCount = max(0, n.fileCount - fileCount)
            a = n.parent
        }
        parent = nil
    }

    /// Procura um descendente pelo caminho absoluto.
    /// Com `nearest`, devolve o ancestral mais fundo que existir na árvore.
    func find(path target: String, nearest: Bool = false) -> DiskMapNode? {
        let base = path
        if target == base { return self }
        let prefix = base.hasSuffix("/") ? base : base + "/"
        guard target.hasPrefix(prefix) else { return nil }
        var node = self
        for comp in target.dropFirst(prefix.count).split(separator: "/") {
            guard let next = node.children.first(where: { $0.kind != .group && $0.name == comp }) else {
                return nearest ? node : nil
            }
            node = next
        }
        return node
    }
}

/// Progresso compartilhado entre a varredura (outra thread) e a interface.
final class DiskMapScanProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var files = 0
    private var bytes: Int64 = 0
    private var current = ""
    private var cancelled = false

    func report(files: Int, bytes: Int64, current: String) {
        lock.lock()
        self.files = files
        self.bytes = bytes
        self.current = current
        lock.unlock()
    }

    func snapshot() -> (files: Int, bytes: Int64, current: String) {
        lock.lock()
        defer { lock.unlock() }
        return (files, bytes, current)
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

private final class DiskMapErrorBox: @unchecked Sendable {
    var paths: [String] = []
}

enum DiskMapScanner {
    /// Arquivos a partir deste tamanho sempre viram nó próprio.
    static let bigFile: Int64 = 1 << 20
    /// Quantos arquivos pequenos por pasta aparecem com nome; o resto vira um grupo.
    static let smallKeptPerFolder = 40

    private static let keyList: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
    ]
    private static let keySet = Set(keyList)

    /// Pontos que, a partir de "/", contariam o mesmo dado duas vezes ou não são do disco.
    static func skipped(for root: String) -> Set<String> {
        guard root == "/" else { return [] }
        return ["/System/Volumes", "/Volumes", "/dev", "/net", "/home", "/Network"]
    }

    /// Roda a varredura numa fila em segundo plano. Devolve nil se foi cancelada.
    static func run(rootPath: String, progress: DiskMapScanProgress) async -> DiskMapNode? {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: scan(rootPath: rootPath, progress: progress))
            }
        }
    }

    /// Varredura síncrona: uma passada só, monta a árvore inteira.
    static func scan(rootPath: String, progress: DiskMapScanProgress) -> DiskMapNode? {
        let root = DiskMapNode(name: rootPath, kind: .folder, parent: nil)
        let url = URL(fileURLWithPath: rootPath, isDirectory: true)
        let errors = DiskMapErrorBox()
        guard let e = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: keyList, options: [],
            errorHandler: { u, _ in
                if errors.paths.count < 5000 { errors.paths.append(u.path) }
                return true
            })
        else {
            root.partial = true
            return root
        }

        let skip = skipped(for: rootPath)
        var stack: [DiskMapNode] = [root]
        var files = 0
        var bytes: Int64 = 0
        var tick = 0
        var finished = false
        var cancelled = false

        while !finished {
            autoreleasepool {
                for _ in 0..<4096 {
                    guard let item = e.nextObject() as? URL else {
                        finished = true
                        return
                    }
                    let level = e.level
                    if stack.count > level { stack.removeLast(stack.count - level) }
                    guard level >= 1, level - 1 < stack.count else {
                        e.skipDescendants()
                        continue
                    }
                    let parent = stack[level - 1]
                    let v = try? item.resourceValues(forKeys: keySet)
                    let isLink = v?.isSymbolicLink == true

                    if v?.isDirectory == true, !isLink {
                        if item.path != rootPath, ProtectedPaths.isBlocked(item.path) {
                            // Sem Acesso Total ao Disco: pular evita o pedido solto do macOS.
                            root.partial = true
                            e.skipDescendants()
                            continue
                        }
                        if !skip.isEmpty, level <= 3, skip.contains(item.path) {
                            e.skipDescendants()
                            continue
                        }
                        if parent.kind == .package {
                            // Dentro de um pacote: tudo soma no próprio pacote.
                            stack.append(parent)
                        } else {
                            let kind: DiskMapNode.Kind = v?.isPackage == true ? .package : .folder
                            let n = DiskMapNode(name: item.lastPathComponent, kind: kind, parent: parent)
                            parent.children.append(n)
                            stack.append(n)
                        }
                    } else {
                        let b = Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
                        files += 1
                        bytes += b
                        if parent.kind == .package {
                            parent.size += b
                            parent.fileCount += 1
                        } else if b >= bigFile || parent.keptSmall < smallKeptPerFolder {
                            if b < bigFile { parent.keptSmall += 1 }
                            let n = DiskMapNode(name: item.lastPathComponent, kind: .file, parent: parent)
                            n.size = b
                            n.fileCount = 1
                            parent.children.append(n)
                        } else {
                            parent.smallBytes += b
                            parent.smallCount += 1
                        }
                    }

                    tick += 1
                    if tick >= 512 {
                        tick = 0
                        progress.report(files: files, bytes: bytes, current: stack.last?.path ?? rootPath)
                        if progress.isCancelled {
                            cancelled = true
                            finished = true
                            return
                        }
                    }
                }
            }
        }
        if cancelled { return nil }
        progress.report(files: files, bytes: bytes, current: rootPath)

        for p in errors.paths {
            (root.find(path: p, nearest: true) ?? root).partial = true
        }
        finalize(root)
        return root
    }

    /// Soma os tamanhos de baixo para cima, agrupa os arquivos pequenos e ordena os filhos.
    static func finalize(_ root: DiskMapNode) {
        var order: [DiskMapNode] = []
        var pending = [root]
        while let n = pending.popLast() {
            order.append(n)
            for c in n.children where c.kind == .folder { pending.append(c) }
        }
        for n in order.reversed() {
            var total = n.smallBytes
            var count = n.smallCount
            var partial = n.partial
            for c in n.children {
                total += c.size
                count += c.kind == .file ? 1 : c.fileCount
                if c.partial { partial = true }
            }
            if n.smallCount > 0 {
                let label = n.smallCount == 1 ? "1 arquivo pequeno" : "\(n.smallCount) arquivos pequenos"
                let g = DiskMapNode(name: label, kind: .group, parent: n)
                g.size = n.smallBytes
                g.fileCount = n.smallCount
                n.children.append(g)
            }
            n.size = total
            n.fileCount = count
            n.partial = partial
            n.smallBytes = 0
            n.smallCount = 0
            n.children.sort { $0.size > $1.size }
        }
    }
}
