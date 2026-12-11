import AppKit
import SwiftUI

enum UninstallerSort: String, CaseIterable, Identifiable, Sendable {
    case name, size, lastUsed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .name: "Nome"
        case .size: "Tamanho"
        case .lastUsed: "Último uso"
        }
    }
}

/// O que está aberto na coluna da direita.
enum UninstallerSelection: Hashable, Sendable {
    case app(String)
    case orphans
}

@MainActor
final class UninstallerModel: ObservableObject {
    @Published var apps: [UninstallerApp] = []
    @Published var loading = false
    @Published var loaded = false
    @Published var sizingDone = 0
    @Published var sizingTotal = 0

    @Published var query = ""
    @Published var sort: UninstallerSort = .name
    @Published var onlyUnused = false

    @Published var selection: UninstallerSelection?
    @Published var leftovers: [UninstallerLeftover] = []
    /// App a que `leftovers` pertence (evita remover sobras de um app com outro selecionado).
    private var leftoversAppPath: String?
    @Published var leftoversLoading = false
    @Published var checked: Set<String> = []

    @Published var orphans: [UninstallerLeftover] = []
    @Published var orphansLoading = false
    @Published var orphansLoaded = false

    @Published var busy = false
    @Published var outcome: UninstallerOutcome?

    @Published var section: UninstallerSection = .apps
    let history: RemovalLogModel
    let extensions: ExtensionsModel

    let paths: UninstallerPaths
    private var icons: [String: NSImage] = [:]
    private var leftoverGeneration = 0
    private var listGeneration = 0

    init(history: RemovalLogModel = RemovalLogModel()) {
        paths = .standard
        self.history = history
        extensions = ExtensionsModel(history: history)
    }

    // MARK: - Carregamento

    func loadIfNeeded() async {
        if !loaded && !loading { await reload() }
    }

    func reload() async {
        listGeneration += 1
        let gen = listGeneration
        loading = true
        let paths = self.paths
        let list = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.listApps(paths: paths)
        }.value
        guard gen == listGeneration else { return }

        // Preserva tamanhos já calculados.
        let old = Dictionary(apps.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        apps = list.map { app in
            var a = app
            if let prev = old[app.path] { a.size = prev.size; a.sizePartial = prev.sizePartial }
            return a
        }
        loading = false
        loaded = true
        if case .app(let p)? = selection, !apps.contains(where: { $0.path == p }) { selection = nil }
        orphansLoaded = false
        if selection == .orphans { await loadOrphans() }
        await computeSizes(generation: gen)
    }

    private func computeSizes(generation gen: Int) async {
        let pending = apps.filter { $0.size == nil }.map(\.path)
        sizingTotal = pending.count
        sizingDone = 0
        guard !pending.isEmpty else { return }

        await withTaskGroup(of: (String, Int64, Bool).self) { group in
            var iterator = pending.makeIterator()
            func next() -> Bool {
                guard let p = iterator.next() else { return false }
                group.addTask(priority: .utility) {
                    let s = DiskUsage.size(of: p)
                    return (p, s.bytes, s.partial)
                }
                return true
            }
            for _ in 0..<4 { _ = next() }
            for await (path, bytes, partial) in group {
                guard gen == listGeneration else { group.cancelAll(); return }
                if let i = apps.firstIndex(where: { $0.path == path }) {
                    apps[i].size = bytes
                    apps[i].sizePartial = partial
                }
                sizingDone += 1
                _ = next()
            }
        }
    }

    // MARK: - Lista

