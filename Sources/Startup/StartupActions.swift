import Foundation

// Ações sobre itens de início. Tudo o que mexe no sistema passa por `StartupExec`, que pode ser
// trocado por uma versão de teste que só registra os comandos. Bloqueia: chame fora da main actor.

/// Como as ações executam comandos. `live` é a versão real.
struct StartupExec: Sendable {
    /// Ferramenta (caminho absoluto) e argumentos, sem shell.
    var run: @Sendable (_ tool: String, _ args: [String]) -> StartupCmdResult
    /// Script de shell como administrador (pede a senha do macOS).
    var admin: @Sendable (_ script: String, _ prompt: String) -> AdminRunner.Result
    /// Move para a Lixeira do usuário.
    var trash: @Sendable (_ paths: [String]) -> FileOps.TrashResult
    var fileExists: @Sendable (_ path: String) -> Bool
    var uid: uid_t
    var home: String

    static let live = StartupExec(
        run: { StartupShell.run($0, $1) },
        admin: { AdminRunner.run($0, prompt: $1) },
        trash: { FileOps.trash($0) },
        fileExists: { FileManager.default.fileExists(atPath: $0) },
        uid: getuid(),
        home: FileManager.default.homeDirectoryForCurrentUser.path
    )
}

struct StartupActionResult: Sendable, Equatable {
    var ok: Bool
    var canceled = false
    var message: String
}

enum StartupActions {
    static let launchctl = "/bin/launchctl"

    // MARK: - Validação

    /// Diz por que o item não pode ser alterado, ou nil se pode.
    static func refusal(for item: StartupItem, exec: StartupExec) -> String? {
        if item.kind == .loginItem {
            return item.label.isEmpty ? "item sem nome" : nil
        }
        let label = item.label
        guard !label.isEmpty, !label.contains("/"),
              !label.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { return "label inválido" }
        guard let plist = item.plistPath else { return "item sem arquivo de configuração" }
        let std = (plist as NSString).standardizingPath
        let name = (std as NSString).lastPathComponent
        guard std == plist, std.hasPrefix("/"), name.lowercased().hasSuffix(".plist"), !name.hasPrefix(".")
        else { return "caminho inválido" }
        let parentRaw = (std as NSString).deletingLastPathComponent
        let parent = AdminRunner.realPath(parentRaw) ?? parentRaw

        switch item.kind {
        case .userAgent:
            let expected = (exec.home as NSString).appendingPathComponent("Library/LaunchAgents")
            let real = AdminRunner.realPath(expected) ?? expected
            guard parent == real || parentRaw == expected else { return "fora de ~/Library/LaunchAgents" }
        case .systemAgent, .systemDaemon:
            let dir = item.kind == .systemAgent ? StartupScanner.systemAgentsDir : StartupScanner.systemDaemonsDir
            guard parent == dir, parentRaw == dir else { return "fora de \(dir)" }
            if StartupScanner.isAppleLabel(name) || StartupScanner.isAppleLabel(label) {
                return "componente do macOS"
            }
        case .loginItem:
            break
        }
        return nil
    }

    static func target(_ item: StartupItem, exec: StartupExec) -> String {
        item.kind == .systemDaemon ? "system/\(item.label)" : "gui/\(exec.uid)/\(item.label)"
    }

    static func domain(_ item: StartupItem, exec: StartupExec) -> String {
        item.kind == .systemDaemon ? "system" : "gui/\(exec.uid)"
    }

    /// `bootout` falha quando o serviço não está carregado; isso não é erro para nós.
    static func bootoutIgnorable(_ r: StartupCmdResult) -> Bool {
        r.ok || [3, 36, 113].contains(r.status) || r.message.contains("No such process")
            || r.message.contains("Could not find")
    }

    // MARK: - Ativar / desativar

    static func setEnabled(_ item: StartupItem, enabled: Bool, exec: StartupExec) -> StartupActionResult {
        if let why = refusal(for: item, exec: exec) { return StartupActionResult(ok: false, message: why) }
        guard item.kind != .loginItem else {
            return StartupActionResult(ok: false, message: "itens de sessão só podem ser removidos da lista")
        }
        let target = target(item, exec: exec)
        let plist = item.plistPath ?? ""

        if item.kind == .systemDaemon {
            let q = AdminRunner.quote
            let script = enabled
                ? "\(launchctl) enable \(q(target)); \(launchctl) bootstrap system \(q(plist))"
                : "\(launchctl) bootout \(q(target)) 2>/dev/null; \(launchctl) disable \(q(target))"
            let r = exec.admin(script, enabled ? "O FileDiet quer ativar o serviço \(item.name)."
                                               : "O FileDiet quer desativar o serviço \(item.name).")
            if r.canceled { return StartupActionResult(ok: false, canceled: true, message: "Senha não informada.") }
            if !r.ok { return StartupActionResult(ok: false, message: r.output.isEmpty ? "O comando falhou." : r.output) }
            return StartupActionResult(ok: true, message: enabled ? "\(item.name) foi ativado."
                                                                  : "\(item.name) foi desativado.")
        }

        // Agentes (do usuário ou de /Library/LaunchAgents): domínio gui do usuário, sem senha.
        if enabled {
            let en = exec.run(launchctl, ["enable", target])
            guard en.ok else { return StartupActionResult(ok: false, message: failure("ativar", en)) }
            let boot = exec.run(launchctl, ["bootstrap", domain(item, exec: exec), plist])
            if !boot.ok {
                return StartupActionResult(ok: true, message: "\(item.name) foi ativado, mas não pôde ser carregado "
                                           + "agora (\(boot.message)). Ele volta a abrir no próximo login.")
            }
            return StartupActionResult(ok: true, message: "\(item.name) foi ativado e carregado.")
        } else {
            let out = exec.run(launchctl, ["bootout", target])
            let dis = exec.run(launchctl, ["disable", target])
            guard dis.ok else { return StartupActionResult(ok: false, message: failure("desativar", dis)) }
            if !bootoutIgnorable(out) {
                return StartupActionResult(ok: true, message: "\(item.name) não vai mais abrir sozinho, mas não "
                                           + "pôde ser parado agora (\(out.message)).")
            }
            return StartupActionResult(ok: true, message: "\(item.name) foi parado e não abre mais sozinho.")
        }
    }

