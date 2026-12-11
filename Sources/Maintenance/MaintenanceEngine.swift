import AppKit
import Darwin
import Foundation

// Parte sem interface do módulo Manutenção: lista de tarefas, montagem do script, leitura da saída
// e leituras do sistema (memória, tempo ligado, snapshots). Nada aqui toca a main actor.

enum MaintenanceTaskID: String, CaseIterable, Sendable, Identifiable {
    case purgeMemory, flushDNS, reindexSpotlight, rebuildLaunchServices, clearFontCache, thinSnapshots, verifyDisk
    case reindexMail, clearQuickLook, resetLaunchpad, restartDock, restartFinder, purgeableSpace, periodicScripts

    var id: String { rawValue }
}

struct MaintenanceTask: Identifiable, Sendable {
    let id: MaintenanceTaskID
    let title: String
    let symbol: String
    /// O que faz e quando ajuda, em uma ou duas frases.
    let summary: String
    /// Efeito colateral que a pessoa precisa saber antes de rodar.
    let warning: String?
    let needsAdmin: Bool
    /// Comando de shell (/bin/sh). Sem entrada do usuário: tudo fixo. Vazio nas tarefas nativas.
    let command: String
    /// Como a tarefa é executada. Padrão: o comando de shell.
    var kind: Kind = .shell
    /// Nome do app que precisa estar fechado para a tarefa rodar (a tarefa recusa se estiver aberto).
    var requiresAppClosed: String? = nil

    enum Kind: Sendable, Equatable {
        /// Roda `command` num shell.
        case shell
        /// Apaga (para a Lixeira) o índice do Mail do usuário. Feita dentro do app, sem shell.
        case mailReindex
        /// Só informa quanto espaço o macOS considera purgável. Não altera nada.
        case purgeableInfo
    }

    /// Tarefa só de leitura: mostra uma informação e não muda nada no Mac.
    var isInformational: Bool { kind == .purgeableInfo }
}

enum MaintenanceCatalog {
    static let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/"
        + "LaunchServices.framework/Support/lsregister"

    /// Tarefas oferecidas neste Mac.
    static let all: [MaintenanceTask] = available(osMajor: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
                                                   periodicExists: FileManager.default.isExecutableFile(atPath: periodicPath))

    static let periodicPath = "/usr/sbin/periodic"

    /// Os scripts periódicos (daily/weekly/monthly) só são úteis antes do macOS 14: a partir dele a
    /// Apple deixou de depender deles (a rotação de logs e a limpeza passaram para serviços do launchd e
    /// do newsyslog), então rodá-los à mão não faz nada de útil e a tarefa nem aparece.
    static func offersPeriodic(osMajor: Int, periodicExists: Bool) -> Bool {
        osMajor < 14 && periodicExists
    }

    /// Catálogo completo, com as tarefas que dependem do sistema filtradas.
    static func available(osMajor: Int, periodicExists: Bool) -> [MaintenanceTask] {
        everything.filter { $0.id != .periodicScripts || offersPeriodic(osMajor: osMajor, periodicExists: periodicExists) }
    }

