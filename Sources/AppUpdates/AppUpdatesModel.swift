import AppKit
import Foundation

@MainActor
final class AppUpdatesModel: ObservableObject {
    @Published private(set) var items: [AppUpdateItem] = []
    @Published private(set) var isChecking = false
    @Published private(set) var checked = 0
    @Published private(set) var total = 0
    @Published private(set) var lastChecked: Date?
    @Published private(set) var brewAvailable = AppUpdatesScanner.brewExecutable() != nil
    @Published private(set) var copiedID: String?
    @Published var onlyUpdates = false

    private var task: Task<Void, Never>?
    private static let cacheLifetime: TimeInterval = 10 * 60

    init() {}

    var updates: [AppUpdateItem] { items.filter { $0.updateInfo != nil } }
    var failedCount: Int { items.filter { if case .failed = $0.status { true } else { false } }.count }
    var uncheckedCount: Int { items.filter { $0.status == .unchecked }.count }
    var visible: [AppUpdateItem] { onlyUpdates ? updates : items }

    var summary: String {
        let n = updates.count
        return n == 1 ? "1 app com atualização" : "\(n) apps com atualização"
    }

    var failureNote: String? {
        let f = failedCount
        guard f > 0 else { return nil }
        return f == 1 ? "não foi possível consultar 1 app" : "não foi possível consultar \(f) apps"
    }

    /// Chamado ao abrir o módulo: reaproveita a última verificação por alguns minutos.
    func refresh() {
        if isChecking { return }
        if let t = lastChecked, Date().timeIntervalSince(t) < Self.cacheLifetime, !items.isEmpty { return }
        check()
    }

    func check() {
        guard !isChecking else { return }
        isChecking = true
        checked = 0
        brewAvailable = AppUpdatesScanner.brewExecutable() != nil
        task = Task { [weak self] in
            let apps = await Task.detached(priority: .utility) { AppUpdatesScanner.discoverApps() }.value
            guard let self else { return }
            self.total = apps.count
            let result = await AppUpdatesScanner.checkAll(apps: apps) { done in
                Task { @MainActor [weak self] in self?.checked = done }
            }
            self.items = result
            self.lastChecked = Date()
            self.isChecking = false
            self.checked = self.total
        }
    }

    func cancel() {
        task?.cancel()
    }

    // MARK: Ações (só abrem links ou copiam texto)

    func copyCommand(_ item: AppUpdateItem) {
        guard let cmd = item.updateInfo?.command else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cmd, forType: .string)
        copiedID = item.id
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self?.copiedID == item.id { self?.copiedID = nil }
        }
    }

    func openLink(_ item: AppUpdateItem) {
        guard let u = item.updateInfo?.url, ["https", "macappstore"].contains(u.scheme ?? "") else { return }
        NSWorkspace.shared.open(u)
    }

    // MARK: Demonstração (usada só pelo SelfTest)

    func loadDemo() {
        func app(_ n: String, _ v: String, id: String) -> InstalledApp {
            InstalledApp(name: n, version: v, build: v, bundleID: id, path: "/Applications/\(n).app",
                         feedURL: nil, isAppStore: false)
        }
        func upd(_ s: UpdateSource, _ v: String, token: String? = nil) -> UpdateStatus {
            .update(UpdateInfo(source: s, newVersion: v, caskToken: token, url: URL(string: "https://example.com")))
        }
        items = [
            AppUpdateItem(app: app("Firefox", "133.0", id: "org.mozilla.firefox"), status: upd(.homebrew, "134.0.2", token: "firefox")),
            AppUpdateItem(app: app("Rectangle", "0.80", id: "com.knollsoft.Rectangle"), status: upd(.sparkle, "0.84")),
            AppUpdateItem(app: app("Keynote Pro", "13.1", id: "x.keynote"), status: upd(.appStore, "14.2")),
            AppUpdateItem(app: app("Visual Studio Code", "1.9.0", id: "com.microsoft.VSCode"), status: upd(.homebrew, "1.10.1", token: "visual-studio-code")),
            AppUpdateItem(app: app("IINA", "1.3.5", id: "com.colliderli.iina"), status: .upToDate),
            AppUpdateItem(app: app("The Unarchiver", "4.3.8", id: "cx.c3.theunarchiver"), status: .upToDate),
            AppUpdateItem(app: app("Velho App", "2.0", id: "x.old"), status: .failed("tempo esgotado")),
            AppUpdateItem(app: app("Sem Fonte", "1.0", id: "x.none"), status: .unchecked),
        ]
        total = items.count; checked = total
        lastChecked = Date()
        brewAvailable = true
    }
}
