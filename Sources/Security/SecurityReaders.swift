import AppKit
import Foundation

// Leitores do estado de segurança. Tudo aqui é SOMENTE LEITURA e tolerante a falha.

enum Level: Int, Sendable, Comparable {
    case ok, warn, bad, unknown
    static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
}

/// Resultado de interpretar a saída de um comando de estado.
enum Switch: Sendable, Equatable {
    case on, off, partial, unknown
}

/// Um cartão do painel de estado.
struct SecurityItem: Identifiable, Sendable {
    var id: String
    var title: String
    var symbol: String
    var level: Level
    var status: String
    var explanation: String
    var advice: String?
    var settingsURL: String?
    var buttonTitle: String = "Abrir ajuste"
}

/// Execução de comandos com tempo limite.
enum Shell {
    struct Result: Sendable {
        var out: String
        var err: String
        var status: Int32
        var timedOut: Bool
    }

    private final class Buffer: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func append(_ d: Data) { lock.lock(); data.append(d); lock.unlock() }
        var string: String { lock.lock(); defer { lock.unlock() }; return String(decoding: data, as: UTF8.self) }
    }

    /// Roda um programa e devolve a saída. Devolve nil se não foi possível nem iniciar.
    static func run(_ path: String, _ args: [String], timeout: TimeInterval = 5) -> Result? {
        guard FileManager.default.isExecutableFile(atPath: path) else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.environment = ["LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        p.standardInput = FileHandle.nullDevice
        let o = Pipe(), e = Pipe()
        p.standardOutput = o
        p.standardError = e
        let ob = Buffer(), eb = Buffer()
        o.fileHandleForReading.readabilityHandler = { h in ob.append(h.availableData) }
        e.fileHandleForReading.readabilityHandler = { h in eb.append(h.availableData) }
        let done = DispatchSemaphore(value: 0)
        p.terminationHandler = { _ in done.signal() }
        do { try p.run() } catch { return nil }
        var timedOut = false
        if done.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            p.terminate()
            _ = done.wait(timeout: .now() + 1)
        }
        o.fileHandleForReading.readabilityHandler = nil
        e.fileHandleForReading.readabilityHandler = nil
        if let rest = try? o.fileHandleForReading.readToEnd() { ob.append(rest) }
        if let rest = try? e.fileHandleForReading.readToEnd() { eb.append(rest) }
        return Result(out: ob.string, err: eb.string, status: timedOut ? -1 : p.terminationStatus, timedOut: timedOut)
    }
}

// MARK: - Parsers de saída

enum SecurityParsers {
    /// `fdesetup status`
    static func fileVault(_ s: String) -> Switch {
        let t = s.lowercased()
        if t.contains("encryption in progress") || t.contains("decryption in progress") { return .partial }
        if t.contains("filevault is on") { return .on }
        if t.contains("filevault is off") { return .off }
        return .unknown
    }

    /// `socketfilterfw --getglobalstate`. `.partial` = bloqueia todas as conexões de entrada.
    static func firewall(_ s: String) -> Switch {
        let t = s.lowercased()
        if t.contains("state = 2") { return .partial }
        if t.contains("state = 1") || t.contains("firewall is enabled") { return .on }
        if t.contains("state = 0") || t.contains("firewall is disabled") { return .off }
        return .unknown
    }

    /// `spctl --status`
    static func gatekeeper(_ s: String) -> Switch {
        let t = s.lowercased()
        if t.contains("assessments enabled") { return .on }
        if t.contains("assessments disabled") { return .off }
        return .unknown
    }

    /// `csrutil status`. `.partial` = configuração personalizada.
    static func sip(_ s: String) -> Switch {
        let t = s.lowercased()
        if t.contains("custom configuration") || t.contains("unknown") { return .partial }
        if t.contains("status: enabled") { return .on }
        if t.contains("status: disabled") { return .off }
        return .unknown
    }

    // MARK: TCC

    struct TCCRow: Sendable, Equatable {
        var service: String
        var client: String
        var clientType: Int
        var authValue: Int
        var target: String?
    }

