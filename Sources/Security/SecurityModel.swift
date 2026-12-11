import AppKit
import Foundation

enum TCCState {
    case idle
    case loading
    /// Sem Acesso Total ao Disco (ou banco ilegível).
    case needsAccess
    case loaded
}

@MainActor
final class SecurityModel: ObservableObject {
    @Published var items: [SecurityItem] = []
    @Published var services: [ServiceAccess] = []
    @Published var tccState: TCCState = .idle
    @Published var launchItems: [LaunchItem] = []
    @Published var isLoading = false
    @Published var lastChecked: Date?
    @Published var expanded: Set<String> = []

    /// Usado só pelo teste de tela: finge que o banco de permissões não pôde ser lido.
    var simulateNoFullDiskAccess = false
    /// Usado só pelo teste de tela: lê as permissões de outro banco.
    var tccPathOverride: String?
    private var generation = 0
    private var appCache: [String: AppInfo] = [:]

    init() {}

    struct AppInfo {
        var name: String
        var icon: NSImage
        var path: String?
    }

    func refresh() {
        guard !isLoading else { return }
        isLoading = true
        tccState = .loading
        generation += 1
        let gen = generation
        let simulate = simulateNoFullDiskAccess
        let override = tccPathOverride
        Task.detached(priority: .utility) {
            let items = SecurityReader.collectItems()
            let tcc: SecurityReader.TCCResult = simulate ? .needsAccess(reason: "simulado") : (override.map { SecurityReader.collectTCC(userPath: $0, systemPath: "/nonexistent") } ?? SecurityReader.collectTCC())
            let orphans = SecurityReader.orphanLaunchItems()
            await MainActor.run { [weak self] in
                self?.apply(gen: gen, items: items, tcc: tcc, orphans: orphans)
            }
        }
    }

    private func apply(gen: Int, items: [SecurityItem], tcc: SecurityReader.TCCResult, orphans: [LaunchItem]) {
        guard gen == generation else { return }
        self.items = items
        self.launchItems = orphans
        switch tcc {
        case .needsAccess:
            services = []
            tccState = .needsAccess
        case .loaded(let grouped):
            services = PrivacyService.all.map { svc in
                let apps = (grouped[svc.id] ?? []).sorted {
                    appInfo(for: $0).name.localizedCaseInsensitiveCompare(appInfo(for: $1).name) == .orderedAscending
                }
                return ServiceAccess(service: svc, apps: apps)
            }
            if expanded.isEmpty {
                expanded = Set(services.filter { $0.apps.count > 0 && $0.apps.count <= 6 }.map(\.id))
            }
            tccState = .loaded
        }
        lastChecked = Date()
        isLoading = false
    }

    // MARK: Resumo

    var attentionCount: Int { items.filter { $0.level == .warn || $0.level == .bad }.count }
    var okCount: Int { items.filter { $0.level == .ok }.count }

    // MARK: Apps

    /// Resolve bundle id (ou caminho de programa) em nome e ícone.
    func appInfo(for app: GrantedApp) -> AppInfo {
        if let c = appCache[app.client] { return c }
        let ws = NSWorkspace.shared
        var info: AppInfo
        if app.clientType == 0, let url = ws.urlForApplication(withBundleIdentifier: app.client) {
            let bundle = Bundle(url: url)
            let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            info = AppInfo(name: name, icon: ws.icon(forFile: url.path), path: url.path)
        } else if app.clientType == 1, FileManager.default.fileExists(atPath: app.client) {
            info = AppInfo(name: (app.client as NSString).lastPathComponent, icon: ws.icon(forFile: app.client), path: app.client)
        } else {
            let name = app.clientType == 1 ? (app.client as NSString).lastPathComponent : app.client
            let icon = NSImage(systemSymbolName: "questionmark.app.dashed", accessibilityDescription: nil) ?? NSImage()
            info = AppInfo(name: name, icon: icon, path: nil)
        }
        appCache[app.client] = info
        return info
    }

    func targetName(_ bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return bundleID
    }

    func toggle(_ id: String) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    func open(_ url: String) {
        if let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }
}
