import Foundation

// Catálogo de alvos da Limpeza do sistema, medição e execução da limpeza.
// Nada aqui depende da interface: pode rodar fora da main actor.

/// O que a limpeza faz com uma categoria.
enum CleanupAction: Sendable {
    /// Move para a Lixeira os itens de dentro das pastas (nunca a pasta-raiz).
    case trashContents
    /// Esvazia a Lixeira: apaga de vez os itens de dentro de ~/.Trash.
    case emptyTrash
    /// Simuladores do Xcode: usa `xcrun simctl delete unavailable` quando existe.
    case simulators
    /// Só para informação; nunca é apagado.
    case info
}

struct CleanupTarget: Sendable, Identifiable {
    let id: String
    let name: String
    let detail: String
    let symbol: String
    let safety: Safety
    let paths: [String]
    /// Subpastas que já aparecem em outro item e não devem ser contadas duas vezes.
    var excluding: [String] = []
    var action: CleanupAction = .trashContents
    /// Fica em pastas do sistema (/Library, /private/var): só pode ser apagado como administrador,
    /// item a item conforme `AdminRunner.refusal(for:)`, e de vez (não vai para a Lixeira).
    var needsAdmin = false
}

enum CleanupCatalog {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    static func h(_ p: String) -> String { home + "/" + p }

    static var trashRoot: String { h(".Trash") }

    /// Pasta temporária do usuário (o "T" em /private/var/folders).
    static var userTemp: String {
        var t = NSTemporaryDirectory()
        while t.count > 1, t.hasSuffix("/") { t.removeLast() }
        return t
    }

