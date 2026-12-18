import AppKit
import SwiftUI

/// Mensagem mostrada depois de uma ação.
struct StartupOutcome: Identifiable, Sendable, Equatable {
    let id = UUID()
    var ok: Bool
    var text: String
}

@MainActor
final class StartupModel: ObservableObject {
    @Published private(set) var loginItems: [StartupItem] = []
    @Published private(set) var loginResult: StartupLoginResult = .ok([])
    @Published private(set) var userAgents: [StartupItem] = []
    @Published private(set) var systemItems: [StartupItem] = []
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    /// Item com ação em andamento.
    @Published private(set) var busyID: String?
    @Published var outcome: StartupOutcome?

    private var icons: [String: NSImage] = [:]
    private let exec: StartupExec

    init() { exec = .live }

    var allItems: [StartupItem] { loginItems + userAgents + systemItems }
    var brokenCount: Int { allItems.filter(\.broken).count }
    var runningCount: Int {
        allItems.filter { if case .running = $0.state { true } else { false } }.count
    }
    var busy: Bool { busyID != nil }

    /// A pessoa já pediu para ver os itens de sessão (e o macOS já mostrou o pedido de Automação uma vez).
    private var loginAllowed: Bool { UserDefaults.standard.bool(forKey: "startup.loginAllowed") }

    /// Botão "Ver apps que abrem ao entrar": daqui em diante, lê sempre.
    func allowLoginItems() async {
        UserDefaults.standard.set(true, forKey: "startup.loginAllowed")
        await reload()
    }

    func loadIfNeeded() async {
        if !loaded && !loading { await reload() }
    }

    func reload() async {
        guard !loading else { return }
        loading = true
        let login = loginAllowed
        let snap = await Task.detached(priority: .userInitiated) { StartupScanner.scan(includeLogin: login) }.value
        loginResult = snap.login
        if case .ok(let items) = snap.login { loginItems = items } else { loginItems = [] }
        userAgents = snap.userAgents
        systemItems = snap.systemItems
        loading = false
        loaded = true
    }

    func icon(for item: StartupItem) -> NSImage? {
        guard let app = item.appPath else { return nil }
        if let i = icons[app] { return i }
        let i = NSWorkspace.shared.icon(forFile: app)
        icons[app] = i
        return i
    }

    // MARK: - Ações

    func toggle(_ item: StartupItem) {
        let enable = item.disabled
        if item.kind == .systemDaemon {
            let verb = enable ? "Ativar" : "Desativar"
            guard FileOps.confirm(title: "\(verb) \(item.name)?",
                                  message: "O serviço \(item.label) "
                                    + (enable ? "volta a ser carregado pelo macOS." : "vai ser parado e não abre mais ao ligar o Mac.")
                                    + " O macOS vai pedir a sua senha de administrador.",
                                  button: verb)
            else { return }
        }
        perform(item) { exec in StartupActions.setEnabled(item, enabled: enable, exec: exec) }
    }

    func remove(_ item: StartupItem) {
        let title: String
        let message: String
        let button: String
        switch item.kind {
        case .loginItem:
            title = "Remover \(item.name) dos itens de sessão?"
            message = "O app não vai mais abrir sozinho quando você entrar. Ele continua instalado."
            button = "Remover da lista"
        case .userAgent:
            title = "Remover o agente \(item.name)?"
            message = "O agente \(item.label) vai ser parado e o arquivo \(item.plistPath ?? "") vai para a Lixeira."
                + (item.broken ? " O programa que ele abria já não existe." : " Se o app dono ainda estiver instalado, ele pode recriar o agente.")
            button = "Mover para a Lixeira"
        case .systemAgent, .systemDaemon:
            title = "Remover \(item.name) do sistema?"
            message = "O item \(item.label) vai ser parado e o arquivo \(item.plistPath ?? "") vai para a sua Lixeira. "
                + "Como ele fica numa pasta do sistema, o macOS vai pedir a sua senha de administrador."
            button = "Mover para a Lixeira"
        }
        guard FileOps.confirm(title: title, message: message, button: button) else { return }
        perform(item) { exec in StartupActions.remove(item, exec: exec) }
    }

    func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    private func perform(_ item: StartupItem,
                         _ action: @escaping @Sendable (StartupExec) -> StartupActionResult) {
        guard busyID == nil else { return }
        busyID = item.id
        outcome = nil
        let exec = self.exec
        Task {
            let r = await Task.detached(priority: .userInitiated) { action(exec) }.value
            busyID = nil
            if !r.canceled { outcome = StartupOutcome(ok: r.ok, text: r.message) }
            await reload()
        }
    }
}