    // MARK: - Remover

    static func remove(_ item: StartupItem, exec: StartupExec) -> StartupActionResult {
        if let why = refusal(for: item, exec: exec) { return StartupActionResult(ok: false, message: why) }
        switch item.kind {
        case .loginItem: return removeLoginItem(item, exec: exec)
        case .userAgent: return removeUserAgent(item, exec: exec)
        case .systemAgent, .systemDaemon: return removeSystemItem(item, exec: exec)
        }
    }

    static func removeUserAgent(_ item: StartupItem, exec: StartupExec) -> StartupActionResult {
        guard let plist = item.plistPath else { return StartupActionResult(ok: false, message: "sem plist") }
        _ = exec.run(launchctl, ["bootout", target(item, exec: exec)])
        let r = exec.trash([plist])
        if let f = r.failed.first {
            return StartupActionResult(ok: false, message: "Não foi possível mover para a Lixeira: \(f.reason)")
        }
        return StartupActionResult(ok: true, message: "\(item.name) foi parado e o arquivo foi para a Lixeira.")
    }

    /// Destino na Lixeira do usuário sem sobrescrever nada que já esteja lá.
    static func trashDestination(for plist: String, exec: StartupExec, now: Date = Date()) -> String {
        let trash = (exec.home as NSString).appendingPathComponent(".Trash")
        let name = (plist as NSString).lastPathComponent
        var dest = (trash as NSString).appendingPathComponent(name)
        if exec.fileExists(dest) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let base = (name as NSString).deletingPathExtension
            dest = (trash as NSString).appendingPathComponent("\(base) \(f.string(from: now)).plist")
        }
        return dest
    }

    static func removeSystemItem(_ item: StartupItem, exec: StartupExec) -> StartupActionResult {
        guard let plist = item.plistPath else { return StartupActionResult(ok: false, message: "sem plist") }
        let q = AdminRunner.quote
        let dest = trashDestination(for: plist, exec: exec)
        // Como root numa pasta do usuário: recusa se o destino já existir (mv -n sairia com sucesso sem
        // mover e o chown pegaria o arquivo de outro), só troca o dono se o plist saiu mesmo do lugar, e
        // usa chown -h para nunca seguir um link simbólico.
        let qd = q(dest), qp = q(plist)
        let script = "if [ -e \(qd) ] || [ -L \(qd) ]; then echo 'O destino na Lixeira já existe.' >&2; exit 1; fi; "
            + "\(launchctl) bootout \(q(target(item, exec: exec))) 2>/dev/null; "
            + "/bin/mv -n -- \(qp) \(qd) && [ ! -e \(qp) ] && [ ! -L \(qp) ] && /usr/sbin/chown -h \(exec.uid) \(qd)"
        let r = exec.admin(script, "O FileDiet quer remover \(item.name) dos itens de início.")
        if r.canceled { return StartupActionResult(ok: false, canceled: true, message: "Senha não informada.") }
        if !r.ok { return StartupActionResult(ok: false, message: r.output.isEmpty ? "O comando falhou." : r.output) }
        if exec.fileExists(plist) {
            return StartupActionResult(ok: false, message: "O arquivo continua no lugar (protegido pelo macOS?).")
        }
        return StartupActionResult(ok: true, message: "\(item.name) foi parado e o arquivo foi para a Lixeira.")
    }

    static func removeLoginItem(_ item: StartupItem, exec: StartupExec) -> StartupActionResult {
        // O nome vai como argumento do script, sem passar por aspas do AppleScript.
        let r = exec.run("/usr/bin/osascript", [
            "-e", "on run argv",
            "-e", "tell application \"System Events\" to delete login item (item 1 of argv)",
            "-e", "end run",
            item.label,
        ])
        if !r.ok {
            if StartupScanner.isAutomationDenial(r.error) {
                return StartupActionResult(ok: false, message: "O macOS não permitiu que o FileDiet controle o "
                                           + "System Events. Libere em Privacidade e Segurança › Automação.")
            }
            return StartupActionResult(ok: false, message: failure("remover", r))
        }
        return StartupActionResult(ok: true, message: "\(item.name) não abre mais ao entrar na sessão.")
    }

    private static func failure(_ verb: String, _ r: StartupCmdResult) -> String {
        let m = r.message
        return "Não foi possível \(verb)" + (m.isEmpty ? " (código \(r.status))." : ": \(m)")
    }
}
