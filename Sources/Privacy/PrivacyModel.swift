import AppKit
import SwiftUI

enum PrivacyCheckState { case on, off, mixed }

@MainActor
final class PrivacyModel: ObservableObject {
    @Published private(set) var browsers: [PrivacyBrowserResult] = []
    @Published private(set) var system: PrivacySystemResult?
    @Published private(set) var isScanning = false
    @Published private(set) var isCleaning = false
    @Published private(set) var scannedAt: Date?
    @Published private(set) var report: PrivacyReport?
    /// Ids dos navegadores abertos agora.
    @Published private(set) var running: Set<String> = []
    /// Navegadores que receberam o pedido de encerrar e ainda estão fechando.
    @Published private(set) var quitting: Set<String> = []
    /// Navegadores que não encerraram depois do pedido educado.
    @Published private(set) var stubborn: Set<String> = []
    @Published var selection: Set<String> = []
    /// Linhas com a lista de perfis aberta, e outras seções expansíveis.
    @Published var expanded: Set<String> = []

    private let home: String
    private let actions: PrivacyActions
    private var knownIDs: Set<String> = []
    private var icons: [String: NSImage] = [:]

    init() {
        home = FileManager.default.homeDirectoryForCurrentUser.path
        actions = .live
    }

    /// Para testes: outra pasta pessoal e ações de limpeza que não usam a Lixeira.
    init(home: String, actions: PrivacyActions) {
        self.home = home
        self.actions = actions
    }

    var hasResults: Bool { scannedAt != nil }
    var isBusy: Bool { isScanning || isCleaning }

    var needsFullDiskAccess: Bool {
        browsers.contains(where: \.needsAccess) || system?.needsAccess == true
    }

    // MARK: Escanear

    func scanIfNeeded() {
        if !hasResults && !isBusy { scan() }
    }

    func scan() {
        guard !isBusy else { return }
        isScanning = true
        refreshRunning()
        let home = self.home
        let apps = Dictionary(uniqueKeysWithValues: PrivacyBrowser.all.map { b in
            (b.id, b.bundleIDs.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
                .first?.path)
        })
        Task {
            async let sys = Task.detached { PrivacyScanner.scanSystem(home: home) }.value
            var found: [PrivacyBrowserResult] = []
            await withTaskGroup(of: PrivacyBrowserResult?.self) { group in
                for b in PrivacyBrowser.all {
                    let app = apps[b.id] ?? nil
                    group.addTask { PrivacyScanner.scan(b, home: home, appPath: app) }
                }
                for await r in group { if let r { found.append(r) } }
            }
            let order = PrivacyBrowser.all.map(\.id)
            found.sort { (order.firstIndex(of: $0.id) ?? 0) < (order.firstIndex(of: $1.id) ?? 0) }
            let systemResult = await sys
            apply(found, systemResult)
        }
    }

    private func apply(_ found: [PrivacyBrowserResult], _ sys: PrivacySystemResult) {
        let all = found.flatMap(\.items) + sys.items
        let ids = Set(all.map(\.id))
        // Mantém o que o usuário escolheu; itens novos entram com o padrão do tipo.
        var sel = selection.intersection(ids)
        for item in all where !knownIDs.contains(item.id) && item.kind.defaultOn { sel.insert(item.id) }
        knownIDs = ids
        browsers = found
        system = sys
        selection = sel
        scannedAt = Date()
        isScanning = false
    }

    // MARK: Navegadores abertos

    func refreshRunning() {
        var now = Set<String>()
        for b in PrivacyBrowser.all where b.bundleIDs.contains(where: {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }) {
            now.insert(b.id)
        }
        if now != running { running = now }
        let gone = stubborn.subtracting(now)
        if !gone.isEmpty { stubborn.subtract(gone) }
    }

    func isBlocked(_ item: PrivacyItem) -> Bool { running.contains(item.ownerID) }

