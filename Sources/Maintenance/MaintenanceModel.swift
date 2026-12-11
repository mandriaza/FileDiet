import Foundation

@MainActor
final class MaintenanceModel: ObservableObject {
    enum TaskState: Equatable {
        case idle, waiting, running
        case done(MaintenanceOutcome)
    }

    let tasks = MaintenanceCatalog.all

    @Published var selected: Set<MaintenanceTaskID> = [.purgeMemory, .flushDNS]
    @Published private(set) var states: [MaintenanceTaskID: TaskState] = [:]
    @Published var expanded: Set<MaintenanceTaskID> = []

    @Published private(set) var memory: MaintenanceSystem.Memory?
    @Published private(set) var diskFree: Int64?
    @Published private(set) var diskTotal: Int64?
    @Published private(set) var bootDate: Date?
    @Published private(set) var snapshots: Int?
    @Published private(set) var isLoadingSummary = false

    /// Memória livre antes e depois do purge (só da última execução).
    @Published private(set) var memoryBeforePurge: MaintenanceSystem.Memory?
    @Published private(set) var memoryAfterPurge: MaintenanceSystem.Memory?

    @Published private(set) var isRunning = false
    @Published private(set) var progressText = ""
    @Published private(set) var finishedCount = 0
    @Published private(set) var totalCount = 0

    private var loadedOnce = false
    private let executor: MaintenanceExecutor

    init() { executor = .live }

    func state(_ id: MaintenanceTaskID) -> TaskState { states[id] ?? .idle }

    func toggle(_ id: MaintenanceTaskID) {
        guard !isRunning else { return }
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    func toggleExpanded(_ id: MaintenanceTaskID) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    var selectedTasks: [MaintenanceTask] { tasks.filter { selected.contains($0.id) } }

    func onAppear() {
        guard !loadedOnce else { return }
        loadedOnce = true
        refreshSummary()
    }

    func refreshSummary() {
        guard !isLoadingSummary else { return }
        isLoadingSummary = true
        Task {
            let s = await Task.detached(priority: .utility) { MaintenanceSystem.summary() }.value
            apply(s)
            isLoadingSummary = false
        }
    }

    private func apply(_ s: MaintenanceSystem.Summary) {
        memory = s.memory
        diskFree = s.disk?.free
        diskTotal = s.disk?.total
        bootDate = s.bootDate
        snapshots = s.snapshots
    }

    func runSelected() {
        let list = selectedTasks
        guard !list.isEmpty, !isRunning else { return }

        let adminCount = list.filter(\.needsAdmin).count
        var message = list.map {
            "• " + $0.title + ($0.needsAdmin ? " (administrador)" : "")
                + ($0.requiresAppClosed.map { " (exige o \($0) fechado)" } ?? "")
        }
            .joined(separator: "\n")
        if adminCount > 0 {
            message += "\n\nA senha de administrador será pedida uma única vez para "
                + (adminCount == 1 ? "a tarefa marcada." : "as \(adminCount) tarefas marcadas.")
        }
        let warnings = list.compactMap { t in t.warning.map { "\(t.title): \($0)" } }
        if !warnings.isEmpty { message += "\n\nAtenção:\n" + warnings.joined(separator: "\n") }
        let title = list.count == 1 ? "Executar 1 tarefa de manutenção?" : "Executar \(list.count) tarefas de manutenção?"
        // Só informativas (nada muda no Mac): dispensa a confirmação.
        if !list.allSatisfy(\.isInformational) {
            guard FileOps.confirm(title: title, message: message, button: "Executar") else { return }
        }

        isRunning = true
        finishedCount = 0
        totalCount = list.count
        progressText = "Preparando…"
        for t in list { states[t.id] = .waiting }
        let wantsPurge = list.contains { $0.id == .purgeMemory }
        if wantsPurge { memoryBeforePurge = nil; memoryAfterPurge = nil }

        let executor = self.executor
        Task {
            if wantsPurge {
                memoryBeforePurge = await Task.detached { MaintenanceSystem.memory() }.value
            }
            let stream = AsyncStream<MaintenanceExecutor.Event> { cont in
                Thread.detachNewThread {
                    executor.execute(list) { cont.yield($0) }
                    cont.finish()
                }
            }
            for await e in stream { handle(e) }
            if wantsPurge {
                memoryAfterPurge = await Task.detached { MaintenanceSystem.memory() }.value
            }
            let s = await Task.detached(priority: .utility) { MaintenanceSystem.summary() }.value
            apply(s)
            let failed = list.filter { if case .done(let o) = state($0.id) { !o.ok } else { true } }.count
            progressText = failed == 0 ? "Tudo concluído." : "Concluído com \(failed) \(failed == 1 ? "erro" : "erros")."
            isRunning = false
        }
    }

    private func handle(_ e: MaintenanceExecutor.Event) {
        switch e {
        case .started(let ids):
            for id in ids { states[id] = .running }
            if ids.count > 1 {
                progressText = "Rodando \(ids.count) tarefas como administrador…"
            } else if let id = ids.first {
                progressText = MaintenanceCatalog.task(id).title + "…"
            }
        case .finished(let id, let o):
            states[id] = .done(o)
            finishedCount += 1
            if id == .verifyDisk, !o.output.isEmpty { expanded.insert(id) }
        }
    }
}