    static let everything: [MaintenanceTask] = [
        MaintenanceTask(
            id: .purgeMemory, title: "Liberar memória inativa", symbol: "memorychip",
            summary: "Descarta da memória os dados em cache que nenhum app está usando. O macOS já faz isso "
                + "sozinho quando precisa; ajuda pouco, mas pode aliviar antes de abrir algo muito pesado.",
            warning: "Por alguns minutos os apps podem abrir um pouco mais devagar, até o cache se refazer.",
            needsAdmin: true, command: "/usr/sbin/purge"),
        MaintenanceTask(
            id: .flushDNS, title: "Limpar o cache de DNS", symbol: "network",
            summary: "Esquece os endereços de sites guardados. Ajuda quando um site mudou de servidor, "
                + "não abre só neste Mac ou depois de trocar de rede ou de VPN.",
            warning: nil,
            needsAdmin: true,
            command: "/usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder"),
        MaintenanceTask(
            id: .reindexSpotlight, title: "Reindexar o Spotlight", symbol: "magnifyingglass",
            summary: "Apaga o índice de busca do disco de inicialização e o refaz do zero. Ajuda quando o "
                + "Spotlight não encontra arquivos que existem ou mostra resultados que já foram apagados.",
            warning: "A busca fica incompleta e o Mac mais ocupado por um tempo (de minutos a algumas horas).",
            needsAdmin: true, command: "/usr/bin/mdutil -E /"),
        MaintenanceTask(
            id: .rebuildLaunchServices, title: "Reconstruir a base do Launch Services", symbol: "rectangle.stack",
            summary: "Compacta a base que liga tipos de arquivo aos apps e registra de novo os apps instalados. "
                + "Ajuda quando o menu \u{201C}Abrir com\u{201D} mostra apps repetidos ou que já foram removidos.",
            warning: "Pode levar um ou dois minutos. Algumas mudanças só aparecem depois de reabrir o Finder.",
            needsAdmin: false,
            command: lsregister + " -gc -r -f -all local,system,user"),
        MaintenanceTask(
            id: .clearFontCache, title: "Limpar o cache de fontes do usuário", symbol: "textformat",
            summary: "Remove o cache de fontes da sua conta para o macOS refazê-lo. Ajuda quando textos aparecem "
                + "com a fonte errada, caracteres embaralhados ou um app trava ao listar fontes.",
            warning: "Encerre a sessão ou reinicie o Mac depois, para o cache ser refeito.",
            needsAdmin: false, command: "/usr/bin/atsutil databases -removeUser"),
        MaintenanceTask(
            id: .thinSnapshots, title: "Desbastar snapshots locais do Time Machine", symbol: "clock.arrow.circlepath",
            summary: "Pede ao macOS que apague o máximo possível das cópias locais do Time Machine. O sistema já "
                + "faz isso quando o disco enche; ajuda quando o espaço livre parece menor do que deveria.",
            warning: "Você perde a possibilidade de restaurar versões antigas a partir dessas cópias locais. "
                + "Os backups no disco externo não são afetados.",
            needsAdmin: true, command: "/usr/bin/tmutil thinlocalsnapshots / 999999999999 4"),
        MaintenanceTask(
            id: .verifyDisk, title: "Verificar o disco", symbol: "internaldrive",
            summary: "Confere a estrutura do volume de inicialização, só lendo, sem consertar nada. "
                + "Útil quando o Mac mostra erros de arquivo ou travamentos estranhos.",
            warning: "Pode levar alguns minutos e o Mac pode ficar lento durante a verificação. "
                + "Se encontrar problemas, use o Utilitário de Disco para reparar.",
            needsAdmin: false, command: "/usr/sbin/diskutil verifyVolume /"),
        MaintenanceTask(
            id: .reindexMail, title: "Reindexar o Mail", symbol: "envelope",
            summary: "Move para a Lixeira o índice de busca do Mail (arquivos \u{201C}Envelope Index\u{201D}); o Mail "
                + "o recria ao abrir. Ajuda quando a busca do Mail não acha mensagens ou a lista está desatualizada. "
                + "Exige o Acesso Total ao Disco para o FileDiet (Ajustes do Sistema > Privacidade e Segurança).",
            warning: "Feche o Mail antes: com ele aberto a tarefa é recusada. Na próxima abertura o Mail "
                + "reconstrói o índice, o que pode levar um tempo com muitas mensagens. Seus e-mails não são apagados.",
            needsAdmin: false, command: "", kind: .mailReindex, requiresAppClosed: "Mail"),
        MaintenanceTask(
            id: .clearQuickLook, title: "Limpar o cache do Quick Look", symbol: "eye",
            summary: "Descarta as miniaturas e prévias guardadas pelo Quick Look. Ajuda quando a prévia "
                + "(barra de espaço) mostra uma versão antiga do arquivo ou fica em branco.",
            warning: nil,
            needsAdmin: false, command: "/usr/bin/qlmanage -r cache && /usr/bin/qlmanage -r"),
        MaintenanceTask(
            id: .resetLaunchpad, title: "Limpar o cache de ícones do Launchpad", symbol: "square.grid.3x3",
            summary: "Zera a organização e o cache do Launchpad e reinicia o Dock. Ajuda quando o Launchpad "
                + "mostra ícones errados, genéricos ou apps que já foram removidos.",
            warning: "A ordem e as pastas do Launchpad voltam ao padrão, e o Dock some e reaparece por instantes.",
            needsAdmin: false,
            command: "/usr/bin/defaults write com.apple.dock ResetLaunchPad -bool true && /usr/bin/killall Dock"),
        MaintenanceTask(
            id: .restartDock, title: "Reiniciar o Dock", symbol: "dock.rectangle",
            summary: "Encerra e reabre o Dock. Ajuda quando ele trava, não mostra apps abertos ou o Mission "
                + "Control e os espaços se comportam de forma estranha.",
            warning: "O Dock e o Mission Control somem e reaparecem por alguns segundos; as janelas se reorganizam.",
            needsAdmin: false, command: "/usr/bin/killall Dock"),
        MaintenanceTask(
            id: .restartFinder, title: "Reiniciar o Finder", symbol: "folder",
            summary: "Encerra e reabre o Finder. Ajuda quando ele trava, deixa de atualizar pastas ou mostra "
                + "ícones desatualizados.",
            warning: "As janelas do Finder fecham e reabrem, e a Mesa pisca. Cópias de arquivos em andamento no "
                + "Finder são interrompidas.",
            needsAdmin: false, command: "/usr/bin/killall Finder"),
        MaintenanceTask(
            id: .purgeableSpace, title: "Espaço purgável", symbol: "info.circle",
            summary: "Mostra quanto do disco o macOS considera purgável (caches e cópias que ele apaga sozinho "
                + "quando precisa de espaço). Só informa: nada é apagado, e não há o que liberar à mão.",
            warning: nil,
            needsAdmin: false, command: "", kind: .purgeableInfo),
        MaintenanceTask(
            id: .periodicScripts, title: "Rodar os scripts periódicos", symbol: "calendar.badge.clock",
            summary: "Roda agora as rotinas diária, semanal e mensal do sistema (rotação de logs e limpezas "
                + "internas). Só existe em versões do macOS anteriores à 14.",
            warning: "Pode levar alguns minutos.",
            needsAdmin: true, command: periodicPath + " daily weekly monthly"),
    ]