    static var all: [CleanupTarget] {
        [
            CleanupTarget(id: "caches", name: "Caches de apps",
                          detail: "Arquivos que os apps guardam para abrir mais rápido; eles recriam o que precisarem.",
                          symbol: "shippingbox", safety: .safe, paths: [h("Library/Caches")]),
            CleanupTarget(id: "logs", name: "Logs de apps",
                          detail: "Registros e relatórios de falhas dos apps.",
                          symbol: "doc.text", safety: .safe, paths: [h("Library/Logs")]),
            CleanupTarget(id: "derived", name: "Xcode: DerivedData",
                          detail: "Compilações intermediárias; o Xcode refaz na próxima compilação.",
                          symbol: "hammer", safety: .safe, paths: [h("Library/Developer/Xcode/DerivedData")]),
            CleanupTarget(id: "devicesupport", name: "Xcode: suporte a aparelhos",
                          detail: "Símbolos de depuração; baixados de novo ao conectar o aparelho.",
                          symbol: "iphone", safety: .safe,
                          paths: [h("Library/Developer/Xcode/iOS DeviceSupport"),
                                  h("Library/Developer/Xcode/watchOS DeviceSupport"),
                                  h("Library/Developer/Xcode/tvOS DeviceSupport")]),
            CleanupTarget(id: "previews", name: "Xcode: Previews",
                          detail: "Dados das pré-visualizações do SwiftUI; recriados quando necessário.",
                          symbol: "rectangle.on.rectangle", safety: .safe,
                          paths: [h("Library/Developer/Xcode/UserData/Previews")]),
            CleanupTarget(id: "devcaches", name: "Caches de desenvolvimento",
                          detail: "npm, Cargo, Gradle, Maven e ~/.cache; baixados de novo quando necessário.",
                          symbol: "terminal", safety: .safe,
                          paths: [h(".npm"), h(".cargo/registry"), h(".gradle/caches"), h(".m2/repository"),
                                  h(".cache")]),
            CleanupTarget(id: "ipsw", name: "Atualizações de iPhone e iPad",
                          detail: "Instaladores de iOS já baixados pelo Finder.",
                          symbol: "arrow.down.circle", safety: .safe,
                          paths: [h("Library/iTunes/iPhone Software Updates"),
                                  h("Library/iTunes/iPad Software Updates")]),
            CleanupTarget(id: "temp", name: "Arquivos temporários",
                          detail: "O macOS limpa sozinho ao reiniciar; apagar com apps abertos pode causar erros.",
                          symbol: "clock.arrow.circlepath", safety: .careful, paths: [userTemp]),
            CleanupTarget(id: "simulators", name: "Xcode: simuladores",
                          detail: "Aparelhos simulados e seus dados.",
                          symbol: "ipad.and.iphone", safety: .careful,
                          paths: [h("Library/Developer/CoreSimulator/Devices"),
                                  h("Library/Developer/CoreSimulator/Caches")],
                          action: .simulators),
            CleanupTarget(id: "archives", name: "Xcode: Archives",
                          detail: "Versões já geradas dos seus apps; necessárias para símbolos de falhas.",
                          symbol: "archivebox", safety: .careful, paths: [h("Library/Developer/Xcode/Archives")]),
            CleanupTarget(id: "iosbackup", name: "Backups de iPhone e iPad",
                          detail: "Confira se há cópia no iCloud antes de apagar.",
                          symbol: "externaldrive.badge.timemachine", safety: .careful,
                          paths: [h("Library/Application Support/MobileSync/Backup")]),
            CleanupTarget(id: "trash", name: "Lixeira",
                          detail: "Itens que você já mandou para a Lixeira. Esvaziar apaga de vez.",
                          symbol: "trash", safety: .careful, paths: [trashRoot], action: .emptyTrash),
            CleanupTarget(id: "syscaches", name: "Caches do sistema",
                          detail: "Caches compartilhados por todos os usuários.",
                          symbol: "gearshape.2", safety: .safe, paths: ["/Library/Caches"], needsAdmin: true),
            CleanupTarget(id: "syslogs", name: "Logs do sistema",
                          detail: "Registros e diagnósticos do macOS.",
                          symbol: "list.bullet.rectangle", safety: .safe,
                          paths: ["/private/var/log", "/Library/Logs"], needsAdmin: true),
            CleanupTarget(id: "updates", name: "Atualizações baixadas",
                          detail: "Instaladores de atualização do macOS já baixados.",
                          symbol: "arrow.down.app", safety: .safe, paths: ["/Library/Updates"], needsAdmin: true),
            CleanupTarget(id: "appsupport", name: "Dados de apps (Application Support)",
                          detail: "Configurações e documentos dos apps; limpe pelo próprio app.",
                          symbol: "folder.badge.gearshape", safety: .keep,
                          paths: [h("Library/Application Support")],
                          excluding: [h("Library/Application Support/MobileSync")], action: .info),
            CleanupTarget(id: "containers", name: "Containers de apps",
                          detail: "Dados de apps da App Store, Docker etc.; limpe pelo próprio app.",
                          symbol: "square.stack.3d.up", safety: .keep,
                          paths: [h("Library/Containers"), h("Library/Group Containers")], action: .info),
            CleanupTarget(id: "swap", name: "Memória virtual (swap)",
                          detail: "Gerida pelo macOS; diminui ao reiniciar.",
                          symbol: "memorychip", safety: .keep, paths: ["/private/var/vm"], action: .info,
                          needsAdmin: true),
        ]
    }
}

// MARK: - Medição

/// Um item de dentro de uma pasta do catálogo (é a unidade que pode ser apagada).
struct CleanupItem: Sendable, Identifiable, Hashable {
    let path: String
    let name: String
    let bytes: Int64
    let files: Int
    /// Por que este item não pode ser apagado (itens de sistema recusados pelo `AdminRunner`), ou nil.
    var blockedReason: String? = nil
    var id: String { path }
}

/// Resultado da medição de um alvo do catálogo.
struct CleanupCategory: Sendable, Identifiable {
    let target: CleanupTarget
    /// Itens de dentro das pastas, do maior para o menor.
    let items: [CleanupItem]
    let bytes: Int64
    let files: Int
    /// Alguma parte não pôde ser lida (falta de permissão): o tamanho é parcial.
    let partial: Bool
    /// Pastas do alvo que existem no disco.
    let existing: [String]
    /// Simuladores: `simctl` disponível, a limpeza é feita por ele.
    var usesSimctl = false

    var id: String { target.id }

    /// Itens que podem ser marcados (os de sistema recusados ficam de fora).
    var cleanableItems: [CleanupItem] { items.filter { $0.blockedReason == nil } }

    /// Tamanho do que pode de fato ser limpo.
    var cleanableBytes: Int64 { cleanableItems.reduce(0) { $0 + $1.bytes } }

    /// Pode ser marcada para limpeza.
    var selectable: Bool {
        target.safety != .keep && target.action != .info && !cleanableItems.isEmpty
    }