    /// Saída de `sqlite3 -json`. Vazio = nenhuma linha. Linhas negadas (auth_value 0/1) são descartadas.
    static func tccRows(json: String) -> [TCCRow]? {
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [] }
        guard let data = trimmed.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var rows: [TCCRow] = []
        for d in arr {
            guard let service = d["service"] as? String, let client = d["client"] as? String else { continue }
            let auth = (d["auth_value"] as? Int) ?? Int((d["auth_value"] as? String) ?? "") ?? -1
            guard auth == 2 || auth == 3 else { continue }
            let type = (d["client_type"] as? Int) ?? 0
            var target = d["indirect_object_identifier"] as? String
            if target == "UNUSED" || target == "" { target = nil }
            rows.append(TCCRow(service: service, client: client, clientType: type, authValue: auth, target: target))
        }
        return rows
    }
}

// MARK: - Serviços de privacidade

struct PrivacyService: Identifiable, Sendable {
    var id: String          // kTCCService...
    var title: String
    var symbol: String
    var sensitive: Bool
    var pane: String
    var inTCC: Bool = true
    var note: String?

    static let all: [PrivacyService] = [
        .init(id: "kTCCServiceCamera", title: "Câmera", symbol: "camera", sensitive: true, pane: "Privacy_Camera"),
        .init(id: "kTCCServiceMicrophone", title: "Microfone", symbol: "mic", sensitive: true, pane: "Privacy_Microphone"),
        .init(id: "kTCCServiceScreenCapture", title: "Gravação de tela", symbol: "record.circle", sensitive: true,
              pane: "Privacy_ScreenCapture"),
        .init(id: "kTCCServiceAccessibility", title: "Acessibilidade", symbol: "accessibility", sensitive: true,
              pane: "Privacy_Accessibility"),
        .init(id: "kTCCServiceSystemPolicyAllFiles", title: "Acesso total ao disco", symbol: "internaldrive",
              sensitive: true, pane: "Privacy_AllFiles"),
        .init(id: "kTCCServicePhotos", title: "Fotos", symbol: "photo", sensitive: false, pane: "Privacy_Photos"),
        .init(id: "kTCCServiceAddressBook", title: "Contatos", symbol: "person.crop.circle", sensitive: false,
              pane: "Privacy_Contacts"),
        .init(id: "kTCCServiceCalendar", title: "Calendários", symbol: "calendar", sensitive: false,
              pane: "Privacy_Calendars"),
        .init(id: "kTCCServiceAppleEvents", title: "Automação", symbol: "gearshape.2", sensitive: false,
              pane: "Privacy_Automation"),
        .init(id: "location", title: "Localização", symbol: "location", sensitive: false, pane: "Privacy_LocationServices",
              inTCC: false, note: "A lista de apps com localização fica num serviço do sistema que o macOS não deixa ler aqui. Abra o ajuste para ver."),
    ]

    static func settingsURL(pane: String) -> String { "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)" }
}

/// Um app (ou programa) com acesso a um serviço.
struct GrantedApp: Identifiable, Sendable {
    var id: String
    var client: String
    var clientType: Int
    var detail: String?
    var limited: Bool
}

struct ServiceAccess: Identifiable, Sendable {
    var service: PrivacyService
    var apps: [GrantedApp]
    var id: String { service.id }
}

struct LaunchItem: Identifiable, Sendable, Equatable {
    var id: String { plistPath }
    var label: String
    var plistPath: String
    var missingProgram: String
    var scope: String
}

// MARK: - Leitura do sistema

enum SecurityReader {
    static let systemSettings = "x-apple.systempreferences:"

    static func privacyURL(_ pane: String) -> String { PrivacyService.settingsURL(pane: pane) }

    // MARK: Estado

    static func collectItems() -> [SecurityItem] {
        var items: [SecurityItem] = []
        items.append(fileVault())
        items.append(firewall())
        items.append(gatekeeper())
        items.append(sip())
        items.append(contentsOf: macOSUpdate())
        if let x = xprotect() { items.append(x) }
        items.append(screenLock())
        items.append(autoLogin())
        items.append(contentsOf: remoteSharing())
        return items
    }

