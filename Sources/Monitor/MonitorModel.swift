import Foundation
import ServiceManagement

/// Lê disco, memória e CPU em intervalos longos (30 s; 5 s enquanto o menu está aberto) e dispara os avisos.
@MainActor
final class MonitorModel: ObservableObject {
    enum Key {
        static let showInMenuBar = "monitor.showInMenuBar"
        static let alertsEnabled = "monitor.alertsEnabled"
        static let lowSpaceGB = "monitor.lowSpaceGB"
        static let trashGB = "monitor.trashGB"
        static let downloadsGB = "monitor.downloadsGB"
        static func last(_ k: AlertKind) -> String { "monitor.lastAlert.\(k.rawValue)" }
    }

    @Published private(set) var disk: (total: Int64, free: Int64)?
    @Published private(set) var memory: MemoryStats?
    @Published private(set) var cpu: Double?
    @Published private(set) var trashBytes: Int64?
    @Published private(set) var downloadsBytes: Int64?

    /// Fica fora deste modelo (em `MenuBarSetting`): o `App` observa só a preferência, não as medições que
    /// mudam a cada poucos segundos. Ver o comentário de `MenuBarSetting`.
    var showInMenuBar: Bool {
        get { menuBar.isShown }
        set {
            guard newValue != menuBar.isShown else { return }
            objectWillChange.send()
            menuBar.isShown = newValue
        }
    }
    @Published var alertsEnabled: Bool { didSet { defaults.set(alertsEnabled, forKey: Key.alertsEnabled) } }
    @Published var lowSpaceGB: Double { didSet { defaults.set(lowSpaceGB, forKey: Key.lowSpaceGB) } }
    @Published var trashGB: Double { didSet { defaults.set(trashGB, forKey: Key.trashGB) } }
    @Published var downloadsGB: Double { didSet { defaults.set(downloadsGB, forKey: Key.downloadsGB) } }

    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var loginError: String?

    private let defaults: UserDefaults
    private let menuBar: MenuBarSetting
    private let live: Bool
    private var loop: Task<Void, Never>?
    private var previousTicks: CPUTicks?
    private var pressureHighSince: Date?
    private var lastTrashCheck: Date?
    private var menuVisible = false

    init(live: Bool = true, defaults: UserDefaults = .standard, menuBar: MenuBarSetting? = nil) {
        self.defaults = defaults
        self.live = live
        defaults.register(defaults: [Key.showInMenuBar: true, Key.alertsEnabled: true,
                                     Key.lowSpaceGB: 15.0, Key.trashGB: 2.0, Key.downloadsGB: 10.0])
        self.menuBar = menuBar ?? MenuBarSetting(defaults: defaults)
        alertsEnabled = defaults.bool(forKey: Key.alertsEnabled)
        lowSpaceGB = defaults.double(forKey: Key.lowSpaceGB)
        trashGB = defaults.double(forKey: Key.trashGB)
        downloadsGB = defaults.double(forKey: Key.downloadsGB)
        refreshLoginStatus()
        if live { start() }
    }

    deinit { loop?.cancel() }

    var alertSettings: AlertSettings {
        AlertSettings(enabled: alertsEnabled, lowSpaceGB: lowSpaceGB, lowSpacePercent: 10, trashGB: trashGB,
                      downloadsGB: downloadsGB)
    }

    /// Texto do rótulo da barra de menus.
    var labelText: String { disk.map { MonitorMath.shortBytes($0.free) } ?? "—" }