    /// Limpar exige a senha de administrador (e apaga de vez).
    var needsAdmin: Bool { target.needsAdmin }

    /// Identificador de seleção da categoria inteira (para os simuladores com simctl).
    var simctlToken: String { "simctl:" + target.id }
}

enum CleanupScanner {
    /// Mede um alvo item a item. Interrompe cedo se a tarefa for cancelada.
    static func measure(_ t: CleanupTarget, simctl: Bool = false) -> CleanupCategory {
        let fm = FileManager.default
        let excluded = Set(t.excluding)
        let existing = t.paths.filter { fm.fileExists(atPath: $0) }
        var items: [CleanupItem] = []
        var bytes: Int64 = 0, files = 0, partial = false

        for root in existing {
            if Task.isCancelled { break }
            var isDir: ObjCBool = false
            fm.fileExists(atPath: root, isDirectory: &isDir)
            guard isDir.boolValue else {
                let r = DiskUsage.size(of: root)
                bytes += r.bytes; files += r.files
                items.append(CleanupItem(path: root, name: label(root, root: root, multi: false),
                                         bytes: r.bytes, files: r.files,
                                         blockedReason: t.needsAdmin ? AdminRunner.refusal(for: root) : nil))
                continue
            }
            guard let children = try? fm.contentsOfDirectory(atPath: root) else {
                partial = true
                continue
            }
            for name in children {
                if Task.isCancelled { break }
                let child = root + "/" + name
                if excluded.contains(child) { continue }
                let r = DiskUsage.size(of: child, excluding: excluded)
                bytes += r.bytes; files += r.files; partial = partial || r.partial
                items.append(CleanupItem(path: child, name: label(child, root: root, multi: existing.count > 1),
                                         bytes: r.bytes, files: r.files,
                                         blockedReason: t.needsAdmin ? AdminRunner.refusal(for: child) : nil))
            }
        }
        items.sort { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.name < $1.name }
        return CleanupCategory(target: t, items: items, bytes: bytes, files: files, partial: partial,
                               existing: existing, usesSimctl: t.action == .simulators && simctl)
    }

    /// Mesma medição, garantidamente fora da main actor.
    @concurrent
    static func measureConcurrently(_ t: CleanupTarget, simctl: Bool) async -> CleanupCategory {
        measure(t, simctl: simctl)
    }

    /// Nome amigável de um item.
    static func label(_ path: String, root: String, multi: Bool) -> String {
        let name = (path as NSString).lastPathComponent
        if root.hasSuffix("CoreSimulator/Devices"), let device = simulatorName(path) {
            return device
        }
        guard multi else { return name }
        let parent = tilde(root)
        return parent + " › " + name
    }

    static func tilde(_ path: String) -> String {
        path.hasPrefix(CleanupCatalog.home + "/") ? "~" + path.dropFirst(CleanupCatalog.home.count) : path
    }

    /// Nome e sistema de um simulador, lidos do device.plist.
    static func simulatorName(_ dir: String) -> String? {
        guard let data = FileManager.default.contents(atPath: dir + "/device.plist"),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let name = plist["name"] as? String
        else { return nil }
        if let runtime = plist["runtime"] as? String,
           let last = runtime.split(separator: ".").last {
            let parts = last.split(separator: "-")
            if let os = parts.first, parts.count > 1 {
                return "\(name) (\(os) \(parts.dropFirst().joined(separator: ".")))"
            }
        }
        return name
    }

    /// `simctl` existe na pasta de desenvolvedor ativa (sem disparar o instalador das ferramentas).
    static func simctlAvailable() -> Bool {
        let fm = FileManager.default
        let dev: String
        if let link = try? fm.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link") {
            dev = link
        } else {
            dev = "/Applications/Xcode.app/Contents/Developer"
        }
        return fm.isExecutableFile(atPath: dev + "/usr/bin/simctl")
    }

    /// Nomes dos snapshots locais do Time Machine no disco do sistema.
    static func localSnapshots() -> [String] {
        let out = run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]).output
        return out.split(separator: "\n").map(String.init).filter { $0.hasPrefix("com.apple.") }
    }

    /// Roda um programa e devolve o código de saída e o texto da saída.
    static func run(_ tool: String, _ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        guard (try? p.run()) != nil else { return (-1, "") }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}

// MARK: - Limpeza

