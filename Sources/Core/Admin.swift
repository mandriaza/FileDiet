import Foundation

/// Comandos que precisam de administrador. O macOS mostra o pedido de senha padrão (via osascript)
/// a cada chamada; nada fica instalado no sistema. Toda operação como root passa por aqui.
enum AdminRunner {
    struct Result: Sendable {
        var ok: Bool
        /// O usuário fechou o pedido de senha.
        var canceled: Bool
        var output: String
    }

    /// Põe um valor entre aspas simples para o shell.
    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Roda um script de shell como administrador. Bloqueia até terminar: chame fora da main actor.
    /// `prompt` aparece no pedido de senha.
    static func run(_ script: String, prompt: String) -> Result {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        // O script vai como argumento, sem passar por aspas do AppleScript.
        p.arguments = ["-e", "on run argv",
                       "-e", "do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges",
                       "-e", "end run",
                       script, prompt]
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { return Result(ok: false, canceled: false, output: error.localizedDescription) }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        let e = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let errText = String(decoding: e, as: UTF8.self)
        // Erro -128 do AppleScript: o pedido de senha foi fechado.
        let canceled = p.terminationStatus != 0 && errText.contains("(-128)")
        let text = p.terminationStatus == 0 ? String(decoding: o, as: UTF8.self) : errText
        return Result(ok: p.terminationStatus == 0, canceled: canceled,
                      output: text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Pastas do sistema cujo CONTEÚDO pode ser apagado como administrador. Só itens dentro delas
    /// (nunca a própria pasta) são aceitos por `removeAsAdmin`.
    static let removableRoots = [
        "/Library/Caches",
        "/Library/Logs",
        "/private/var/log",
        "/Library/Updates",
    ]

    /// Diz por que um caminho não pode ser apagado como administrador, ou nil se pode.
    static func refusal(for path: String) -> String? {
        let std = (path as NSString).standardizingPath
        guard std.hasPrefix("/"), !std.contains("/../"), !std.hasSuffix("/..") else { return "caminho inválido" }
        // Resolve links nas pastas-pai (ex.: /var -> /private/var) e exige que continue dentro da lista.
        let name = (std as NSString).lastPathComponent
        guard !name.isEmpty, name != ".", name != ".." else { return "caminho inválido" }
        guard let parent = realPath((std as NSString).deletingLastPathComponent) else { return "pasta não encontrada" }
        // A pasta-pai real precisa ser uma das raízes ou estar dentro delas.
        guard removableRoots.contains(where: { parent == $0 || parent.hasPrefix($0 + "/") }) else {
            return "fora das pastas permitidas"
        }
        // Itens com nome de componente do sistema ficam de fora mesmo dentro das raízes.
        if parent == "/Library/Caches" && name.lowercased().hasPrefix("com.apple.") { return "cache do macOS" }
        return nil
    }

    /// Caminho real (sem links simbólicos), como o realpath(3). Nil se não existir.
    static func realPath(_ path: String) -> String? {
        guard let c = Darwin.realpath(path, nil) else { return nil }
        defer { free(c) }
        return String(cString: c)
    }

    /// Apaga de vez (não vai para a Lixeira) itens de pastas do sistema, como administrador, num único
    /// pedido de senha. Caminhos fora de `removableRoots` são recusados antes de pedir a senha.
    /// Links simbólicos são apagados como link, sem seguir o destino.
    static func removeAsAdmin(_ paths: [String], prompt: String) -> FileOps.TrashResult {
        removeAsAdmin(paths, prompt: prompt, admin: { run($0, prompt: $1) })
    }

    /// Mesma coisa, com o executor de administrador injetável (testes).
    static func removeAsAdmin(_ paths: [String], prompt: String,
                              admin: (_ script: String, _ prompt: String) -> Result) -> FileOps.TrashResult {
        var r = FileOps.TrashResult()
        var ok: [(parent: String, name: String)] = []
        for p in paths {
            if let why = refusal(for: p) {
                r.failed.append((p, why))
            } else if let parent = realPath((p as NSString).standardizingPath.deletingLastPathComponentString) {
                // Apaga pelo caminho real já verificado, não pelo texto recebido.
                ok.append((parent, (p as NSString).standardizingPath.lastPathComponentString))
            }
        }
        guard !ok.isEmpty else { return r }
        let full = ok.map { ($0.parent as NSString).appendingPathComponent($0.name) }
        let sizes = full.map { DiskUsage.size(of: $0).bytes }
        let res = admin(removeScript(ok), prompt)
        if res.canceled {
            r.canceled = full
            return r
        }
        let fm = FileManager.default
        for (p, size) in zip(full, sizes) {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: p, isDirectory: &isDir) || (try? fm.destinationOfSymbolicLink(atPath: p)) != nil {
                r.failed.append((p, res.ok ? "não foi apagado (protegido pelo macOS?)" : res.output))
            } else {
                r.freed += size
                r.moved.append(p)
            }
        }
        return r
    }

    /// Script de `removeAsAdmin`. Para cada item, entra na pasta-pai real, confere de novo (já como root)
    /// que ela é a mesma que foi verificada e só então apaga o item pelo nome, relativo a ela: um link
    /// simbólico trocado no caminho entre a verificação e o uso não desvia o `rm`. A falha de um item não
    /// impede os outros. -P não é usado (lento e inútil em SSD).
    static func removeScript(_ items: [(parent: String, name: String)]) -> String {
        var lines = ["__fd_rc=0"]
        for (parent, name) in items {
            let qp = quote(parent)
            lines.append("( cd -P -- \(qp) && [ \"$(/bin/pwd -P)\" = \(qp) ] && /bin/rm -rf -- \(quote(name)) )"
                         + " || { echo \"falhou: \"\(quote(parent + "/" + name)) >&2; __fd_rc=1; }")
        }
        lines.append("exit $__fd_rc")
        return lines.joined(separator: "\n")
    }
}

private extension String {
    var deletingLastPathComponentString: String { (self as NSString).deletingLastPathComponent }
    var lastPathComponentString: String { (self as NSString).lastPathComponent }
}
