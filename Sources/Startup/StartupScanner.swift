import AppKit
import Foundation

// Leitura dos itens de início: itens de sessão (System Events), agentes do usuário e agentes/serviços
// de terceiros do sistema. Só lê; nada aqui altera o sistema. Tudo roda fora da main actor.

/// De onde vem o item.
enum StartupKind: String, Sendable, Hashable {
    case loginItem      // item de início de sessão (System Events)
    case userAgent      // ~/Library/LaunchAgents
    case systemAgent    // /Library/LaunchAgents
    case systemDaemon   // /Library/LaunchDaemons

    var title: String {
        switch self {
        case .loginItem: "Item de sessão"
        case .userAgent: "Agente do usuário"
        case .systemAgent: "Agente do sistema"
        case .systemDaemon: "Serviço do sistema"
        }
    }
}

/// Situação do item no launchd (ou, para itens de sessão, se o app está aberto).
enum StartupRunState: Sendable, Equatable {
    case running(pid: Int?)
    case loaded
    case notLoaded
    case unknown

    var title: String {
        switch self {
        case .running: "Rodando"
        case .loaded: "Carregado"
        case .notLoaded: "Parado"
        case .unknown: "Situação desconhecida"
        }
    }
}

struct StartupItem: Identifiable, Sendable, Equatable {
    var kind: StartupKind
    /// Label do launchd, ou o nome do item de sessão.
    var label: String
    var name: String
    /// Plist do agente/serviço (nil para itens de sessão).
    var plistPath: String?
    /// Executável (agentes) ou app (itens de sessão).
    var executable: String?
    /// App dono, quando deu para descobrir (usado para nome e ícone).
    var appPath: String?
    var executableExists: Bool
    var runAtLoad: Bool
    var keepAlive: Bool
    /// Agenda periódica (StartInterval/StartCalendarInterval) ou gatilhos (WatchPaths etc.).
    var scheduled: Bool
    var state: StartupRunState
    /// Desativado via `launchctl disable` (só agentes/serviços).
    var disabled: Bool
    /// O plist não pôde ser lido.
    var unreadable: Bool

    var id: String { kind.rawValue + "|" + (plistPath ?? label) }

    /// Executável apagado: o app foi removido e o item ficou para trás.
    var broken: Bool {
        if unreadable { return false }
        return kind == .loginItem ? !executableExists : (executable != nil && !executableExists)
    }

    /// Plist sem programa: não executa nada. Às vezes é deixado de propósito para impedir que o app
    /// recrie o agente, por isso não é sugerido para remoção.
    var empty: Bool { kind != .loginItem && executable == nil && !unreadable }
}

/// Resultado da leitura dos itens de sessão.
enum StartupLoginResult: Sendable, Equatable {
    case ok([StartupItem])
    /// O macOS não deixou o FileDiet controlar o System Events (Automação).
    case denied
    case failed(String)
    /// Ainda não lido: ler pede Automação (System Events); só quando a pessoa toca no botão (HIG › Privacy).
    case notAsked
}

struct StartupSnapshot: Sendable {
    var login: StartupLoginResult
    var userAgents: [StartupItem]
    var systemItems: [StartupItem]
}

/// Resultado de um comando externo.
struct StartupCmdResult: Sendable, Equatable {
    var status: Int32
    var output: String
    var error: String

    var ok: Bool { status == 0 }
    var message: String {
        let e = error.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty ? output.trimmingCharacters(in: .whitespacesAndNewlines) : e
    }
}

enum StartupShell {
    /// Roda uma ferramenta e espera terminar. Chame fora da main actor.
    static func run(_ tool: String, _ args: [String]) -> StartupCmdResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return StartupCmdResult(status: -1, output: "", error: error.localizedDescription) }
        // Lê a saída de erro em paralelo para nenhum dos canos encher e travar o processo.
        let errBox = StartupDataBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errBox.data = err.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        p.waitUntilExit()
        return StartupCmdResult(status: p.terminationStatus, output: String(decoding: o, as: UTF8.self),
                                error: String(decoding: errBox.data, as: UTF8.self))
    }
}

