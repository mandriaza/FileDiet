import AppKit
import SwiftUI

// Base comum a todos os módulos. Mudanças aqui afetam o app inteiro.

/// Módulos da barra lateral.
enum Module: String, CaseIterable, Identifiable, Sendable {
    case smartScan, cleanup, uninstaller, largeFiles, duplicates, diskMap, startup, maintenance, privacy, security, appUpdates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartScan: "Escaneamento rápido"
        case .cleanup: "Limpeza do sistema"
        case .uninstaller: "Desinstalador"
        case .largeFiles: "Grandes e antigos"
        case .duplicates: "Duplicados"
        case .diskMap: "Mapa do disco"
        case .startup: "Itens de início"
        case .maintenance: "Manutenção"
        case .privacy: "Privacidade"
        case .security: "Segurança"
        case .appUpdates: "Atualizações de apps"
        }
    }

    var symbol: String {
        switch self {
        case .smartScan: "sparkles"
        case .cleanup: "trash.circle"
        case .uninstaller: "xmark.app"
        case .largeFiles: "doc.badge.clock"
        case .duplicates: "doc.on.doc"
        case .diskMap: "chart.pie"
        case .startup: "power"
        case .maintenance: "wrench.and.screwdriver"
        case .privacy: "hand.raised"
        case .security: "lock.shield"
        case .appUpdates: "arrow.triangle.2.circlepath"
        }
    }
}

/// Quão seguro é apagar algo.
enum Safety: Int, Sendable, Comparable {
    case safe, careful, keep

    static func < (a: Safety, b: Safety) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .safe: "Seguro"
        case .careful: "Cuidado"
        case .keep: "Não mexer"
        }
    }

    var color: Color {
        switch self {
        case .safe: Theme.green
        case .careful: .orange
        case .keep: .gray
        }
    }
}

/// Cores do app (mesmas do ícone).
enum Theme {
    static let green = Color(red: 0x34 / 255, green: 0xC7 / 255, blue: 0x7B / 255)
    static let teal = Color(red: 0x3F / 255, green: 0xA7 / 255, blue: 0xA0 / 255)
    static let slate = Color(red: 0x5A / 255, green: 0x60 / 255, blue: 0x72 / 255)
    /// Fundo e painéis acompanham a aparência do sistema (HIG › Dark Mode: nada de aparência própria do app).
    static let background = adaptive(light: (0xF3, 0xF4, 0xF6), dark: (0x1B, 0x1E, 0x26))
    static let panel = adaptive(light: (0xFF, 0xFF, 0xFF), dark: (0x24, 0x28, 0x33))

    private static func adaptive(light: (Int, Int, Int), dark: (Int, Int, Int)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255, blue: CGFloat(c.2) / 255, alpha: 1)
        })
    }
    static let gradient = LinearGradient(colors: [teal, green], startPoint: .topLeading, endPoint: .bottomTrailing)
}

func formatBytes(_ b: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
}

enum DiskUsage {
    private static let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]

    private final class Flag: @unchecked Sendable { var value = false }

    /// Espaço realmente ocupado em disco por uma pasta (ou arquivo), quantos arquivos ela tem e se
    /// alguma parte não pôde ser lida. Não segue links simbólicos. Pode ser chamada de qualquer thread.
    static func size(of path: String, excluding: Set<String> = []) -> (bytes: Int64, files: Int, partial: Bool) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return (0, 0, false) }
        // Link simbólico: conta só o próprio link (é só ele que vai para a Lixeira), nunca o destino.
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
            isDir = false
        }
        if !isDir.boolValue {
            let v = try? url.resourceValues(forKeys: keys)
            return (Int64(v?.totalFileAllocatedSize ?? 0), 1, false)
        }
        if ProtectedPaths.isBlocked(path) || !fm.isReadableFile(atPath: path) { return (0, 0, true) }

        let denied = Flag()
        guard let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [],
                                    errorHandler: { _, _ in denied.value = true; return true })
        else { return (0, 0, true) }

        var bytes: Int64 = 0
        var files = 0
        for case let item as URL in e {
            if !excluding.isEmpty, excluding.contains(item.path) {
                e.skipDescendants()
                continue
            }
            if ProtectedPaths.isBlocked(item.path) {
                e.skipDescendants()
                denied.value = true
                continue
            }
            guard let v = try? item.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            bytes += Int64(v.totalFileAllocatedSize ?? 0)
            files += 1
        }
        return (bytes, files, denied.value)
    }

    /// Capacidade e espaço livre do disco de inicialização.
    static func disk() -> (total: Int64, free: Int64)? {
        let url = URL(fileURLWithPath: "/")
        guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey,
                                                        .volumeAvailableCapacityForImportantUsageKey]),
              let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return (Int64(total), free)
    }
}

/// Operações que mexem em arquivos. Todo apagamento do app passa por aqui.
enum FileOps {
    struct TrashResult: Sendable {
        var freed: Int64 = 0
        var moved: [String] = []
        var failed: [(path: String, reason: String)] = []
        /// Itens deixados como estavam porque o pedido de senha de administrador foi fechado.
        var canceled: [String] = []
    }

