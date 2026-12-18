import AppKit
import SwiftUI

/// Estado do atualizador: verificação (automática e manual), download, verificação e instalação.
@MainActor
final class UpdaterModel: ObservableObject {
    enum Phase: Equatable {
        case idle, checking, available
        case downloading(Double)
        case verifying, installing
        case failed(String)
    }

    private enum Key {
        static let autoCheck = "updater.autoCheck"
        static let lastCheck = "updater.lastCheck"
        static let skipped = "updater.skippedVersion"
    }

    /// Intervalo entre verificações automáticas com o app aberto (ao abrir, verifica sempre).
    static let interval: TimeInterval = 15 * 60
    /// Ao voltar para o app: verifica se a última verificação tem mais que isto.
    static let activeInterval: TimeInterval = 5 * 60

    @Published var autoCheck: Bool {
        didSet { defaults.set(autoCheck, forKey: Key.autoCheck) }
    }
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var release: UpdaterRelease?
    /// Faixa "Nova versão disponível" fechada pelo usuário nesta sessão (ou versão pulada).
    @Published private(set) var bannerHidden = false

    private(set) var currentVersion = UpdaterVersion.running
    private let defaults = UserDefaults.standard
    private var launchChecked = false
    private var work: Task<Void, Never>?
    private var scheduler: Task<Void, Never>?
    private var window: NSWindow?
    private var windowDelegate: UpdaterWindowDelegate?

    init() {
        defaults.register(defaults: [Key.autoCheck: true])
        autoCheck = defaults.bool(forKey: Key.autoCheck)
    }

    var isBusy: Bool {
        switch phase {
        case .checking, .downloading, .verifying, .installing: true
        default: false
        }
    }

    var currentVersionText: String { currentVersion?.description ?? "?" }

    /// Versão nova a anunciar na faixa do topo da janela; nil se não houver ou se a faixa foi fechada.
    var bannerRelease: UpdaterRelease? { bannerHidden ? nil : newRelease }

    /// Versão publicada mais nova que a em uso (mesmo com a faixa fechada).
    var newRelease: UpdaterRelease? {
        guard let r = release, let c = currentVersion, r.version > c else { return nil }
        return r
    }

    /// Botão "Atualizar" da faixa: abre a janela da atualização já encontrada.
    func showUpdate() {
        guard release != nil else { return }
        if phase == .idle { phase = .available }
        showWindow()
    }

    func hideBanner() { bannerHidden = true }

    /// Modo de teste: finge uma versão nova publicada, sem rede.
    func loadDemo() {
        guard let v = UpdaterVersion("0.7.0") else { return }
        if currentVersion == nil { currentVersion = UpdaterVersion("0.6.0") }
        release = UpdaterRelease(tag: "v0.7.0", version: v, title: "FileDiet 0.7.0", notes: "",
                                 page: URL(string: "https://github.com")!, assets: [])
    }

    // MARK: Verificação