private final class StartupDataBox: @unchecked Sendable { var data = Data() }

enum StartupScanner {
    static var uid: uid_t { getuid() }
    static var userAgentsDir: String {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents").path
    }
    static let systemAgentsDir = "/Library/LaunchAgents"
    static let systemDaemonsDir = "/Library/LaunchDaemons"

    static func scan(includeLogin: Bool = true) -> StartupSnapshot {
        let userDisabled = disabledLabels(domain: "gui/\(uid)")
        let systemDisabled = disabledLabels(domain: "system")
        let guiList = launchctlList()

        let user = plists(in: userAgentsDir).map {
            agent(plist: $0, kind: .userAgent, disabled: userDisabled, guiList: guiList)
        }
        var system = plists(in: systemAgentsDir).map {
            agent(plist: $0, kind: .systemAgent, disabled: userDisabled, guiList: guiList)
        }
        system += plists(in: systemDaemonsDir).map {
            agent(plist: $0, kind: .systemDaemon, disabled: systemDisabled, guiList: guiList)
        }
        system = system.filter { !isAppleLabel($0.label) }
        return StartupSnapshot(login: includeLogin ? loginItems() : .notAsked, userAgents: sorted(user), systemItems: sorted(system))
    }

    static func isAppleLabel(_ s: String) -> Bool { s.lowercased().hasPrefix("com.apple.") }

    private static func sorted(_ items: [StartupItem]) -> [StartupItem] {
        items.sorted { a, b in
            if a.broken != b.broken { return a.broken }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    /// Plists diretamente dentro da pasta (sem descer em subpastas). Para pastas do sistema, ignora com.apple.*.
    static func plists(in dir: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        return names.filter { $0.lowercased().hasSuffix(".plist") && !$0.hasPrefix(".") }
            .filter { dir == userAgentsDir || !isAppleLabel($0) }
            .map { (dir as NSString).appendingPathComponent($0) }
    }

    // MARK: - Agentes

    static func agent(plist: String, kind: StartupKind, disabled: [String: Bool],
                      guiList: [String: Int?]?) -> StartupItem {
        let fileLabel = ((plist as NSString).lastPathComponent as NSString).deletingPathExtension
        guard let data = FileManager.default.contents(atPath: plist),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            return StartupItem(kind: kind, label: fileLabel, name: prettify(fileLabel), plistPath: plist,
                               executable: nil, appPath: nil, executableExists: false, runAtLoad: false,
                               keepAlive: false, scheduled: false,
                               state: state(label: fileLabel, kind: kind, guiList: guiList),
                               disabled: disabled[fileLabel] ?? false, unreadable: true)
        }
        let info = parse(dict, fallbackLabel: fileLabel)
        let app = owningApp(executable: info.executable, arguments: info.arguments, bundleIDs: info.bundleIDs)
        let exists = info.executable.map { executableExists($0) } ?? false
        let appExists = app.map { FileManager.default.fileExists(atPath: $0) } ?? false
        return StartupItem(kind: kind, label: info.label,
                           name: appExists ? displayName(app: app, label: info.label)
                               : app.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension }
                               ?? prettify(info.label),
                           plistPath: plist, executable: info.executable, appPath: appExists ? app : nil,
                           executableExists: exists, runAtLoad: info.runAtLoad, keepAlive: info.keepAlive,
                           scheduled: info.scheduled,
                           state: state(label: info.label, kind: kind, guiList: guiList),
                           disabled: disabled[info.label] ?? false, unreadable: false)
    }

    struct PlistInfo: Sendable, Equatable {
        var label: String
        var executable: String?
        var arguments: [String]
        var bundleIDs: [String]
        var runAtLoad: Bool
        var keepAlive: Bool
        var scheduled: Bool
    }