    /// Caminhos que nunca podem ser apagados, nem que algum módulo peça.
    /// Confere o caminho como veio e também com as pastas-pai resolvidas (links simbólicos), sem
    /// diferenciar maiúsculas (o APFS padrão não diferencia).
    static func isProtected(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return true }
        let p = (path as NSString).standardizingPath
        let parent = (p as NSString).deletingLastPathComponent
        let resolved = ((parent as NSString).resolvingSymlinksInPath as NSString)
            .appendingPathComponent((p as NSString).lastPathComponent)
        return isProtectedLexically(p) || isProtectedLexically(resolved)
    }

    private static func canonical(_ path: String) -> String {
        var p = path.lowercased()
        while p.count > 1, p.hasSuffix("/") { p.removeLast() }
        // /var, /tmp e /etc são links para /private/...
        for short in ["/var", "/tmp", "/etc"] where p == short || p.hasPrefix(short + "/") {
            p = "/private" + p
        }
        return p
    }

    private static func isProtectedLexically(_ path: String) -> Bool {
        let p = canonical(path)
        guard p.hasPrefix("/"), !p.contains("/../"), !p.hasSuffix("/..") else { return true }
        let home = canonical(FileManager.default.homeDirectoryForCurrentUser.path)
        let lib = home + "/library"

        let exact: Set<String> = [
            "/", "/system", "/library", "/applications", "/applications/utilities", "/users", "/users/shared",
            "/private", "/private/var", "/private/tmp", "/private/etc", "/private/var/folders", "/usr", "/bin",
            "/sbin", "/opt", "/volumes", "/cores", "/network",
            home, home + "/.trash", home + "/applications", home + "/public", home + "/sites",
            home + "/documents", home + "/desktop", home + "/downloads", home + "/pictures", home + "/movies",
            home + "/music", home + "/.ssh", home + "/.gnupg", home + "/.config",
            lib + "/mobile documents/com~apple~clouddocs",
        ]
        if exact.contains(p) { return true }

        // Sistema e pastas de sistema: nada lá dentro.
        for prefix in ["/system/", "/usr/", "/bin/", "/sbin/", "/library/", "/private/etc/", "/private/var/db/",
                       "/private/var/vm/", "/network/"] where p.hasPrefix(prefix) {
            return true
        }
        // Ancestrais da pasta pessoal.
        if home.hasPrefix(p + "/") { return true }
        // ~/Library e qualquer pasta diretamente dentro dela (Application Support, Preferences, Keychains…).
        if p == lib || (p as NSString).deletingLastPathComponent == lib { return true }
        if p.hasPrefix(lib + "/keychains/") { return true }
        // Pastas pessoais de outros usuários e pontos de montagem.
        let parent = (p as NSString).deletingLastPathComponent
        if parent == "/users" || parent == "/volumes" { return true }
        return false
    }

    /// Move os caminhos para a Lixeira. Nunca apaga de vez. Caminhos protegidos são recusados.
    static func trash(_ paths: [String]) -> TrashResult {
        var r = TrashResult()
        let fm = FileManager.default
        for path in paths {
            if isProtected(path) {
                r.failed.append((path, "caminho protegido"))
                continue
            }
            let size = DiskUsage.size(of: path).bytes
            do {
                try fm.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                r.freed += size
                r.moved.append(path)
            } catch {
                r.failed.append((path, error.localizedDescription))
            }
        }
        return r
    }

    static func revealInFinder(_ paths: [String]) {
        NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
    }

    /// Pergunta antes de apagar. Devolve true se o usuário confirmou.
    @MainActor
    static func confirm(title: String, message: String, button: String = "Mover para a Lixeira") -> Bool {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.alertStyle = .warning
        a.addButton(withTitle: button)
        a.addButton(withTitle: "Cancelar")
        return a.runModal() == .alertFirstButtonReturn
    }
}

// MARK: - Componentes visuais

struct SafetyBadge: View {
    let safety: Safety

    var body: some View {
        Text(safety.label)
            .font(.caption.bold())
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(safety.color.opacity(0.18), in: Capsule())
            .foregroundStyle(safety.color)
    }
}

struct FinderButton: View {
    let paths: [String]

    var body: some View {
        Button { FileOps.revealInFinder(paths) } label: { Image(systemName: "folder") }
            .buttonStyle(.borderless)
            .help("Mostrar no Finder")
    }
}

/// Cabeçalho padrão de cada módulo: ícone, título e subtítulo.
struct ModuleHeader: View {
    let module: Module
    let subtitle: String

    var body: some View {
        HStack(spacing: 18) {
            ModuleIcon(module: module, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(module.title).font(.system(size: 26, weight: .bold, design: .rounded))
                Text(subtitle).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
        }
        .padding(.vertical, 6)
    }
}

/// Botão principal (grande, com o gradiente verde).
struct LegacyPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 10)
            .background(Theme.gradient, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