    // MARK: Ciclo de leitura

    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.sample()
                let seconds: UInt64 = self.menuVisible ? 5 : 30
                try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            }
        }
    }

    /// O menu avisa quando abre/fecha: aberto, atualiza a cada 5 s.
    func setMenuVisible(_ visible: Bool) {
        guard visible != menuVisible else { return }
        menuVisible = visible
        if live { start() }
    }

    func sample(now: Date = Date()) {
        disk = DiskUsage.disk()
        if let t = SystemReader.cpuTicks() {
            if let p = previousTicks { cpu = MonitorMath.cpuUsage(previous: p, current: t) }
            previousTicks = t
        }
        memory = SystemReader.memory()
        if memory?.pressure.isHigh == true {
            if pressureHighSince == nil { pressureHighSince = now }
        } else {
            pressureHighSince = nil
        }
        measureTrashIfDue(now: now)
        evaluateAlerts(now: now)
    }

    private func measureTrashIfDue(now: Date) {
        // Sem o Acesso Total, ler a Lixeira faz o macOS pedir pastas: só mede depois do acesso.
        guard alertsEnabled, FullDiskAccess.isGranted() else { return }
        if let last = lastTrashCheck, now.timeIntervalSince(last) < 30 * 60 { return }
        lastTrashCheck = now
        let path = NSHomeDirectory() + "/.Trash"
        let downloads = NSHomeDirectory() + "/Downloads"
        Task { [weak self] in
            let (bytes, dl) = await Task.detached(priority: .utility) {
                (DiskUsage.size(of: path).bytes, DiskUsage.size(of: downloads).bytes)
            }.value
            self?.trashBytes = bytes
            self?.downloadsBytes = dl
            self?.evaluateAlerts(now: Date())
        }
    }

    private func evaluateAlerts(now: Date) {
        guard live else { return }
        var last: [AlertKind: Date] = [:]
        for k in AlertKind.allCases {
            if let d = defaults.object(forKey: Key.last(k)) as? Date { last[k] = d }
        }
        let inputs = AlertInputs(free: disk?.free, total: disk?.total, trashBytes: trashBytes, downloadsBytes: downloadsBytes,
                                 pressureHighSince: pressureHighSince)
        let messages = AlertEvaluator.evaluate(inputs, settings: alertSettings, lastFired: last, now: now)
        for m in messages {
            defaults.set(now, forKey: Key.last(m.kind))
            Task { await Notifier.post(id: "monitor.\(m.kind.rawValue)", title: m.title, body: m.body) }
        }
    }

    // MARK: Início da sessão

    var launchAtLogin: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }

    var loginStatusText: String {
        switch loginStatus {
        case .enabled: "Ativado: o FileDiet abre quando você inicia a sessão."
        case .requiresApproval: "Aguardando aprovação em Ajustes do Sistema > Geral > Itens de Início."
        case .notRegistered: "Desativado."
        case .notFound: "Indisponível: instale o FileDiet na pasta Aplicativos."
        @unknown default: "Estado desconhecido."
        }
    }

    func refreshLoginStatus() { loginStatus = SMAppService.mainApp.status }

    func setLaunchAtLogin(_ on: Bool) {
        loginError = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        refreshLoginStatus()
    }

    // MARK: Apenas para o SelfTest

    func loadDemo() {
        disk = (total: 994_662_584_320, free: 165_400_000_000)
        memory = MemoryStats(used: 11_300_000_000, compressed: 1_900_000_000, total: 17_179_869_184, pressure: .normal)
        cpu = 0.23
        trashBytes = 3_400_000_000
    }
}

/// Preferência "mostrar o ícone na barra de menus", observada pelo `App` no `MenuBarExtra(isInserted:)`.
///
/// Fica separada do `MonitorModel` de propósito: se o `App` observasse o monitor, cada medição (a cada
/// poucos segundos) refaria o corpo do App; o `MenuBarExtra` então grava de novo o binding e, com
/// `@Published`, isso dispara outra mudança mesmo com o mesmo valor. O laço não parava, a memória subia
/// a vários GB e o app caía por estouro de pilha logo depois de abrir (v0.5.0). Aqui a mudança só é
/// anunciada quando o valor muda de verdade.
@MainActor
final class MenuBarSetting: ObservableObject {
    private let defaults: UserDefaults
    private var stored: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [MonitorModel.Key.showInMenuBar: true])
        stored = defaults.bool(forKey: MonitorModel.Key.showInMenuBar)
    }

    var isShown: Bool {
        get { stored }
        set {
            guard newValue != stored else { return }
            objectWillChange.send()
            stored = newValue
            defaults.set(newValue, forKey: MonitorModel.Key.showInMenuBar)
        }
    }
}