    /// Busca em todo o catálogo, inclusive tarefas que não aparecem neste Mac.
    static func task(_ id: MaintenanceTaskID) -> MaintenanceTask {
        everything.first { $0.id == id }!
    }
}

/// Resultado de uma tarefa.
struct MaintenanceOutcome: Sendable, Equatable {
    var ok: Bool
    /// Frase curta para o card (motivo do erro, ou resumo do sucesso).
    var message: String
    var seconds: Double
    /// Saída completa do comando (stdout e stderr juntos).
    var output: String
}

/// Montagem do script único e leitura da saída.
enum MaintenanceScript {
    static let marker = "@@FILEDIET-MNT"

    /// Script de shell com os comandos em sequência. Cada um roda num subshell isolado, com a saída
    /// entre marcas, e o código de saída e a duração anotados no fim. A falha de um não para os outros.
    static func build(_ tasks: [MaintenanceTask]) -> String {
        var lines = ["exec 2>&1 </dev/null"]
        for t in tasks {
            lines.append("echo '\(marker):BEGIN:\(t.id.rawValue)'")
            lines.append("__fd_t=$(/bin/date +%s)")
            lines.append("( \(t.command) )")
            lines.append("__fd_rc=$?")
            lines.append("echo \"\(marker):END:\(t.id.rawValue):$__fd_rc:$(( $(/bin/date +%s) - __fd_t ))\"")
        }
        lines.append("exit 0")
        return lines.joined(separator: "\n")
    }

    struct Parsed: Sendable, Equatable {
        var code: Int32
        var seconds: Int
        var output: String
    }

