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
    /// Total liberado na limpeza que acabou de terminar: enquanto não for nil, a janela celebra (≈3 s).
    @Published private(set) var celebration: Int64?
    /// Ids dos itens marcados (caminhos) e tokens de categorias inteiras (simctl).
    @Published var selection: Set<String> = []
    /// Categorias abertas na lista.
    @Published var expanded: Set<String> = []

    @Published private(set) var growth: GrowthReport?
    @Published private(set) var snapshotCount = 0

    private var scanTask: Task<Void, Never>?
    private let history: HistoryStore

    init(history: HistoryStore = .standard) {
        self.history = history
        refreshGrowth(history.load())
    }

    private func refreshGrowth(_ list: [ScanSnapshot]) {
        snapshotCount = list.count
        let names = Dictionary(CleanupCatalog.all.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        growth = GrowthReport.make(from: list) { names[$0] ?? $0 }
    }

    /// Grava o retrato da varredura concluída e avisa se o crescimento passou do limite.
    private func recordSnapshot(_ cats: [CleanupCategory], disk: (total: Int64, free: Int64)?) {
        let snap = ScanSnapshot(date: Date(), total: cats.reduce(0) { $0 + $1.bytes }, free: disk?.free ?? 0,
                                categories: Dictionary(cats.map { ($0.id, $0.bytes) }, uniquingKeysWith: { a, _ in a }))
        let store = history
        let list = store.append(snap)
        refreshGrowth(list)
        if let g = growth, GrowthAlert.shouldNotify(g) {
            GrowthAlert.markNotified()
            let body = "O total medido cresceu \(formatBytes(g.totalDelta)) desde a última varredura."
            Task { await Notifier.post(id: "growth", title: "Seu Mac cresceu", body: body) }
        }
    }

    var hasResults: Bool { scannedAt != nil }
    var isBusy: Bool { isScanning || isCleaning }

    // MARK: Escanear

    /// "Onde está o espaço": maiores pastas da pasta pessoal (medidas depois das categorias).
    @Published private(set) var hotspots: [SpaceHotspots.Folder] = []
    @Published private(set) var measuringHotspots = false
    private var hotspotTask: Task<Void, Never>?

    func scan() {
        if FolderAccess.needsAsking { FolderAccess.ask { [weak self] in self?.scan() }; return }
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
        // Depois de uma limpeza o app escaneia de novo; aí o som é só o da limpeza.
        if celebration == nil { EffectSounds.shared.play(.scanDone) }
        recordSnapshot(found, disk: d)
        measureHotspots()
    }

    /// Mede as maiores pastas em segundo plano; o resultado aparece no cartão quando ficar pronto.
    /// Modo de captura: pastas fictícias no lugar das pessoais.
    var demoHotspots: [SpaceHotspots.Folder]?

    private func measureHotspots() {
        if let d = demoHotspots { hotspots = d; return }
        hotspotTask?.cancel()
        measuringHotspots = true
        hotspotTask = Task {
            let found = await Task.detached(priority: .utility) { SpaceHotspots.find() }.value
            guard !Task.isCancelled else { return }
            hotspots = found
            measuringHotspots = false
        }
    }

    private func defaultSelection(_ cats: [CleanupCategory]) -> Set<String> {
        var s = Set<String>()
        // Itens de sistema (administrador) começam sempre desmarcados.
        for c in cats where c.selectable && c.target.safety == .safe && !c.needsAdmin {
            s.formUnion(ids(of: c))
        }
        return s
    }

    // MARK: Seleção

    /// Ids que representam a categoria inteira.
    func ids(of c: CleanupCategory) -> [String] {
        c.usesSimctl ? [c.simctlToken] : c.cleanableItems.map(\.id)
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

    /// Itens de sistema marcados (serão apagados de vez como administrador).
    var selectedAdminCount: Int {
        categories.filter { $0.selectable && $0.needsAdmin }.reduce(0) { total, c in
            total + c.cleanableItems.reduce(0) { $0 + (selection.contains($1.id) ? 1 : 0) }
        }
    }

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

    /// Tudo o que pode ser limpo, inclusive itens de sistema (sem contar os recusados e os só informativos).
    var junkBytes: Int64 { categories.filter(\.selectable).reduce(0) { $0 + $1.cleanableBytes } }

    /// O que "Limpar agora" do Escaneamento rápido leva: só itens Seguro do usuário (nada de administrador).
    var safeBytes: Int64 { quickCleanCategories.reduce(0) { $0 + $1.cleanableBytes } }

    private var quickCleanCategories: [CleanupCategory] {
        categories.filter { $0.selectable && $0.target.safety == .safe && !$0.needsAdmin }
    }

    var largestCategory: CleanupCategory? {
        categories.filter(\.selectable).max { $0.cleanableBytes < $1.cleanableBytes }
    }

    /// Há pastas que o app não conseguiu ler e que o Acesso Total ao Disco resolveria.
    var needsFullDiskAccess: Bool {
        categories.contains { $0.partial && !$0.target.needsAdmin }
    }

    func openFullDiskAccessSettings() {
        FullDiskAccessGuide.shared.show()
    }

    func dismissReport() { report = nil }

    /// Mostra a tela de sucesso; fica até o usuário tocar em "Pronto" ou apertar Esc.
    func celebrate(_ bytes: Int64, sound: Bool = true) {
        celebration = bytes
        if sound { EffectSounds.shared.play(.cleanupDone) }
    }

    func dismissCelebration() { celebration = nil }

    // MARK: Limpar

    /// `confirmed`: o usuário já viu e aprovou a lista na folha de prévia (não pergunta de novo).
    func cleanSelected(confirmed: Bool = false) {
        perform(CleanupPlanner.plan(for: categories.filter(\.selectable), only: selection), confirmed: confirmed)
    }

    /// Limpa todos os itens "Seguro" do usuário (usado pelo Escaneamento rápido). Nunca inclui itens de sistema.
    func cleanSafe() {
        perform(CleanupPlanner.plan(for: quickCleanCategories, only: nil))
    }

    private func perform(_ plan: CleanupPlan, confirmed: Bool = false) {
        guard !isBusy, !plan.isEmpty else { return }
        if !confirmed {
            let c = CleanupPlanner.confirmation(for: plan)
            guard FileOps.confirm(title: c.title, message: c.message, button: c.button) else { return }
        }
        isCleaning = true
        status = plan.removeAsAdmin.isEmpty ? "Limpando…" : "Aguardando a senha de administrador…"
        Task {
            let r = await Task.detached { CleanupEngine.execute(plan) }.value
            report = r
            if r.total > 0 { celebrate(r.total) }
            isCleaning = false
            status = ""
            scan()
        }
    }
}
