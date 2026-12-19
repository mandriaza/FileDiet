import AppKit
import SwiftUI

/// Acesso Total ao Disco. O macOS não tem janela de "Permitir" para ele: a pessoa liga o app nos Ajustes.
/// Para facilitar: tentar ler um arquivo protegido já põe o FileDiet na lista (desligado); os Ajustes abrem
/// direto nela; um guia explica o único clique que falta; o app percebe sozinho quando o acesso chega.
enum FullDiskAccess {
    /// Locais que só abrem com Acesso Total ao Disco. Vários, porque nem todos existem em toda versão do
    /// macOS (o TCC.db do usuário sumiu em versões novas; sem ele o teste dava "sem acesso" para sempre).
    static var probePaths: [String] {
        ["Library/Application Support/com.apple.TCC/TCC.db", "Library/Mail", "Library/Safari",
         "Library/Messages", "Library/Cookies"].map { CleanupCatalog.h($0) }
            + ["/Library/Application Support/com.apple.TCC"]
    }

    /// Tenta abrir os locais protegidos: um que abra basta. Também é isso que põe o FileDiet na lista dos Ajustes.
    static func isGranted() -> Bool {
        for path in probePaths {
            let fd = open(path, O_RDONLY)
            if fd >= 0 { close(fd); return true }
        }
        return false
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Abre os Ajustes, põe a janela no meio da tela e o guia logo ao lado.
    @MainActor
    static func openSettingsWithGuide() {
        openSettings()
        Task.detached {
            centerSettingsWindow()
            await MainActor.run { FullDiskAccessPanel.show() }
        }
    }

    /// Centraliza a janela dos Ajustes (AppleScript; o macOS pede uma vez a permissão de Automação).
    nonisolated static func centerSettingsWindow() {
        guard let vis = DispatchQueue.main.sync(execute: { NSScreen.main.map { ($0.frame, $0.visibleFrame) } }) else { return }
        let (full, v) = vis
        let w: CGFloat = 820, h: CGFloat = min(680, v.height - 40)
        let left = Int(v.midX - w / 2), top = Int(full.maxY - v.midY - h / 2)
        let script = "tell application \"System Settings\" to set bounds of window 1 to {\(left), \(top), \(left + Int(w)), \(top + Int(h))}"
        for _ in 0..<15 { // espera a janela existir (até ~3 s)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            p.waitUntilExit()
            if p.terminationStatus == 0 { return }
            Thread.sleep(forTimeInterval: 0.2)
        }
    }
}

/// Guia mostrado sobre a janela enquanto a pessoa libera o acesso.
@MainActor
final class FullDiskAccessGuide: ObservableObject {
    static let shared = FullDiskAccessGuide()

    @Published var isShowing = false
    @Published private(set) var granted = FullDiskAccess.isGranted()
    /// Muda a cada vez que o acesso passa a ser concedido (para medir de novo).
    @Published private(set) var grantedCount = 0
    private var watch: Task<Void, Never>?

    /// Enquanto falta o acesso, confere a cada 3 s e ao voltar para o app, com ou sem o guia aberto: a
    /// pessoa pode ligar o FileDiet direto nos Ajustes ou fechar o guia antes. Antes só o guia aberto
    /// conferia, e o acesso liberado só valia depois de reabrir o app (achado pelo dono em 2026-12-19).
    private init() {
        guard !granted else { return }
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }
                if self.check() { return }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                               queue: .main) { _ in
            MainActor.assumeIsolated { _ = FullDiskAccessGuide.shared.check() }
        }
    }

    /// Lê o arquivo protegido; se o acesso acabou de chegar, avisa (as telas medem de novo). true = liberado.
    @discardableResult
    func check() -> Bool {
        guard !granted else { return true }
        guard FullDiskAccess.isGranted() else { return false }
        granted = true
        grantedCount += 1
        watch?.cancel()
        if isShowing { NSApp.activate(ignoringOtherApps: true) } // volta para o FileDiet sozinho
        return true
    }

    /// Abre o guia e os Ajustes.
    func show() {
        check()
        isShowing = true
        guard !granted else { return }
        FullDiskAccess.openSettingsWithGuide()
    }

    func close() {
        isShowing = false
    }

    /// Fecha e abre o FileDiet de novo: em alguns casos o macOS só aplica o acesso a um app reaberto.
    func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"",
                       Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }

    func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
}

