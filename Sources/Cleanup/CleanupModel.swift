import AppKit
import SwiftUI

enum CleanupCheckState { case on, off, mixed }

/// Estado da Limpeza do sistema, compartilhado com o Escaneamento rápido.
@MainActor
final class CleanupModel: ObservableObject {
    @Published private(set) var categories: [CleanupCategory] = []
    @Published private(set) var isScanning = false
    @Published private(set) var isCleaning = false
    @Published private(set) var progress = 0.0
    @Published private(set) var status = ""
    @Published private(set) var snapshots: [String]?
    @Published private(set) var disk: (total: Int64, free: Int64)?
    @Published private(set) var scannedAt: Date?
    @Published private(set) var scanSeconds = 0.0
    @Published private(set) var report: CleanupReport?
    /// Ids dos itens marcados (caminhos) e tokens de categorias inteiras (simctl).
    @Published var selection: Set<String> = []
    /// Categorias abertas na lista.
    @Published var expanded: Set<String> = []

    private var scanTask: Task<Void, Never>?

    init() {}

    var hasResults: Bool { scannedAt != nil }
    var isBusy: Bool { isScanning || isCleaning }

    // MARK: Escanear

    func scan() {
        guard !isBusy else { return }
        isScanning = true
        progress = 0
        status = "Preparando…"
        let targets = CleanupCatalog.all
        scanTask = Task { await runScan(targets) }
    }

    func cancelScan() {
        scanTask?.cancel()
        status = "Cancelando…"
    }

    private func runScan(_ targets: [CleanupTarget]) async {
        let start = Date()
        let simctl = await Task.detached { CleanupScanner.simctlAvailable() }.value
        let snapshotTask = Task.detached { CleanupScanner.localSnapshots() }
        status = "Medindo \(targets.count) categorias…"

        var found: [CleanupCategory] = []
        await withTaskGroup(of: CleanupCategory.self) { group in
            for t in targets { group.addTask { await CleanupScanner.measureConcurrently(t, simctl: simctl) } }
            var done = 0
            for await c in group {
                done += 1
                found.append(c)
                progress = Double(done) / Double(targets.count)
                status = "Medido: \(c.target.name)"
            }
        }

        if Task.isCancelled {
            snapshotTask.cancel()
            status = hasResults ? "Escaneamento cancelado; mostrando o resultado anterior." : "Escaneamento cancelado."
            isScanning = false
            return
        }

        let snaps = await snapshotTask.value
        let d = await Task.detached { DiskUsage.disk() }.value

        found = found.filter { !$0.existing.isEmpty }
        found.sort { a, b in
            if a.selectable != b.selectable { return a.selectable }
            if a.target.safety != b.target.safety { return a.target.safety < b.target.safety }
            return a.bytes > b.bytes
        }
        categories = found
        snapshots = snaps
        disk = d
        selection = defaultSelection(found)
        scanSeconds = Date().timeIntervalSince(start)
        scannedAt = Date()
        status = ""
        isScanning = false
    }

    private func defaultSelection(_ cats: [CleanupCategory]) -> Set<String> {
        var s = Set<String>()
        for c in cats where c.selectable && c.target.safety == .safe {
            s.formUnion(ids(of: c))
        }
        return s
    }

    // MARK: Seleção

    /// Ids que representam a categoria inteira.
    func ids(of c: CleanupCategory) -> [String] {
        c.usesSimctl ? [c.simctlToken] : c.items.map(\.id)
    }

    func state(of c: CleanupCategory) -> CleanupCheckState {
        state(ids(of: c))
    }

    func state(_ ids: [String]) -> CleanupCheckState {
        let n = ids.reduce(0) { $0 + (selection.contains($1) ? 1 : 0) }
        if n == 0 { return .off }
        return n == ids.count ? .on : .mixed
    }

    func toggle(_ c: CleanupCategory) {
        guard c.selectable else { return }
        toggle(ids: ids(of: c))
    }

    func toggle(ids: [String]) {
        if state(ids) == .on {
            selection.subtract(ids)
        } else {
            selection.formUnion(ids)
        }
    }

    func isSelected(_ item: CleanupItem) -> Bool { selection.contains(item.id) }