/// O que será feito ao limpar.
struct CleanupPlan: Sendable {
    /// Itens do usuário: vão para a Lixeira.
    var moveToTrash: [String] = []
    /// Itens de dentro de ~/.Trash, apagados de vez.
    var removeFromTrash: [String] = []
    /// Itens de pastas do sistema, apagados de vez como administrador (um só pedido de senha).
    var removeAsAdmin: [String] = []
    var runSimctl = false
    var bytes: Int64 = 0
    var trashBytes: Int64 = 0
    var adminBytes: Int64 = 0
    /// Resumo por categoria, para a confirmação, separado por destino.
    var trashLines: [String] = []
    var emptyTrashLines: [String] = []
    var adminLines: [String] = []
    var otherLines: [String] = []

    var isEmpty: Bool { moveToTrash.isEmpty && removeFromTrash.isEmpty && removeAsAdmin.isEmpty && !runSimctl }
    var count: Int { moveToTrash.count + removeFromTrash.count + removeAsAdmin.count }
}

/// Monta o plano e o texto da confirmação. Puro: não toca em arquivos.
enum CleanupPlanner {
    /// Itens marcados em `only` (ou todos os que podem ser limpos, se nil) das categorias dadas.
    static func plan(for cats: [CleanupCategory], only: Set<String>?) -> CleanupPlan {
        var p = CleanupPlan()
        for c in cats where c.selectable {
            if c.usesSimctl {
                if only?.contains(c.simctlToken) ?? true {
                    p.runSimctl = true
                    p.otherLines.append("• \(c.target.name): remover simuladores indisponíveis (xcrun simctl)")
                }
                continue
            }
            let chosen = c.cleanableItems.filter { only?.contains($0.id) ?? true }
            guard !chosen.isEmpty else { continue }
            let bytes = chosen.reduce(0) { $0 + $1.bytes }
            p.bytes += bytes
            let line = "• \(c.target.name): \(formatBytes(bytes)) em "
                + (chosen.count == 1 ? "1 item" : "\(chosen.count) itens")
            if c.needsAdmin {
                p.removeAsAdmin += chosen.map(\.path)
                p.adminBytes += bytes
                p.adminLines.append(line)
            } else if c.target.action == .emptyTrash {
                p.removeFromTrash += chosen.map(\.path)
                p.trashBytes += bytes
                p.emptyTrashLines.append(line)
            } else {
                p.moveToTrash += chosen.map(\.path)
                p.trashLines.append(line)
            }
        }
        return p
    }

    /// Título, texto e botão da confirmação, listando à parte o que vai para a Lixeira e o que é apagado de vez.
    static func confirmation(for plan: CleanupPlan) -> (title: String, message: String, button: String) {
        var sections: [String] = []
        if !plan.trashLines.isEmpty {
            sections.append("Vão para a Lixeira:\n" + plan.trashLines.joined(separator: "\n"))
        }
        if !plan.emptyTrashLines.isEmpty {
            sections.append("Apagados de vez da Lixeira:\n" + plan.emptyTrashLines.joined(separator: "\n"))
        }
        if !plan.adminLines.isEmpty {
            sections.append("Apagados de vez como administrador (arquivos de sistema):\n"
                            + plan.adminLines.joined(separator: "\n"))
        }
        if !plan.otherLines.isEmpty {
            sections.append(plan.otherLines.joined(separator: "\n"))
        }
        var msg = sections.joined(separator: "\n\n")
        msg += "\n\nTotal: \(formatBytes(plan.bytes))."
        if !plan.moveToTrash.isEmpty {
            msg += "\n\nOs itens movidos para a Lixeira só liberam o espaço de vez quando você esvaziá-la."
        }
        if !plan.removeFromTrash.isEmpty {
            msg += "\n\nAtenção: os \(formatBytes(plan.trashBytes)) da Lixeira serão apagados de vez e não "
                + "poderão ser recuperados."
        }
        if !plan.removeAsAdmin.isEmpty {
            msg += "\n\nAtenção: os \(formatBytes(plan.adminBytes)) de arquivos de sistema pertencem ao macOS e "
                + "não vão para a Lixeira: serão apagados de vez, sem volta. O macOS vai pedir a sua senha de "
                + "administrador."
        }
        let button: String
        if !plan.removeAsAdmin.isEmpty {
            button = "Continuar e pedir a senha"
        } else if !plan.removeFromTrash.isEmpty {
            button = "Limpar e esvaziar a Lixeira"
        } else {
            button = "Mover para a Lixeira"
        }
        return ("Limpar \(formatBytes(plan.bytes))?", msg, button)
    }
}

