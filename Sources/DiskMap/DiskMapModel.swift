import AppKit
import SwiftUI

/// Estado de hover do gráfico, separado para que mover o mouse não redesenhe a tela inteira.
@MainActor
final class DiskMapChartState: ObservableObject {
    @Published var hovered: Int?

    func setHovered(_ i: Int?) {
        if hovered != i { hovered = i }
    }
}

@MainActor
final class DiskMapModel: ObservableObject {
    enum RootChoice: Hashable { case home, disk, custom }
    enum Phase { case idle, scanning, ready }

    @Published var choice: RootChoice = .home
    @Published private(set) var customPath: String?
    @Published private(set) var phase: Phase = .idle

    @Published private(set) var scannedFiles = 0
    @Published private(set) var scannedBytes: Int64 = 0
    @Published private(set) var currentFolder = ""

    @Published private(set) var root: DiskMapNode?
    @Published private(set) var current: DiskMapNode?
    @Published private(set) var layout = DiskMapLayout.empty
    @Published private(set) var zoomingIn = true
    @Published private(set) var selection: [ObjectIdentifier: DiskMapNode] = [:]
    @Published private(set) var scanDuration: TimeInterval = 0
    @Published private(set) var isTrashing = false
    @Published var message: String?

    let chart = DiskMapChartState()

    private var progress: DiskMapScanProgress?
    private var iconCache: [String: NSImage] = [:]

    init() {}

    // MARK: Raiz

    var homePath: String { FileManager.default.homeDirectoryForCurrentUser.path }

    var rootPath: String? {
        switch choice {
        case .home: homePath
        case .disk: "/"
        case .custom: customPath
        }
    }

    func title(for choice: RootChoice) -> String {
        switch choice {
        case .home: "Pasta pessoal"
        case .disk: "Disco inteiro"
        case .custom: "Outra pasta…"
        }
    }