    private static func unknown(_ id: String, _ title: String, _ symbol: String, url: String? = nil) -> SecurityItem {
        SecurityItem(id: id, title: title, symbol: symbol, level: .unknown, status: "Não foi possível verificar",
                     explanation: "A leitura não respondeu a tempo ou não é permitida sem privilégios.",
                     advice: url == nil ? nil : "Confira direto nos Ajustes do Sistema.", settingsURL: url)
    }

    static func fileVault() -> SecurityItem {
        let url = systemSettings + "com.apple.settings.PrivacySecurity.extension"
        guard let r = Shell.run("/usr/bin/fdesetup", ["status"]) else { return unknown("filevault", "FileVault", "lock.fill", url: url) }
        let sw = SecurityParsers.fileVault(r.out + r.err)
        switch sw {
        case .on:
            return .init(id: "filevault", title: "FileVault", symbol: "lock.fill", level: .ok, status: "Ligado",
                         explanation: "O disco está criptografado: quem pegar o Mac não consegue ler seus arquivos sem a senha.")
        case .partial:
            return .init(id: "filevault", title: "FileVault", symbol: "lock.fill", level: .warn, status: "Em andamento",
                         explanation: "A criptografia do disco está sendo aplicada ou removida agora.",
                         advice: "Deixe o Mac ligado na tomada até terminar.", settingsURL: url)
        case .off:
            return .init(id: "filevault", title: "FileVault", symbol: "lock.open.fill", level: .bad, status: "Desligado",
                         explanation: "Sem criptografia, qualquer pessoa com o disco em mãos pode ler seus arquivos.",
                         advice: "Ligue o FileVault em Privacidade e Segurança.", settingsURL: url)
        case .unknown:
            return unknown("filevault", "FileVault", "lock.fill", url: url)
        }
    }