struct CleanupFailure: Sendable, Identifiable {
    let id = UUID()
    let path: String
    let reason: String
}

struct CleanupReport: Sendable {
    var movedBytes: Int64 = 0
    var movedCount = 0
    var deletedBytes: Int64 = 0
    var deletedCount = 0
    /// Itens de sistema apagados como administrador.
    var adminBytes: Int64 = 0
    var adminCount = 0
    /// O usuário fechou o pedido de senha: os itens de sistema ficaram onde estavam.
    var adminCanceled = false
    var adminCanceledCount = 0
    var simctlRan = false
    var simctlFreed: Int64 = 0
    var failures: [CleanupFailure] = []
    var date = Date()

    var total: Int64 { movedBytes + deletedBytes + adminBytes + simctlFreed }
}

enum CleanupEngine {
    static let adminPrompt = "O FileDiet precisa da sua senha para apagar arquivos de sistema selecionados."

    /// Executa o plano. Bloqueia: chame fora da main actor. `trash` e `adminRemove` podem ser trocados em testes.
    static func execute(_ plan: CleanupPlan, trashRoot: String = CleanupCatalog.trashRoot,
                        trash: ([String]) -> FileOps.TrashResult = FileOps.trash,
                        adminRemove: ([String], String) -> FileOps.TrashResult = AdminRunner.removeAsAdmin,
                        simctl: (inout CleanupReport) -> Void = runSimctl) -> CleanupReport {
        var r = CleanupReport()
        // A Lixeira primeiro, para não apagar de vez o que esta mesma limpeza vai mover para lá.
        if !plan.removeFromTrash.isEmpty {
            removePermanently(plan.removeFromTrash, trashRoot: trashRoot, into: &r)
        }
        if !plan.moveToTrash.isEmpty {
            let t = trash(plan.moveToTrash)
            r.movedBytes += t.freed
            r.movedCount += t.moved.count
            r.failures += t.failed.map { CleanupFailure(path: $0.path, reason: $0.reason) }
        }
        if !plan.removeAsAdmin.isEmpty {
            let a = adminRemove(plan.removeAsAdmin, adminPrompt)
            r.adminBytes += a.freed
            r.adminCount += a.moved.count
            if !a.canceled.isEmpty {
                r.adminCanceled = true
                r.adminCanceledCount += a.canceled.count
            }
            r.failures += a.failed.map { CleanupFailure(path: $0.path, reason: $0.reason) }
        }
        if plan.runSimctl { simctl(&r) }
        r.date = Date()
        return r
    }
    /// Apaga de vez, mas só itens que estão diretamente dentro da Lixeira.
    static func removePermanently(_ paths: [String], trashRoot: String, into r: inout CleanupReport) {
        let fm = FileManager.default
        let root = (trashRoot as NSString).standardizingPath
        for path in paths {
            let p = (path as NSString).standardizingPath
            guard (p as NSString).deletingLastPathComponent == root,
                  !(p as NSString).lastPathComponent.hasPrefix(".."),
                  !FileOps.isProtected(p)
            else {
                r.failures.append(CleanupFailure(path: path, reason: "fora da Lixeira"))
                continue
            }
            let size = DiskUsage.size(of: p).bytes
            do {
                try fm.removeItem(atPath: p)
                r.deletedBytes += size
                r.deletedCount += 1
            } catch {
                r.failures.append(CleanupFailure(path: path, reason: error.localizedDescription))
            }
        }
    }

    static func runSimctl(into r: inout CleanupReport) {
        let devices = CleanupCatalog.h("Library/Developer/CoreSimulator/Devices")
        let before = DiskUsage.size(of: devices).bytes
        let result = CleanupScanner.run("/usr/bin/xcrun", ["simctl", "delete", "unavailable"])
        if result.status == 0 {
            r.simctlRan = true
            r.simctlFreed = max(0, before - DiskUsage.size(of: devices).bytes)
        } else {
            let msg = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            r.failures.append(CleanupFailure(path: "xcrun simctl delete unavailable",
                                             reason: msg.isEmpty ? "falhou (código \(result.status))" : msg))
        }
    }
}