    var visibleApps: [UninstallerApp] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
        var list = apps.filter { app in
            if !q.isEmpty, !app.name.localizedCaseInsensitiveContains(q),
               !app.bundleID.localizedCaseInsensitiveContains(q) { return false }
            if onlyUnused {
                guard let d = app.lastUsed, d < cutoff else { return false }
            }
            return true
        }
        switch sort {
        case .name:
            list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size:
            list.sort { ($0.size ?? -1) > ($1.size ?? -1) }
        case .lastUsed:
            // Os usados há mais tempo primeiro; sem data no fim.
            list.sort { ($0.lastUsed ?? .distantFuture) < ($1.lastUsed ?? .distantFuture) }
        }
        return list
    }

    var totalAppsSize: Int64 { apps.reduce(0) { $0 + ($1.size ?? 0) } }

    var selectedApp: UninstallerApp? {
        guard case .app(let p)? = selection else { return nil }
        return apps.first { $0.path == p }
    }

    func icon(for path: String) -> NSImage {
        if let i = icons[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        icons[path] = i
        return i
    }

    // MARK: - Seleção

    func select(_ s: UninstallerSelection) {
        guard selection != s else { return }
        selection = s
        outcome = nil
        switch s {
        case .app: Task { await loadLeftovers() }
        case .orphans:
            checked = []
            if !orphansLoaded { Task { await loadOrphans() } }
        }
    }

    func loadLeftovers() async {
        leftoverGeneration += 1
        let gen = leftoverGeneration
        leftovers = []
        leftoversAppPath = nil
        checked = []
        guard let app = selectedApp, app.protectionReason == nil else {
            leftoversLoading = false
            return
        }
        leftoversLoading = true
        let paths = self.paths
        let found = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.leftovers(for: app, paths: paths)
        }.value
        guard gen == leftoverGeneration else { return }
        leftoversLoading = false
        guard selectedApp?.path == app.path else { return }
        leftovers = found
        leftoversAppPath = app.path
        // Outra cópia instalada com o mesmo bundle id usa as mesmas pastas: nada vem marcado.
        let id = app.bundleID.lowercased()
        let otherCopy = apps.contains { $0.path != app.path && $0.bundleID.lowercased() == id }
        checked = otherCopy ? [] : Set(found.filter(\.checkedByDefault).map(\.path))
    }

    func loadOrphans() async {
        guard !orphansLoading else { return }
        orphansLoading = true
        let installed = apps
        let paths = self.paths
        let candidates = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.orphanCandidates(installed: installed, paths: paths)
        }.value
        // Descarta ids de apps que o macOS conhece em qualquer outro lugar do disco.
        orphans = candidates.filter {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.name) == nil
        }
        // Marcações antigas só valem para o que ainda está na lista nova.
        if selection == .orphans { checked.formIntersection(orphans.map(\.path)) }
        orphansLoading = false
        orphansLoaded = true
    }

    func isChecked(_ path: String) -> Bool { checked.contains(path) }

    func setChecked(_ path: String, _ on: Bool) {
        if on { checked.insert(path) } else { checked.remove(path) }
    }

    func setAll(_ items: [UninstallerLeftover], _ on: Bool) {
        for i in items { setChecked(i.path, on) }
    }

    func checkedSize(in items: [UninstallerLeftover]) -> Int64 {
        items.filter { checked.contains($0.path) }.reduce(0) { $0 + $1.size }
    }

    // MARK: - Apps abertos

    func runningInstances(of app: UninstallerApp) -> [NSRunningApplication] {
        guard !app.bundleID.isEmpty else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
            .filter { !$0.isTerminated }
    }

    /// Pede para o app fechar e espera até alguns segundos. Devolve true se fechou.
    func quit(_ app: UninstallerApp) async -> Bool {
        let running = runningInstances(of: app)
        for r in running { r.terminate() }
        for _ in 0..<40 {
            if runningInstances(of: app).isEmpty { objectWillChange.send(); return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        objectWillChange.send()
        return runningInstances(of: app).isEmpty
    }

    // MARK: - Remoção

    /// Desinstala o app (includeApp) ou remove só as sobras marcadas dele.
    func uninstall(_ app: UninstallerApp, includeApp: Bool) async {
        guard !busy, app.protectionReason == nil, !leftoversLoading else { return }
        let items = leftoversAppPath == app.path ? leftovers.filter { checked.contains($0.path) } : []
        if !includeApp && items.isEmpty { return }

        if includeApp, !runningInstances(of: app).isEmpty {
            let a = NSAlert()
            a.messageText = "\(app.name) está aberto"
            a.informativeText = "Para desinstalar, o app precisa ser encerrado. Trabalhos não salvos nele podem ser perdidos."
            a.alertStyle = .warning
            a.addButton(withTitle: "Encerrar e continuar")
            a.addButton(withTitle: "Cancelar")
            guard a.runModal() == .alertFirstButtonReturn else { return }
            busy = true
            let closed = await quit(app)
            busy = false
            if !closed {
                outcome = UninstallerOutcome(title: "\(app.name) não foi encerrado",
                                             hint: "Feche o app manualmente (ou force o encerramento) e tente de novo.")
                return
            }
        }

        let total = items.reduce(0) { $0 + $1.size } + (includeApp ? (app.size ?? 0) : 0)
        var lines: [String] = []
        if includeApp { lines.append("• \(app.name).app — \(formatBytes(app.size ?? 0))") }
        lines += Self.summaryLines(items)
        let title = includeApp ? "Desinstalar \(app.name)?" : "Remover as sobras de \(app.name)?"
        let msg = lines.joined(separator: "\n") + "\n\nTotal: \(formatBytes(total)). Os itens vão para a Lixeira."
        guard FileOps.confirm(title: title, message: msg) else { return }

        busy = true
        let appPath = includeApp ? app.path : nil
        let root = app.ownedByRoot
        let paths = items.map(\.path)
        let doneTitle = includeApp ? "\(app.name) foi desinstalado" : "Sobras de \(app.name) removidas"
        let result = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.remove(appPath: appPath, appOwnedByRoot: root, leftovers: paths, title: doneTitle)
        }.value
        busy = false
        outcome = result
        history.record(app: app.name, action: includeApp ? .uninstall : .leftovers,
                       paths: result.movedPaths, bytes: result.freed)

        if result.appRemoved {
            apps.removeAll { $0.path == app.path }
            icons[app.path] = nil
            if leftoversAppPath == app.path {
                leftovers = []
                leftoversAppPath = nil
                checked = []
            }
            orphansLoaded = false
        } else if selectedApp?.path == app.path {
            await loadLeftovers()
            if let i = apps.firstIndex(where: { $0.path == app.path }) {
                let p = app.path
                let s = await Task.detached { DiskUsage.size(of: p) }.value
                apps[i].size = s.bytes
            }
        }
    }

    // MARK: - Resetar

    /// Tipos de sobra que `reset` não mexe (não são dados do app: agendadores e scripts instalados).
    private static let resetSkippedKinds: Set<String> = ["LaunchAgents", "Application Scripts"]

    /// Move para a Lixeira só os dados do usuário (preferências, caches, dados, containers), mantendo o .app.
    func reset(_ app: UninstallerApp) async {
        guard !busy, app.protectionReason == nil else { return }

        if !runningInstances(of: app).isEmpty {
            let a = NSAlert()
            a.messageText = "\(app.name) está aberto"
            a.informativeText = "Não dá para resetar um app em uso: ele recriaria os dados na hora. "
                + "Encerre o app primeiro. Trabalhos não salvos nele podem ser perdidos."
            a.alertStyle = .warning
            a.addButton(withTitle: "Encerrar o app primeiro")
            a.addButton(withTitle: "Cancelar")
            guard a.runModal() == .alertFirstButtonReturn else { return }
            busy = true
            let closed = await quit(app)
            busy = false
            if !closed {
                outcome = UninstallerOutcome(title: "\(app.name) não foi encerrado",
                                             hint: "Feche o app manualmente (ou force o encerramento) e tente de novo.")
                return
            }
        }

        busy = true
        let paths = self.paths
        let found = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.leftovers(for: app, paths: paths)
        }.value
        busy = false
        let items = found.filter { $0.checkedByDefault && !Self.resetSkippedKinds.contains($0.kind) }
        guard !items.isEmpty else {
            outcome = UninstallerOutcome(title: "Nada para resetar em \(app.name)",
                                         hint: "O app não guardou preferências nem dados em ~/Library que o FileDiet reconheça com segurança.")
            return
        }

        let total = items.reduce(0) { $0 + $1.size }
        var msg = "O app \(app.name) é mantido, mas estes dados do usuário vão para a Lixeira:\n\n"
            + Self.summaryLines(items, limit: 12).joined(separator: "\n")
            + "\n\nTotal: \(formatBytes(total))."
            + "\n\nAtenção: o app perde as configurações, contas conectadas e dados locais, e volta como se fosse a primeira vez que você o abre. "
            + "Dá para recuperar pela Lixeira ou pela aba Histórico enquanto ela não for esvaziada."
        if apps.contains(where: { $0.path != app.path && $0.bundleID.lowercased() == app.bundleID.lowercased() }) {
            msg += "\n\nHá outra cópia deste app instalada: ela usa os mesmos dados e também será resetada."
        }
        guard FileOps.confirm(title: "Resetar \(app.name)?", message: msg, button: "Resetar") else { return }

        busy = true
        let paths2 = items.map(\.path)
        let result = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.remove(appPath: nil, appOwnedByRoot: false, leftovers: paths2,
                                      title: "\(app.name) foi resetado")
        }.value
        busy = false
        outcome = result
        history.record(app: app.name, action: .reset, paths: result.movedPaths, bytes: result.freed)
        if selectedApp?.path == app.path { await loadLeftovers() }
    }

    func removeOrphans() async {
        guard !busy else { return }
        let items = orphans.filter { checked.contains($0.path) }
        guard !items.isEmpty else { return }
        let total = items.reduce(0) { $0 + $1.size }
        let msg = Self.summaryLines(items).joined(separator: "\n")
            + "\n\nTotal: \(formatBytes(total)). Confira se nenhum destes pertence a um app que você ainda usa "
            + "(por exemplo, instalado fora da pasta Aplicativos). Os itens vão para a Lixeira."
        guard FileOps.confirm(title: "Remover \(items.count) sobra(s) órfã(s)?", message: msg) else { return }

        busy = true
        let paths = items.map(\.path)
        let result = await Task.detached(priority: .userInitiated) {
            UninstallerScanner.remove(appPath: nil, appOwnedByRoot: false, leftovers: paths,
                                      title: "Sobras órfãs removidas")
        }.value
        busy = false
        outcome = result
        history.record(app: "Sobras órfãs", action: .leftovers, paths: result.movedPaths, bytes: result.freed)
        orphansLoaded = false
        await loadOrphans()
    }

    private static func summaryLines(_ items: [UninstallerLeftover], limit: Int = 8) -> [String] {
        var lines = items.prefix(limit).map { "• \($0.kind)/\($0.name) — \(formatBytes($0.size))" }
        if items.count > limit { lines.append("• e mais \(items.count - limit) item(ns)") }
        return lines
    }
}