    func displayName(_ node: DiskMapNode) -> String {
        guard node.isRoot else { return node.name }
        if node.name == "/" {
            let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeLocalizedNameKey])
            return v?.volumeLocalizedName ?? "Disco"
        }
        if node.name == homePath { return "Pasta pessoal" }
        return FileManager.default.displayName(atPath: node.name)
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Escolher"
        panel.message = "Escolha a pasta que você quer mapear"
        if let p = customPath { panel.directoryURL = URL(fileURLWithPath: p) }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        useFolder(url.path)
    }

    func useFolder(_ path: String) {
        customPath = path
        choice = .custom
    }

    // MARK: Varredura

    func startScan() {
        if FolderAccess.needsAsking { FolderAccess.ask { [weak self] in self?.startScan() }; return }
        guard !isTrashing else { return }
        guard let path = rootPath else {
            chooseFolder()
            return
        }
        progress?.cancel()
        let p = DiskMapScanProgress()
        progress = p
        phase = .scanning
        scannedFiles = 0
        scannedBytes = 0
        currentFolder = path
        message = nil
        selection = [:]
        chart.setHovered(nil)
        let started = Date()

        Task {
            let poll = Task { @MainActor in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard self.progress === p else { return }
                    let s = p.snapshot()
                    self.scannedFiles = s.files
                    self.scannedBytes = s.bytes
                    if !s.current.isEmpty { self.currentFolder = s.current }
                }
            }
            let tree = await DiskMapScanner.run(rootPath: path, progress: p)
            poll.cancel()
            guard progress === p else { return }
            progress = nil
            guard let tree else {
                phase = root == nil ? .idle : .ready
                return
            }
            scanDuration = Date().timeIntervalSince(started)
            scannedFiles = tree.fileCount
            scannedBytes = tree.size
            // Nada marcado na árvore antiga passa para a nova.
            selection = [:]
            root = tree
            current = tree
            zoomingIn = true
            rebuildLayout()
            phase = .ready
        }
    }

    func cancelScan() {
        progress?.cancel()
    }

    /// Volta para a tela inicial (escolha da raiz) sem perder a escolha atual.
    func newMap() {
        guard !isTrashing else { return }
        progress?.cancel()
        progress = nil
        root = nil
        current = nil
        selection = [:]
        layout = .empty
        message = nil
        phase = .idle
    }

    // MARK: Navegação

    func open(_ node: DiskMapNode) {
        guard node.isFolder, node !== current, let cur = current else { return }
        zoomingIn = node.isDescendant(of: cur)
        chart.setHovered(nil)
        // Primeiro fixa a direção (transição), depois anima a troca.
        Task { @MainActor in
            withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                self.current = node
                self.rebuildLayout()
            }
        }
    }

    func goUp() {
        if let p = current?.parent { open(p) }
    }

    private func rebuildLayout() {
        layout = DiskMapLayout.build(for: current)
    }

    // MARK: Seleção

    func canSelect(_ node: DiskMapNode) -> Bool {
        node.kind != .group && !node.isRoot && !FileOps.isProtected(node.path)
    }

    func isSelected(_ node: DiskMapNode) -> Bool { selection[node.id] != nil }

    func setSelected(_ node: DiskMapNode, _ on: Bool) {
        if on, canSelect(node) {
            selection[node.id] = node
        } else {
            selection[node.id] = nil
        }
    }

    func clearSelection() { selection = [:] }

    /// Itens selecionados sem repetir os que já estão dentro de outro item selecionado.
    private var effectiveSelection: [DiskMapNode] {
        let ids = Set(selection.keys)
        return selection.values.filter { n in
            var a = n.parent
            while let x = a {
                if ids.contains(x.id) { return false }
                a = x.parent
            }
            return true
        }.sorted { $0.size > $1.size }
    }

    var selectedBytes: Int64 { effectiveSelection.reduce(0) { $0 + $1.size } }
    var selectedCount: Int { effectiveSelection.count }

    func trashSelected() {
        let nodes = effectiveSelection
        guard !nodes.isEmpty, !isTrashing else { return }
        let total = nodes.reduce(0) { $0 + $1.size }
        let names = nodes.prefix(4).map { "• " + $0.name }.joined(separator: "\n")
        let more = nodes.count > 4 ? "\n… e mais \(nodes.count - 4)" : ""
        let title = nodes.count == 1 ? "Mover “\(nodes[0].name)” para a Lixeira?"
            : "Mover \(nodes.count) itens para a Lixeira?"
        guard FileOps.confirm(
            title: title,
            message: "\(names)\(more)\n\nSerão liberados cerca de \(formatBytes(total)). "
                + "Você pode recuperar os itens pela Lixeira enquanto ela não for esvaziada.")
        else { return }

        let byPath = Dictionary(nodes.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        let paths = nodes.map(\.path)
        isTrashing = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { FileOps.trash(paths) }.value
            isTrashing = false
            applyTrash(moved: result.moved.compactMap { byPath[$0] })
            if result.failed.isEmpty {
                message = "\(formatBytes(result.freed)) movidos para a Lixeira."
            } else {
                let first = result.failed[0]
                let name = (first.path as NSString).lastPathComponent
                message = "\(formatBytes(result.freed)) movidos para a Lixeira. "
                    + "\(result.failed.count) não puderam ser movidos (\(name): \(first.reason))."
            }
        }
    }

    /// Tira da árvore os nós removidos e atualiza os totais sem reescanear.
    private func applyTrash(moved: [DiskMapNode]) {
        guard !moved.isEmpty else { return }
        var newCurrent = current
        for n in moved {
            if let c = newCurrent, c.isDescendant(of: n) { newCurrent = n.parent }
        }
        for n in moved {
            selection[n.id] = nil
            iconCache[n.path] = nil
            n.detach()
        }
        // Descarta seleções que estavam dentro do que saiu.
        selection = selection.filter { _, n in root.map { n.isDescendant(of: $0) } ?? false }
        chart.setHovered(nil)
        withAnimation(.easeInOut(duration: 0.35)) {
            current = newCurrent ?? root
            rebuildLayout()
        }
        objectWillChange.send()
    }

    // MARK: Ícones

    func icon(for node: DiskMapNode) -> NSImage {
        if node.kind == .group {
            return NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil) ?? NSImage()
        }
        let path = node.path
        if let i = iconCache[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        i.size = NSSize(width: 32, height: 32)
        if iconCache.count > 4000 { iconCache.removeAll() }
        iconCache[path] = i
        return i
    }
}