    /// Ao abrir o app, a cada 15 min com ele aberto e ao voltar para ele (5 min desde a última): a faixa de
    /// versão nova aparece logo depois da release. Fica bem abaixo do limite da API do GitHub (60/h).
    func checkOnLaunch() {
        guard !launchChecked else { return }
        launchChecked = true
        scheduler = Task { [weak self] in
            // Ao abrir: verifica sempre (com a opção ligada), para a faixa de versão nova aparecer logo.
            if let self, self.autoCheck, !self.isBusy { self.check(manual: false) }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5 * 60))
                self?.checkIfDue()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue(after: Self.activeInterval) }
        }
    }

    private func checkIfDue(after interval: TimeInterval = UpdaterModel.interval) {
        guard autoCheck, !isBusy, window == nil else { return }
        let last = defaults.double(forKey: Key.lastCheck)
        guard Date().timeIntervalSince1970 - last >= interval else { return }
        check(manual: false)
    }

    /// Comando de menu "Verificar atualizações…".
    func checkManually() {
        if window != nil, release != nil { showWindow(); return }
        check(manual: true)
    }

    private func check(manual: Bool) {
        guard !isBusy else { return }
        phase = .checking
        UpdaterLog.write("verificando (\(manual ? "manual" : "automático")); versão atual \(currentVersionText)")
        work = Task {
            do {
                let r = try await UpdaterChecker.fetchLatest()
                defaults.set(Date().timeIntervalSince1970, forKey: Key.lastCheck)
                UpdaterLog.write("mais recente publicada: \(r.version)")
                guard let current = currentVersion, r.version > current else {
                    phase = .idle
                    if manual {
                        alert("Você já tem a versão mais recente",
                              "O FileDiet \(currentVersionText) é a versão mais recente disponível.")
                    }
                    return
                }
                if !manual, defaults.string(forKey: Key.skipped) == r.version.description {
                    UpdaterLog.write("versão \(r.version) foi pulada pelo usuário")
                    phase = .idle
                    return
                }
                release = r
                bannerHidden = false
                phase = .available
                // Automática: só a faixa no topo da janela (sem abrir janela sozinha). Manual: abre já.
                if manual { showWindow() }
            } catch {
                UpdaterLog.write("falha na verificação: \(error.localizedDescription)")
                phase = .idle
                if manual { alert("Não foi possível verificar atualizações", error.localizedDescription) }
            }
        }
    }

    // MARK: Botões da janela

    func remindLater() {
        UpdaterLog.write("lembrar depois")
        closeWindow()
    }

    func skipVersion() {
        if let r = release {
            defaults.set(r.version.description, forKey: Key.skipped)
            UpdaterLog.write("versão \(r.version) pulada")
        }
        bannerHidden = true
        closeWindow()
    }

    func openReleasePage() {
        if let r = release { NSWorkspace.shared.open(r.page) }
    }

    func cancelDownload() {
        work?.cancel()
    }

    func installNow() {
        guard let r = release, !isBusy else { return }
        guard let zip = r.zipAsset else {
            phase = .failed("A versão \(r.version) não tem o pacote FileDiet-\(r.version).zip. "
                + "Baixe-a pela página da release.")
            return
        }
        guard let sum = r.checksumAsset else {
            UpdaterLog.write("versão \(r.version) sem .sha256; instalação automática recusada")
            phase = .failed("A versão \(r.version) foi publicada sem o arquivo de verificação (SHA-256). "
                + "Por segurança, ela não será instalada automaticamente: baixe-a pela página da release.")
            return
        }
        let requirement: String
        do { requirement = try UpdaterVerifier.runningRequirement() } catch {
            UpdaterLog.write("recusado: \(error.localizedDescription)")
            phase = .failed(error.localizedDescription)
            return
        }
        let plan = UpdaterInstaller.plan()
        if plan.outsideApplications {
            let ok = FileOps.confirm(
                title: "Instalar em /Applications?",
                message: "Este FileDiet está aberto de fora da pasta Aplicativos (\(plan.currentPath)). "
                    + "A versão \(r.version) será instalada em \(plan.target)"
                    + (FileManager.default.fileExists(atPath: plan.target)
                        ? ", e a cópia que já está lá irá para a Lixeira." : "."),
                button: "Instalar")
            guard ok else { return }
        }
        // Nunca troca uma cópia de mesma versão ou mais nova pela anunciada (sem rebaixar a versão).
        if let installed = UpdaterInstaller.installedVersion(at: plan.target), installed >= r.version {
            phase = .failed("Já existe o FileDiet \(installed) em \(plan.target), igual ou mais recente que a "
                + "versão \(r.version). Nada foi instalado.")
            return
        }

        UpdaterLog.write("atualizando para \(r.version): destino \(plan.target)\(plan.needsAdmin ? " (administrador)" : "")")
        phase = .downloading(0)
        work = Task {
            var workDir: URL?
            do {
                let dir = try UpdaterVerifier.makeWorkDir()
                workDir = dir
                let expected = UpdaterVerifier.parseChecksum(try await UpdaterDownloader.fetchText(sum.url))
                guard let expected else {
                    throw UpdaterError.message("O arquivo de verificação (SHA-256) da versão \(r.version) é inválido.")
                }
                let zipURL = dir.appendingPathComponent(zip.name)
                let actual = try await UpdaterDownloader.download(zip.url, to: zipURL, expectedSize: zip.size) { p in
                    Task { @MainActor in
                        if case .downloading = self.phase { self.phase = .downloading(p) }
                    }
                }
                try Task.checkCancellation()
                guard actual == expected else {
                    UpdaterLog.write("SHA-256 diferente: esperado \(expected), obtido \(actual)")
                    throw UpdaterError.message("O pacote baixado não confere com o SHA-256 publicado. "
                        + "Ele pode estar corrompido ou ter sido alterado; nada foi instalado.")
                }
                UpdaterLog.write("SHA-256 confere")
                phase = .verifying
                let version = r.version
                let verified = try await Task.detached(priority: .userInitiated) {
                    try UpdaterVerifier.extractAndVerify(zip: zipURL, workDir: dir, version: version,
                                                         requirement: requirement)
                }.value
                UpdaterLog.write("pacote verificado: \(verified.path)")
                try Task.checkCancellation()

                phase = .installing
                if plan.needsAdmin {
                    let args = UpdaterInstaller.arguments(plan: plan, newApp: verified, requirement: requirement,
                                                          workDir: dir, reopen: String(getuid()))
                    let res = await Task.detached {
                        UpdaterInstaller.launchAsAdmin(arguments: args, version: version)
                    }.value
                    if res.canceled { throw UpdaterError.message("A senha de administrador não foi informada; nada foi instalado.") }
                    guard res.ok else { throw UpdaterError.message("Não foi possível iniciar o instalador: \(res.output)") }
                } else {
                    let args = UpdaterInstaller.arguments(plan: plan, newApp: verified, requirement: requirement,
                                                          workDir: dir, reopen: "user")
                    try UpdaterInstaller.launch(arguments: args)
                }
                UpdaterLog.write("instalador iniciado; fechando o app")
                NSApp.terminate(nil)
            } catch {
                if let workDir { try? FileManager.default.removeItem(at: workDir) }
                if error is CancellationError || Task.isCancelled {
                    UpdaterLog.write("atualização cancelada")
                    phase = window == nil ? .idle : .available
                } else {
                    UpdaterLog.write("falha na atualização: \(error.localizedDescription)")
                    phase = .failed(error.localizedDescription)
                    if window == nil { showWindow() }
                }
            }
        }
    }

    // MARK: Janela

    private func showWindow() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Atualização do FileDiet"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: UpdaterView(model: self))
            let d = UpdaterWindowDelegate { [weak self] in self?.windowClosed() }
            w.delegate = d
            windowDelegate = d
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func closeWindow() {
        window?.close()
    }

    private func windowClosed() {
        if isBusy, phase != .installing { work?.cancel() }
        window = nil
        windowDelegate = nil
        if !isBusy { phase = .idle }
    }

    private func alert(_ title: String, _ message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.addButton(withTitle: "OK")
        a.runModal()
    }
}

final class UpdaterWindowDelegate: NSObject, NSWindowDelegate {
    let onClose: @MainActor () -> Void

    init(onClose: @escaping @MainActor () -> Void) { self.onClose = onClose }

    func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose() }
    }
}

/// Itens do menu do app. O modelo não é observado aqui (o progresso do download refaria os menus a cada
/// passo): quem observa é o botão, uma view pequena.
struct UpdaterCommands: Commands {
    let model: UpdaterModel

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            CheckForUpdatesButton(model: model)
        }
    }
}

private struct CheckForUpdatesButton: View {
    @ObservedObject var model: UpdaterModel

    var body: some View {
        Button("Verificar atualizações…") { model.checkManually() }
            .disabled(model.isBusy)
    }
}