    /// Lê a saída do script. Tarefas sem marca de fim (interrompidas) ficam de fora.
    static func parse(_ output: String) -> [MaintenanceTaskID: Parsed] {
        var result: [MaintenanceTaskID: Parsed] = [:]
        var current: MaintenanceTaskID?
        var buffer: [Substring] = []
        // O "do shell script" do AppleScript troca as quebras de linha por \r; aceita os dois formatos.
        let normalized = output.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for l in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            guard l.hasPrefix(marker + ":") else {
                if current != nil { buffer.append(l) }
                continue
            }
            let parts = l.dropFirst(marker.count + 1).split(separator: ":", omittingEmptySubsequences: false)
            if parts.count == 2, parts[0] == "BEGIN", let id = MaintenanceTaskID(rawValue: String(parts[1])) {
                current = id
                buffer = []
            } else if parts.count == 4, parts[0] == "END", let id = MaintenanceTaskID(rawValue: String(parts[1])),
                      id == current {
                let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                result[id] = Parsed(code: Int32(parts[2]) ?? -1, seconds: Int(parts[3]) ?? 0, output: text)
                current = nil
                buffer = []
            }
        }
        return result
    }

    /// Transforma o que foi lido num resultado para o card.
    static func outcome(_ p: Parsed?, fallbackSeconds: Double) -> MaintenanceOutcome {
        guard let p else {
            return MaintenanceOutcome(ok: false, message: "Não chegou a terminar.", seconds: fallbackSeconds, output: "")
        }
        if p.code == 0 {
            return MaintenanceOutcome(ok: true, message: "Concluído", seconds: Double(p.seconds), output: p.output)
        }
        let last = p.output.split(separator: "\n").last.map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        let message = last.isEmpty ? "Falhou (código \(p.code))." : "\(last) (código \(p.code))"
        return MaintenanceOutcome(ok: false, message: message, seconds: Double(p.seconds), output: p.output)
    }
}

/// Como os comandos são executados. Injetável para testes.
struct MaintenanceExecutor: Sendable {
    /// Roda um script como administrador (um pedido de senha).
    var admin: @Sendable (_ script: String, _ prompt: String) -> AdminRunner.Result
    /// Roda um script como o usuário atual; devolve a saída (stdout e stderr).
    var shell: @Sendable (_ script: String) -> String
    /// Roda uma tarefa nativa (sem shell): Mail e espaço purgável.
    var native: @Sendable (_ task: MaintenanceTask) -> MaintenanceOutcome

    static let live = MaintenanceExecutor(
        admin: { AdminRunner.run($0, prompt: $1) },
        shell: { MaintenanceSystem.runShell($0) },
        native: { MaintenanceNative.run($0) })

    enum Event: Sendable {
        case started([MaintenanceTaskID])
        case finished(MaintenanceTaskID, MaintenanceOutcome)
    }

    /// Roda as tarefas: primeiro todas as de administrador num único script (uma senha só), depois as
    /// demais, uma a uma. Bloqueia: chame fora da main actor.
    func execute(_ tasks: [MaintenanceTask], report: (Event) -> Void) {
        let admin = tasks.filter(\.needsAdmin)
        let user = tasks.filter { !$0.needsAdmin }

        if !admin.isEmpty {
            report(.started(admin.map(\.id)))
            let start = Date()
            let res = self.admin(MaintenanceScript.build(admin),
                                 "O FileDiet precisa da sua senha para rodar tarefas de manutenção.")
            let elapsed = Date().timeIntervalSince(start)
            if res.canceled {
                for t in admin {
                    report(.finished(t.id, MaintenanceOutcome(ok: false, message: "Senha não informada.",
                                                              seconds: 0, output: "")))
                }
            } else if !res.ok {
                let msg = res.output.isEmpty ? "Não foi possível rodar como administrador." : res.output
                for t in admin {
                    report(.finished(t.id, MaintenanceOutcome(ok: false, message: msg, seconds: elapsed,
                                                              output: res.output)))
                }
            } else {
                let parsed = MaintenanceScript.parse(res.output)
                for t in admin {
                    report(.finished(t.id, MaintenanceScript.outcome(parsed[t.id], fallbackSeconds: 0)))
                }
            }
        }

        for t in user {
            report(.started([t.id]))
            let start = Date()
            if t.kind != .shell {
                var o = native(t)
                o.seconds = Date().timeIntervalSince(start)
                report(.finished(t.id, o))
                continue
            }
            let out = shell(MaintenanceScript.build([t]))
            let elapsed = Date().timeIntervalSince(start)
            var o = MaintenanceScript.outcome(MaintenanceScript.parse(out)[t.id], fallbackSeconds: elapsed)
            o.seconds = elapsed
            report(.finished(t.id, o))
        }
    }
}