struct FullDiskAccessSheet: View {
    @ObservedObject var guide: FullDiskAccessGuide

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: guide.granted ? "checkmark.shield.fill" : "lock.shield")
                    .font(.system(size: 30)).foregroundStyle(Theme.gradient)
                VStack(alignment: .leading, spacing: 2) {
                    Text(guide.granted ? "Acesso liberado" : "Liberar Acesso Total ao Disco").font(.title3.bold())
                    Text(guide.granted ? "O FileDiet já consegue ler todas as pastas. Medindo de novo…"
                                       : "O macOS não deixa nenhum app pedir isso: é você quem liga, uma vez só.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !guide.granted {
                VStack(alignment: .leading, spacing: 10) {
                    step(1, "Os Ajustes do Sistema abriram na lista Acesso Total ao Disco.")
                    step(2, "Ligue a chave do FileDiet. Se ele não estiver na lista, clique em + e escolha o FileDiet em Aplicativos.")
                    step(3, "Já aparece ligado e mesmo assim não funciona? Selecione o FileDiet, clique em − para tirá-lo da lista e adicione de novo com +. Versões antigas tinham outra assinatura, e o macOS não reconhece a cópia nova.")
                    step(4, "Se os Ajustes oferecerem \"Sair e Reabrir\", aceite. O FileDiet percebe sozinho quando o acesso chegar; se nada mudar em alguns segundos, toque em \"Reabrir o FileDiet\".")
                }
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Esperando o acesso…").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                if !guide.granted {
                    Button("Abrir Ajustes de novo") { FullDiskAccess.openSettingsWithGuide() }
                    Button("Mostrar o FileDiet no Finder") { guide.revealApp() }
                    Button("Reabrir o FileDiet") { guide.relaunch() }
                        .help("Já ligou o FileDiet na lista e nada mudou? Reabrir faz o macOS aplicar o acesso.")
                }
                Spacer()
                Button(guide.granted ? "Pronto" : "Fechar") { guide.close() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(.callout.bold()).frame(width: 22, height: 22)
                .background(Theme.green.opacity(0.18), in: Circle())
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Pastas que o macOS protege (Privacidade e Segurança). Ler qualquer uma delas sem Acesso Total ao Disco
/// faz o macOS mostrar um pedido de permissão solto ("FileDiet quer acessar a Mesa…"). Sem o acesso, as
/// varreduras automáticas pulam essas pastas e avisam; o pedido é um só, pelo guia (HIG › Privacy).
enum ProtectedPaths {
    static let roots: [String] = [
        "Desktop", "Documents", "Downloads", "Pictures/Photos Library.photoslibrary",
        "Library/Mobile Documents", "Library/Containers", "Library/Group Containers",
        "Library/Mail", "Library/Safari", "Library/Messages", "Library/Calendars", "Library/Reminders",
        "Library/Application Support/AddressBook", "Library/Application Support/com.apple.TCC",
        "Library/Application Support/CallHistoryDB", "Library/Suggestions", "Library/Cookies",
        "Library/HomeKit", "Library/IdentityServices", "Library/Metadata/CoreSpotlight",
    ].map { CleanupCatalog.h($0) }

    /// O caminho é uma pasta protegida ou fica dentro de uma.
    static func isProtected(_ path: String) -> Bool {
        roots.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    /// Ler este caminho agora dispararia um pedido do macOS (protegido e sem Acesso Total ao Disco).
    static func isBlocked(_ path: String) -> Bool {
        isProtected(path) && !GrantCache.shared.granted
    }
}

/// Resposta de `FullDiskAccess.isGranted()` guardada por alguns segundos: as varreduras perguntam muitas vezes.
final class GrantCache: @unchecked Sendable {
    static let shared = GrantCache()
    private let lock = NSLock()
    private var value = false
    private var checkedAt = Date.distantPast

    var granted: Bool {
        lock.lock(); defer { lock.unlock() }
        if Date().timeIntervalSince(checkedAt) > 5 {
            value = FullDiskAccess.isGranted()
            checkedAt = Date()
        }
        return value
    }
}

extension ProtectedPaths {
    /// `contentsOfDirectory` que não dispara pedido do macOS: nil se a pasta é protegida e falta o acesso.
    static func list(_ dir: String) -> [String]? {
        if isBlocked(dir) { return nil }
        return try? FileManager.default.contentsOfDirectory(atPath: dir)
    }
}