    static func firewall() -> SecurityItem {
        // O Firewall fica em Rede desde o macOS 15; a extensão própria dele não existe mais (macOS 27).
        let url = systemSettings + "com.apple.Network-Settings.extension?Firewall"
        guard let r = Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])
        else { return unknown("firewall", "Firewall", "flame.fill", url: url) }
        switch SecurityParsers.firewall(r.out + r.err) {
        case .on:
            return .init(id: "firewall", title: "Firewall", symbol: "flame.fill", level: .ok, status: "Ligado",
                         explanation: "O Mac recusa conexões de entrada indesejadas vindas da rede.")
        case .partial:
            return .init(id: "firewall", title: "Firewall", symbol: "flame.fill", level: .ok, status: "Bloqueando tudo",
                         explanation: "Todas as conexões de entrada estão bloqueadas, exceto serviços básicos do sistema.")
        case .off:
            return .init(id: "firewall", title: "Firewall", symbol: "flame", level: .warn, status: "Desligado",
                         explanation: "Em redes públicas (café, aeroporto) apps abertos podem receber conexões de outros aparelhos.",
                         advice: "Ligue o Firewall em Rede > Firewall.", settingsURL: url)
        case .unknown:
            return unknown("firewall", "Firewall", "flame.fill", url: url)
        }
    }

    static func gatekeeper() -> SecurityItem {
        let url = systemSettings + "com.apple.settings.PrivacySecurity.extension"
        guard let r = Shell.run("/usr/sbin/spctl", ["--status"]) else { return unknown("gatekeeper", "Gatekeeper", "checkmark.shield.fill", url: url) }
        switch SecurityParsers.gatekeeper(r.out + r.err) {
        case .on:
            return .init(id: "gatekeeper", title: "Gatekeeper", symbol: "checkmark.shield.fill", level: .ok, status: "Ligado",
                         explanation: "O macOS confere a assinatura dos apps baixados antes de abri-los.")
        case .off:
            return .init(id: "gatekeeper", title: "Gatekeeper", symbol: "checkmark.shield", level: .bad, status: "Desligado",
                         explanation: "Qualquer app, mesmo sem assinatura ou verificação, pode ser aberto sem aviso.",
                         advice: "Em Privacidade e Segurança, permita apps da App Store e de desenvolvedores identificados.",
                         settingsURL: url)
        default:
            return unknown("gatekeeper", "Gatekeeper", "checkmark.shield.fill", url: url)
        }
    }

    static func sip() -> SecurityItem {
        guard let r = Shell.run("/usr/bin/csrutil", ["status"]) else { return unknown("sip", "Proteção do sistema (SIP)", "shield.lefthalf.filled") }
        switch SecurityParsers.sip(r.out + r.err) {
        case .on:
            return .init(id: "sip", title: "Proteção do sistema (SIP)", symbol: "shield.lefthalf.filled", level: .ok, status: "Ligada",
                         explanation: "Os arquivos centrais do macOS não podem ser alterados, nem por programas com senha de administrador.")
        case .partial:
            return .init(id: "sip", title: "Proteção do sistema (SIP)", symbol: "shield.lefthalf.filled", level: .warn, status: "Configuração personalizada",
                         explanation: "Parte da proteção dos arquivos do sistema foi desligada.",
                         advice: "Só se for de propósito. Para restaurar, use `csrutil enable` no modo de recuperação.")
        case .off:
            return .init(id: "sip", title: "Proteção do sistema (SIP)", symbol: "shield.slash", level: .bad, status: "Desligada",
                         explanation: "Programas com senha de administrador podem alterar os arquivos centrais do macOS.",
                         advice: "Para religar, inicie no modo de recuperação e rode `csrutil enable` no Terminal.")
        case .unknown:
            return unknown("sip", "Proteção do sistema (SIP)", "shield.lefthalf.filled")
        }
    }

    static func macOSUpdate() -> [SecurityItem] {
        let url = systemSettings + "com.apple.Software-Update-Settings.extension"
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let version = "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        let plist = NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.SoftwareUpdate.plist")
        guard let rec = plist?["RecommendedUpdates"] as? [[String: Any]] else {
            return [SecurityItem(id: "macos", title: "macOS", symbol: "apple.logo", level: .ok, status: "Versão \(version)",
                                 explanation: "Não foi possível saber se há atualização pendente.",
                                 advice: "Confira em Atualização de Software.", settingsURL: url, buttonTitle: "Abrir Atualização")]
        }
        if rec.isEmpty {
            return [SecurityItem(id: "macos", title: "macOS", symbol: "apple.logo", level: .ok, status: "Versão \(version), em dia",
                                 explanation: "Nenhuma atualização pendente foi encontrada na última verificação do sistema.",
                                 settingsURL: url, buttonTitle: "Abrir Atualização")]
        }
        let names = rec.compactMap { u -> String? in
            guard let n = u["Display Name"] as? String else { return nil }
            if let ver = u["Display Version"] as? String { return "\(n) \(ver)" }
            return n
        }
        let what = names.isEmpty ? "\(rec.count) atualização(ões)" : names.joined(separator: ", ")
        return [SecurityItem(id: "macos", title: "macOS", symbol: "apple.logo", level: .warn, status: "Versão \(version), atualização disponível",
                             explanation: "Atualizações trazem correções de segurança. Pendente: \(what).",
                             advice: "Instale em Atualização de Software.", settingsURL: url, buttonTitle: "Abrir Atualização")]
    }

    static func xprotect() -> SecurityItem? {
        let base = "/Library/Apple/System/Library/CoreServices"
        let candidates = ["\(base)/XProtect.bundle/Contents/Info.plist", "\(base)/XProtect.app/Contents/Info.plist"]
        for p in candidates {
            guard let d = NSDictionary(contentsOfFile: p), let ver = d["CFBundleShortVersionString"] as? String else { continue }
            let date = (try? FileManager.default.attributesOfItem(atPath: p))?[.modificationDate] as? Date
            var detail = ""
            var level = Level.ok
            if let date {
                detail = " (atualizado em \(date.formatted(date: .abbreviated, time: .omitted)))"
                if Date().timeIntervalSince(date) > 90 * 86_400 { level = .warn }
            }
            return SecurityItem(id: "xprotect", title: "XProtect (antivírus do macOS)", symbol: "ant.fill", level: level,
                                status: "Versão \(ver)",
                                explanation: level == .ok
                                    ? "A lista de programas maliciosos conhecidos está em uso\(detail)."
                                    : "A lista de programas maliciosos não é atualizada há mais de 3 meses\(detail).",
                                advice: level == .ok ? nil : "Mantenha as atualizações de segurança automáticas ligadas.",
                                settingsURL: level == .ok ? nil : systemSettings + "com.apple.Software-Update-Settings.extension",
                                buttonTitle: "Abrir Atualização")
        }
        return nil
    }

    static func screenLock() -> SecurityItem {
        let url = systemSettings + "com.apple.Lock-Screen-Settings.extension"
        guard let r = Shell.run("/usr/bin/defaults", ["read", "com.apple.screensaver", "askForPassword"], timeout: 3),
              r.status == 0, let n = Int(r.out.trimmingCharacters(in: .whitespacesAndNewlines))
        else {
            return SecurityItem(id: "screenlock", title: "Senha ao sair da proteção de tela", symbol: "display", level: .unknown,
                                status: "Não foi possível verificar",
                                explanation: "A opção não está definida de forma legível neste Mac.",
                                advice: "Confira em Tela Bloqueada.", settingsURL: url)
        }
        if n != 0 {
            return .init(id: "screenlock", title: "Senha ao sair da proteção de tela", symbol: "display", level: .ok, status: "Exigida",
                         explanation: "Quem se aproximar do Mac com a tela apagada precisa da senha para continuar.")
        }
        return .init(id: "screenlock", title: "Senha ao sair da proteção de tela", symbol: "display", level: .warn, status: "Não exigida",
                     explanation: "Qualquer pessoa pode usar o Mac aberto assim que a proteção de tela entrar.",
                     advice: "Em Tela Bloqueada, peça a senha imediatamente.", settingsURL: url)
    }

    static func autoLogin() -> SecurityItem {
        let url = systemSettings + "com.apple.Users-Groups-Settings.extension"
        guard let r = Shell.run("/usr/bin/defaults", ["read", "/Library/Preferences/com.apple.loginwindow", "autoLoginUser"], timeout: 3)
        else { return unknown("autologin", "Login automático", "person.badge.key", url: url) }
        let out = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
        if r.status == 0, !out.isEmpty {
            return .init(id: "autologin", title: "Login automático", symbol: "person.badge.key", level: .bad, status: "Ligado para \(out)",
                         explanation: "O Mac entra na conta sozinho ao ligar, sem pedir senha.",
                         advice: "Desligue em Usuários e Grupos.", settingsURL: url)
        }
        // Chave inexistente = desligado.
        if r.status != 0, r.err.contains("does not exist") || r.err.contains("Could not find") {
            return .init(id: "autologin", title: "Login automático", symbol: "person.badge.key", level: .ok, status: "Desligado",
                         explanation: "O Mac pede a senha ao ligar.")
        }
        return unknown("autologin", "Login automático", "person.badge.key", url: url)
    }

    /// Só o que é legível sem privilégio: se os serviços de SSH e Compartilhamento de Tela estão carregados.
    static func remoteSharing() -> [SecurityItem] {
        let url = systemSettings + "com.apple.Sharing-Settings.extension"
        let services: [(id: String, title: String, label: String, symbol: String, what: String)] = [
            ("sshd", "Login remoto (SSH)", "system/com.openssh.sshd", "terminal", "Outros computadores podem tentar entrar neste Mac pelo Terminal."),
            ("screensharing", "Compartilhamento de tela", "system/com.apple.screensharing", "rectangle.on.rectangle", "Outros computadores podem ver e controlar a tela deste Mac."),
        ]
        var out: [SecurityItem] = []
        for s in services {
            guard let r = Shell.run("/bin/launchctl", ["print", s.label], timeout: 3) else {
                out.append(unknown(s.id, s.title, s.symbol, url: url)); continue
            }
            let text = r.out + r.err
            if r.status == 0 {
                out.append(.init(id: s.id, title: s.title, symbol: s.symbol, level: .warn, status: "Ligado",
                                 explanation: s.what, advice: "Desligue em Compartilhamento se não usa.", settingsURL: url,
                                 buttonTitle: "Abrir Compartilhamento"))
            } else if text.contains("Could not find service") {
                out.append(.init(id: s.id, title: s.title, symbol: s.symbol, level: .ok, status: "Desligado",
                                 explanation: "Nenhum outro computador consegue usar este recurso para entrar no Mac."))
            } else {
                out.append(unknown(s.id, s.title, s.symbol, url: url))
            }
        }
        return out
    }

    // MARK: TCC

    enum TCCResult: Sendable {
        case needsAccess(reason: String)
        case loaded([PrivacyService.ID: [GrantedApp]])
    }

    struct TCCFailure: Error, Sendable { var text: String }

    static let userTCC = NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db"
    static let systemTCC = "/Library/Application Support/com.apple.TCC/TCC.db"

    /// Copia o banco (e os arquivos -wal/-shm) para uma pasta temporária e lê a cópia em modo somente leitura.
    static func queryTCC(dbPath: String) -> Result<[SecurityParsers.TCCRow], TCCFailure> {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dbPath) || fm.isReadableFile(atPath: dbPath) else { return .failure(TCCFailure(text: "not found")) }
        let tmp = fm.temporaryDirectory.appendingPathComponent("filediet-tcc-\(UUID().uuidString)")
        do { try fm.createDirectory(at: tmp, withIntermediateDirectories: true) } catch { return .failure(TCCFailure(text: "tmp")) }
        defer { try? fm.removeItem(at: tmp) }
        let copy = tmp.appendingPathComponent("TCC.db")
        do { try fm.copyItem(atPath: dbPath, toPath: copy.path) } catch { return .failure(TCCFailure(text: "denied")) }
        for ext in ["-wal", "-shm"] where fm.fileExists(atPath: dbPath + ext) {
            try? fm.copyItem(atPath: dbPath + ext, toPath: copy.path + ext)
        }
        let ids = PrivacyService.all.filter(\.inTCC).map { "'\($0.id)'" }.joined(separator: ",")
        let sql = "select service, client, client_type, auth_value, indirect_object_identifier from access where auth_value in (2,3) and service in (\(ids));"
        guard let r = Shell.run("/usr/bin/sqlite3", ["-readonly", "-json", copy.path, sql], timeout: 8), r.status == 0
        else { return .failure(TCCFailure(text: "sqlite")) }
        guard let rows = SecurityParsers.tccRows(json: r.out) else { return .failure(TCCFailure(text: "json")) }
        return .success(rows)
    }

    static func collectTCC(userPath: String = userTCC, systemPath: String = systemTCC) -> TCCResult {
        var rows: [SecurityParsers.TCCRow]
        switch queryTCC(dbPath: userPath) {
        case .failure(let why):
            return .needsAccess(reason: why.text)
        case .success(let r): rows = r
        }
        if case .success(let r) = queryTCC(dbPath: systemPath) { rows += r }
        var grouped: [String: [GrantedApp]] = [:]
        var seen: Set<String> = []
        for row in rows {
            let key = "\(row.service)|\(row.client)|\(row.target ?? "")"
            guard seen.insert(key).inserted else { continue }
            grouped[row.service, default: []].append(
                GrantedApp(id: key, client: row.client, clientType: row.clientType, detail: row.target,
                           limited: row.authValue == 3))
        }
        return .loaded(grouped)
    }

    // MARK: Itens em segundo plano sem programa

    static let launchDirs: [(path: String, scope: String)] = [
        (NSHomeDirectory() + "/Library/LaunchAgents", "Agente do usuário"),
        ("/Library/LaunchAgents", "Agente de todos os usuários"),
        ("/Library/LaunchDaemons", "Serviço do sistema"),
    ]

    static func orphanLaunchItems(dirs: [(path: String, scope: String)] = launchDirs) -> [LaunchItem] {
        let fm = FileManager.default
        var out: [LaunchItem] = []
        for d in dirs {
            guard let names = try? fm.contentsOfDirectory(atPath: d.path) else { continue }
            for n in names.sorted() where n.hasSuffix(".plist") && !n.hasPrefix("com.apple.") {
                let path = d.path + "/" + n
                guard let dict = NSDictionary(contentsOfFile: path) else { continue }
                var program = dict["Program"] as? String
                if program == nil, let args = dict["ProgramArguments"] as? [String] { program = args.first }
                guard let prog = program, prog.hasPrefix("/"), !fm.fileExists(atPath: prog) else { continue }
                out.append(LaunchItem(label: (dict["Label"] as? String) ?? String(n.dropLast(6)),
                                      plistPath: path, missingProgram: prog, scope: d.scope))
            }
        }
        return out
    }
}