    /// Pede ao navegador que encerre, como o comando Encerrar do menu.
    func quit(_ b: PrivacyBrowser) {
        guard FileOps.confirm(title: "Encerrar o \(b.name)?",
                              message: "O FileDiet vai pedir ao \(b.name) que feche, como o comando Encerrar do "
                                + "menu. Se houver algo a salvar ou downloads em andamento, o próprio navegador "
                                + "pode perguntar antes.",
                              button: "Encerrar") else { return }
        for app in apps(of: b) { app.terminate() }
        stubborn.remove(b.id)
        quitting.insert(b.id)
        Task {
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(500))
                refreshRunning()
                if !running.contains(b.id) { break }
            }
            quitting.remove(b.id)
            if running.contains(b.id) { stubborn.insert(b.id) }
        }
    }

    /// Só depois de o usuário confirmar de novo: fecha à força, sem dar chance de salvar.
    func forceQuit(_ b: PrivacyBrowser) {
        guard FileOps.confirm(title: "Forçar o encerramento do \(b.name)?",
                              message: "O \(b.name) não fechou sozinho (pode haver uma janela esperando resposta). "
                                + "Forçar fecha na hora: abas, formulários e downloads em andamento podem se perder.",
                              button: "Forçar encerramento") else { return }
        for app in apps(of: b) { app.forceTerminate() }
        Task {
            try? await Task.sleep(for: .seconds(1))
            refreshRunning()
        }
    }

    private func apps(of b: PrivacyBrowser) -> [NSRunningApplication] {
        b.bundleIDs.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    }

    // MARK: Seleção

    func state(_ items: [PrivacyItem]) -> PrivacyCheckState {
        let n = items.reduce(0) { $0 + (selection.contains($1.id) ? 1 : 0) }
        if n == 0 { return .off }
        return n == items.count ? .on : .mixed
    }

    func toggle(_ items: [PrivacyItem]) {
        let ids = items.map(\.id)
        if state(items) == .on { selection.subtract(ids) } else { selection.formUnion(ids) }
    }

    func expandedBinding(_ id: String) -> Binding<Bool> {
        Binding(get: { self.expanded.contains(id) },
                set: { if $0 { self.expanded.insert(id) } else { self.expanded.remove(id) } })
    }

    func toggleExpanded(_ id: String) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    /// Itens de um navegador agrupados por tipo, na ordem do catálogo.
    func groups(_ items: [PrivacyItem]) -> [(kind: PrivacyKind, items: [PrivacyItem])] {
        PrivacyKind.allCases.compactMap { k in
            let list = items.filter { $0.kind == k }
            return list.isEmpty ? nil : (k, list)
        }
    }

    private var allItems: [PrivacyItem] { browsers.flatMap(\.items) + (system?.items ?? []) }

    /// Selecionados e liberados (navegador fechado).
    var chosen: [PrivacyItem] {
        allItems.filter { selection.contains($0.id) && !isBlocked($0) }
    }

    var selectedBytes: Int64 { chosen.reduce(0) { $0 + $1.bytes } }
    var selectedCount: Int { chosen.count }
    var blockedSelectedCount: Int { allItems.filter { selection.contains($0.id) && isBlocked($0) }.count }

    func icon(for r: PrivacyBrowserResult) -> NSImage? {
        guard let path = r.appPath else { return nil }
        if let i = icons[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        icons[path] = i
        return i
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func dismissReport() { report = nil }

    // MARK: Limpar

    func cleanSelected() {
        guard !isBusy else { return }
        refreshRunning()
        let items = chosen
        guard !items.isEmpty else { return }

        var lines: [String] = []
        let names = Dictionary(uniqueKeysWithValues: PrivacyBrowser.all.map { ($0.id, $0.name) })
        let owners = [PrivacyBrowser.all.map(\.id), [PrivacyItem.systemID]].flatMap { $0 }
        for owner in owners {
            let mine = items.filter { $0.ownerID == owner }
            guard !mine.isEmpty else { continue }
            for (kind, list) in groups(mine) {
                let who = names[owner] ?? "Sistema"
                let profiles = list.count > 1 ? " (\(list.count) perfis)" : ""
                let size = kind == .quickLook ? "redefinir" : formatBytes(list.reduce(0) { $0 + $1.bytes })
                lines.append("• \(who) — \(kind.title)\(profiles): \(size)")
            }
        }
        var message = lines.joined(separator: "\n")
        if items.contains(where: { $0.kind == .cookies }) {
            message += "\n\nCom os cookies apagados, você sai das contas nesses sites."
        }
        message += "\n\nOs arquivos vão para a Lixeira; dá para recuperá-los enquanto ela não for esvaziada."
        guard FileOps.confirm(title: "Limpar \(formatBytes(selectedBytes)) de dados de navegação?",
                              message: message) else { return }

        isCleaning = true
        let actions = self.actions
        Task {
            // Algum navegador pode ter sido aberto enquanto o aviso estava na tela.
            refreshRunning()
            let free = items.filter { !isBlocked($0) }
            let r = await Task.detached { PrivacyScanner.clean(free, actions: actions) }.value
            report = r
            isCleaning = false
            scan()
        }
    }
}