    func expandedBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { self.expanded.contains(id) },
                set: { if $0 { self.expanded.insert(id) } else { self.expanded.remove(id) } })
    }

    func selectedBytes(in c: CleanupCategory) -> Int64 {
        c.items.reduce(0) { $0 + (selection.contains($1.id) ? $1.bytes : 0) }
    }

    var selectedBytes: Int64 { categories.filter(\.selectable).reduce(0) { $0 + selectedBytes(in: $1) } }

    var selectedCount: Int {
        categories.filter(\.selectable).reduce(0) { total, c in
            total + (c.usesSimctl ? (selection.contains(c.simctlToken) ? 1 : 0)
                                  : c.items.reduce(0) { $0 + (selection.contains($1.id) ? 1 : 0) })
        }
    }

    // MARK: Números para os resumos

    /// Tudo o que pode ser limpo (sem contar o que exige administrador ou é só informativo).
    var junkBytes: Int64 { categories.filter(\.selectable).reduce(0) { $0 + $1.bytes } }

    var safeBytes: Int64 {
        categories.filter { $0.selectable && $0.target.safety == .safe }.reduce(0) { $0 + $1.bytes }
    }

    var largestCategory: CleanupCategory? {
        categories.filter(\.selectable).max { $0.bytes < $1.bytes }
    }

    /// Há pastas que o app não conseguiu ler e que o Acesso Total ao Disco resolveria.
    var needsFullDiskAccess: Bool {
        categories.contains { $0.partial && !$0.target.needsAdmin }
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func dismissReport() { report = nil }

    // MARK: Limpar

    func cleanSelected() {
        perform(plan(for: categories.filter(\.selectable), only: selection))
    }

    /// Limpa todos os itens "Seguro" (usado pelo Escaneamento rápido).
    func cleanSafe() {
        let safe = categories.filter { $0.selectable && $0.target.safety == .safe }
        perform(plan(for: safe, only: nil))
    }

    private func plan(for cats: [CleanupCategory], only: Set<String>?) -> CleanupPlan {
        var p = CleanupPlan()
        for c in cats {
            if c.usesSimctl {
                if only?.contains(c.simctlToken) ?? true {
                    p.runSimctl = true
                    p.lines.append("• \(c.target.name): remover simuladores indisponíveis (xcrun simctl)")
                }
                continue
            }
            let chosen = c.items.filter { only?.contains($0.id) ?? true }
            guard !chosen.isEmpty else { continue }
            let bytes = chosen.reduce(0) { $0 + $1.bytes }
            p.bytes += bytes
            let count = chosen.count == 1 ? "1 item" : "\(chosen.count) itens"
            if c.target.action == .emptyTrash {
                p.removeFromTrash += chosen.map(\.path)
                p.trashBytes += bytes
                p.lines.append("• \(c.target.name): \(formatBytes(bytes)) em \(count) — APAGADOS DE VEZ")
            } else {
                p.moveToTrash += chosen.map(\.path)
                p.lines.append("• \(c.target.name): \(formatBytes(bytes)) em \(count)")
            }
        }
        return p
    }

    private func perform(_ plan: CleanupPlan) {
        guard !isBusy, !plan.isEmpty else { return }
        var msg = plan.lines.joined(separator: "\n")
        msg += "\n\nTotal: \(formatBytes(plan.bytes))."
        if !plan.moveToTrash.isEmpty {
            msg += "\n\nOs itens vão para a Lixeira; o espaço só é liberado de vez quando você esvaziá-la."
        }
        if !plan.removeFromTrash.isEmpty {
            msg += "\n\nAtenção: os \(formatBytes(plan.trashBytes)) da Lixeira serão apagados de vez e não "
                + "poderão ser recuperados."
        }
        let button = plan.removeFromTrash.isEmpty ? "Mover para a Lixeira" : "Limpar e esvaziar a Lixeira"
        guard FileOps.confirm(title: "Limpar \(formatBytes(plan.bytes))?", message: msg, button: button) else {
            return
        }
        isCleaning = true
        status = "Limpando…"
        Task {
            let r = await Task.detached { CleanupEngine.execute(plan) }.value
            report = r
            isCleaning = false
            status = ""
            scan()
        }
    }
}