/// Tarefas feitas dentro do app, sem shell e sem privilégio.
enum MaintenanceNative {
    static func run(_ task: MaintenanceTask) -> MaintenanceOutcome {
        switch task.kind {
        case .shell:
            return MaintenanceOutcome(ok: false, message: "Tarefa sem execução nativa.", seconds: 0, output: "")
        case .purgeableInfo:
            return purgeable(volume: URL(fileURLWithPath: "/"))
        case .mailReindex:
            let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mail").path
            return MailReindex.run(mailRoot: root, isMailRunning: MailReindex.isMailRunning,
                                   trash: { FileOps.trash($0) })
        }
    }

    /// Lê o espaço purgável do volume (só leitura).
    static func purgeable(volume: URL) -> MaintenanceOutcome {
        guard let v = try? volume.resourceValues(forKeys: [.volumeAvailableCapacityKey,
                                                            .volumeAvailableCapacityForImportantUsageKey]),
              let plain = v.volumeAvailableCapacity, let important = v.volumeAvailableCapacityForImportantUsage
        else {
            return MaintenanceOutcome(ok: false, message: "Não foi possível ler o espaço do disco.", seconds: 0, output: "")
        }
        let text = purgeableText(free: Int64(plain), freeWithPurgeable: important)
        return MaintenanceOutcome(ok: true, message: "Concluído", seconds: 0, output: text)
    }

    /// Texto do resultado. `free` é o livre de fato; `freeWithPurgeable` conta o que o sistema libera sozinho.
    static func purgeableText(free: Int64, freeWithPurgeable: Int64) -> String {
        let purgeable = max(0, freeWithPurgeable - free)
        var lines = [
            "Livre agora: \(formatBytes(free))",
            "Livre contando o purgável: \(formatBytes(max(free, freeWithPurgeable)))",
            "Purgável: \(purgeable == 0 ? "0 bytes" : formatBytes(purgeable))",
            "",
        ]
        lines.append(purgeable == 0
            ? "O macOS não tem nada purgável no momento."
            : "O macOS apaga esse espaço sozinho quando um app ou uma atualização precisa dele; não é preciso "
              + "(nem recomendado) liberá-lo à mão. Nada foi alterado.")
        return lines.joined(separator: "\n")
    }
}

/// Reindexação do Mail: move os arquivos do índice para a Lixeira.
enum MailReindex {
    static let indexNames = ["Envelope Index", "Envelope Index-shm", "Envelope Index-wal"]

    enum Plan: Equatable {
        /// Arquivos do índice encontrados (caminhos completos).
        case files([String])
        /// A pasta do Mail existe mas não pode ser lida (falta o Acesso Total ao Disco).
        case unreadable
        /// Sem pasta do Mail: o Mail nunca foi usado nesta conta.
        case noMail
        /// A pasta é legível, mas não há índice (o Mail ainda não criou ou já foi limpo).
        case noIndex
    }