    static func parse(_ d: [String: Any], fallbackLabel: String) -> PlistInfo {
        let label = (d["Label"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackLabel
        let args = (d["ProgramArguments"] as? [Any])?.compactMap { $0 as? String } ?? []
        var exe = (d["Program"] as? String) ?? args.first
        if let e = exe, e.hasPrefix("~/") {
            exe = (e as NSString).expandingTildeInPath
        }
        var bundleIDs = (d["AssociatedBundleIdentifiers"] as? [Any])?.compactMap { $0 as? String } ?? []
        if let one = d["AssociatedBundleIdentifiers"] as? String { bundleIDs.append(one) }
        let keep: Bool
        if let b = d["KeepAlive"] as? Bool { keep = b } else { keep = d["KeepAlive"] is [String: Any] }
        let scheduled = ["StartInterval", "StartCalendarInterval", "WatchPaths", "QueueDirectories",
                         "StartOnMount"].contains { d[$0] != nil }
        return PlistInfo(label: label, executable: exe, arguments: args, bundleIDs: bundleIDs,
                         runAtLoad: (d["RunAtLoad"] as? Bool) ?? false, keepAlive: keep, scheduled: scheduled)
    }

    /// Executáveis sem caminho absoluto são procurados no PATH padrão do launchd.
    static func executableExists(_ path: String) -> Bool {
        let fm = FileManager.default
        if path.hasPrefix("/") { return fm.fileExists(atPath: path) }
        for dir in ["/usr/bin", "/bin", "/usr/sbin", "/sbin"] where fm.fileExists(atPath: dir + "/" + path) {
            return true
        }
        return false
    }

    /// Primeiro pacote .app no caminho (o mais externo), seja do executável ou de algum argumento
    /// (ex.: `/usr/bin/open -a /Applications/X.app`). Senão, o app dos bundle ids associados.
    static func owningApp(executable: String?, arguments: [String], bundleIDs: [String]) -> String? {
        for candidate in [executable].compactMap({ $0 }) + arguments.dropFirst() {
            if let app = appComponent(of: candidate) { return app }
        }
        for id in bundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { return url.path }
        }
        return nil
    }

    static func appComponent(of path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        var acc = ""
        for part in path.split(separator: "/") {
            acc += "/" + part
            if part.lowercased().hasSuffix(".app") { return acc }
        }
        return nil
    }

    static func displayName(app: String?, label: String) -> String {
        if let app {
            if let b = Bundle(path: app),
               let n = (b.localizedInfoDictionary?["CFBundleDisplayName"] ?? b.infoDictionary?["CFBundleDisplayName"]
                        ?? b.infoDictionary?["CFBundleName"]) as? String, !n.isEmpty {
                return n
            }
            return ((app as NSString).lastPathComponent as NSString).deletingPathExtension
        }
        return prettify(label)
    }

    /// "com.google.keystone.agent" → "Google Keystone Agent".
    static func prettify(_ label: String) -> String {
        var parts = label.split(separator: ".").map(String.init)
        if parts.count > 2, ["com", "org", "net", "io", "sh", "de", "br", "co", "us", "me", "app"].contains(parts[0]) {
            parts.removeFirst()
        }
        let words = parts.joined(separator: " ").replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
        return words.split(separator: " ").map { w in
            w.first.map { String($0).uppercased() + w.dropFirst() } ?? ""
        }.joined(separator: " ")
    }

    // MARK: - launchctl

    static func domain(for kind: StartupKind) -> String {
        kind == .systemDaemon ? "system" : "gui/\(uid)"
    }

    static func state(label: String, kind: StartupKind, guiList: [String: Int?]?) -> StartupRunState {
        let r = StartupShell.run("/bin/launchctl", ["print", "\(domain(for: kind))/\(label)"])
        if r.ok { return parsePrint(r.output) }
        if r.status == 113 {
            // Serviço não encontrado no domínio: não está carregado.
            return .notLoaded
        }
        // Sem resposta do print: tenta a lista do domínio do usuário.
        if kind != .systemDaemon, let list = guiList {
            if let pid = list[label] { return pid.map { .running(pid: $0) } ?? .loaded }
            return .notLoaded
        }
        return .unknown
    }

    static func parsePrint(_ text: String) -> StartupRunState {
        var running = false
        var pid: Int?
        for raw in text.split(separator: "\n") {
            // Só as propriedades do primeiro nível do serviço (um tab); subseções têm mais recuo.
            guard raw.hasPrefix("\t"), !raw.hasPrefix("\t\t") else { continue }
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("state = ") {
                running = line == "state = running"
            } else if line.hasPrefix("pid = ") {
                pid = Int(line.dropFirst(6))
            }
        }
        if running || pid != nil { return .running(pid: pid) }
        return .loaded
    }

    /// `launchctl list`: label → pid (nil quando carregado sem processo). Nil se o comando falhar.
    static func launchctlList() -> [String: Int?]? {
        let r = StartupShell.run("/bin/launchctl", ["list"])
        guard r.ok else { return nil }
        return parseList(r.output)
    }

    static func parseList(_ text: String) -> [String: Int?] {
        var out: [String: Int?] = [:]
        for line in text.split(separator: "\n").dropFirst() {
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }
            out[String(cols[2])] = Int(cols[0])
        }
        return out
    }

    /// `launchctl print-disabled <domínio>`: label → desativado.
    static func disabledLabels(domain: String) -> [String: Bool] {
        let r = StartupShell.run("/bin/launchctl", ["print-disabled", domain])
        return r.ok ? parseDisabled(r.output) : [:]
    }

    static func parseDisabled(_ text: String) -> [String: Bool] {
        var out: [String: Bool] = [:]
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("\""), let close = line.dropFirst().firstIndex(of: "\""),
                  let arrow = line.range(of: "=>") else { continue }
            let label = String(line[line.index(after: line.startIndex)..<close])
            let value = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
            out[label] = value == "disabled" || value == "true"
        }
        return out
    }

    // MARK: - Itens de sessão

    static func loginItems() -> StartupLoginResult {
        let script = [
            "set out to \"\"",
            "tell application \"System Events\"",
            "repeat with i in every login item",
            "set out to out & (name of i) & tab & (path of i) & linefeed",
            "end repeat",
            "end tell",
            "return out",
        ]
        let r = StartupShell.run("/usr/bin/osascript", script.flatMap { ["-e", $0] })
        guard r.ok else { return isAutomationDenial(r.error) ? .denied : .failed(r.message) }
        return .ok(parseLoginItems(r.output, running: runningAppPaths()))
    }

    static func isAutomationDenial(_ err: String) -> Bool {
        ["-1743", "-1744", "Not authorized", "não autorizado", "não tem autorização"].contains { err.contains($0) }
    }

    static func runningAppPaths() -> [String: Int] {
        var out: [String: Int] = [:]
        for app in NSWorkspace.shared.runningApplications {
            if let p = app.bundleURL?.standardizedFileURL.path { out[p] = Int(app.processIdentifier) }
        }
        return out
    }

    static func parseLoginItems(_ text: String, running: [String: Int]) -> [StartupItem] {
        var items: [StartupItem] = []
        for line in text.split(separator: "\n") {
            let cols = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard let name = cols.first, !name.isEmpty else { continue }
            var path = cols.count > 1 ? cols[1].trimmingCharacters(in: .whitespaces) : ""
            if path == "missing value" { path = "" }
            let exists = !path.isEmpty && FileManager.default.fileExists(atPath: path)
            let std = path.isEmpty ? "" : URL(fileURLWithPath: path).standardizedFileURL.path
            let pid = running[std]
            let app = path.lowercased().hasSuffix(".app") ? path : appComponent(of: path)
            let shown = exists && app != nil ? displayName(app: app, label: name) : name
            items.append(StartupItem(kind: .loginItem, label: name, name: shown, plistPath: nil,
                                     executable: path.isEmpty ? nil : path, appPath: exists ? app : nil,
                                     executableExists: exists, runAtLoad: true, keepAlive: false, scheduled: false,
                                     state: pid.map { .running(pid: $0) } ?? .notLoaded,
                                     disabled: false, unreadable: false))
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