    static func isMailRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
    }

    /// Procura `Envelope Index*` em `<mailRoot>/V*/MailData`. Só lê.
    static func plan(mailRoot: String) -> Plan {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: mailRoot, isDirectory: &isDir), isDir.boolValue else { return .noMail }
        guard let versions = try? fm.contentsOfDirectory(atPath: mailRoot) else { return .unreadable }
        var found: [String] = []
        for v in versions.sorted() where v.hasPrefix("V") && v.dropFirst().allSatisfy(\.isNumber) && v.count > 1 {
            let data = mailRoot + "/" + v + "/MailData"
            for name in indexNames {
                let path = data + "/" + name
                if fm.fileExists(atPath: path) { found.append(path) }
            }
        }
        return found.isEmpty ? .noIndex : .files(found)
    }

    static func run(mailRoot: String, isMailRunning: () -> Bool,
                    trash: ([String]) -> FileOps.TrashResult) -> MaintenanceOutcome {
        func fail(_ m: String) -> MaintenanceOutcome { MaintenanceOutcome(ok: false, message: m, seconds: 0, output: "") }
        if isMailRunning() {
            return fail("O Mail está aberto. Feche o Mail (\u{2318}Q) e rode a tarefa de novo.")
        }
        switch plan(mailRoot: mailRoot) {
        case .noMail:
            return fail("Não há pasta do Mail nesta conta; nada a reindexar.")
        case .unreadable:
            return fail("O macOS não deixa o FileDiet ler a pasta do Mail. Dê o Acesso Total ao Disco ao FileDiet "
                        + "em Ajustes do Sistema > Privacidade e Segurança, reabra o app e tente de novo.")
        case .noIndex:
            return fail("Não encontrei o índice do Mail; ele já deve ter sido limpo ou ainda não foi criado.")
        case .files(let paths):
            let r = trash(paths)
            return outcome(paths: paths, result: r)
        }
    }

    /// Monta o resultado a partir do que a Lixeira devolveu.
    static func outcome(paths: [String], result r: FileOps.TrashResult) -> MaintenanceOutcome {
        var out = r.moved.map { "Movido para a Lixeira: " + $0 }
        out += r.failed.map { "Falhou: \($0.path) (\($0.reason))" }
        let text = out.joined(separator: "\n")
        if r.failed.isEmpty {
            let n = r.moved.count
            return MaintenanceOutcome(
                ok: true,
                message: "\(n) \(n == 1 ? "arquivo do índice movido" : "arquivos do índice movidos") para a Lixeira. "
                    + "Abra o Mail para ele refazer o índice.",
                seconds: 0, output: text)
        }
        let first = r.failed[0]
        return MaintenanceOutcome(ok: false, message: "Não consegui mover \((first.path as NSString).lastPathComponent): "
                                  + first.reason, seconds: 0, output: text)
    }
}

/// Leituras do sistema, todas só leitura.
enum MaintenanceSystem {
    struct Memory: Sendable, Equatable {
        var total: Int64
        var free: Int64
        var used: Int64
        var compressed: Int64
        var inactive: Int64
    }

    struct Summary: Sendable {
        var memory: Memory?
        var disk: (total: Int64, free: Int64)?
        var bootDate: Date?
        var snapshots: Int?
    }

    /// Memória pelo host_statistics64, com as mesmas contas do Monitor de Atividade (aproximadas).
    static func memory() -> Memory? {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }
        let page = Int64(pageSize)
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        let free = Int64(stats.free_count) &+ Int64(stats.speculative_count)
        let app = max(0, Int64(stats.internal_page_count) - Int64(stats.purgeable_count))
        let used = app + Int64(stats.wire_count) + Int64(stats.compressor_page_count)
        return Memory(total: total, free: free * page, used: min(total, used * page),
                      compressed: Int64(stats.compressor_page_count) * page,
                      inactive: Int64(stats.inactive_count) * page)
    }

    /// Momento em que o Mac foi ligado (kern.boottime).
    static func bootDate() -> Date? {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0, tv.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec) + TimeInterval(tv.tv_usec) / 1_000_000)
    }

    /// Quantos snapshots locais o volume de inicialização tem.
    static func snapshotCount() -> Int? {
        let out = run("/usr/bin/tmutil", ["listlocalsnapshots", "/"])
        guard out.status == 0 else { return nil }
        return countSnapshots(out.output)
    }

    static func countSnapshots(_ text: String) -> Int {
        text.split(separator: "\n").filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("com.apple.") }.count
    }

    static func summary() -> Summary {
        Summary(memory: memory(), disk: DiskUsage.disk(), bootDate: bootDate(), snapshots: snapshotCount())
    }

    /// Roda um executável e devolve a saída (stdout e stderr juntos). Bloqueia.
    static func run(_ exe: String, _ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    static func runShell(_ script: String) -> String {
        run("/bin/sh", ["-c", script]).output
    }
}
