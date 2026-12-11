import CoreServices
import Foundation
import Security

// Lógica do Desinstalador sem interface: encontrar apps, sobras e sobras órfãs, e remover.
// Tudo aqui pode rodar fora da main actor.

/// Pastas-base usadas na varredura. Ficam configuráveis para permitir testar com pastas de mentira.
struct UninstallerPaths: Sendable {
    var appDirs: [String]
    var library: String

    static var standard: UninstallerPaths {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return UninstallerPaths(appDirs: ["/Applications", home + "/Applications"], library: home + "/Library")
    }
}

/// Um app instalado.
struct UninstallerApp: Identifiable, Sendable, Hashable {
    var id: String { path }
    let path: String
    let name: String
    let bundleID: String
    let version: String
    let lastUsed: Date?
    let fromAppStore: Bool
    let ownedByRoot: Bool
    /// Bundle ids de extensões e ajudantes embutidos no app.
    let embeddedIDs: [String]
    /// Nomes pelos quais o app pode ter criado pastas (nome exibido, nome do pacote, nome do arquivo).
    let names: [String]
    var size: Int64?
    var sizePartial = false

    /// Motivo pelo qual o app não pode ser desinstalado aqui (nil = pode).
    var protectionReason: String? {
        let id = bundleID.lowercased()
        if id.hasPrefix("com.apple.") { return "App da Apple, parte do sistema." }
        if UninstallerScanner.selfIDs.contains(id) { return "É o próprio FileDiet." }
        if bundleID.isEmpty { return "Sem identificador de pacote; não dá para localizar sobras com segurança." }
        return nil
    }

    var allIDs: [String] { [bundleID] + embeddedIDs }
}

/// Um arquivo ou pasta deixado por um app em ~/Library.
struct UninstallerLeftover: Identifiable, Sendable, Hashable {
    var id: String { path }
    let path: String
    /// Onde está (ex.: "Caches", "Preferences").
    let kind: String
    let safety: Safety
    /// Se começa marcada para remoção.
    let checkedByDefault: Bool
    /// Por que foi associada ao app.
    let reason: String
    var size: Int64 = 0

    var name: String { (path as NSString).lastPathComponent }
}

/// Resultado de uma remoção.
struct UninstallerOutcome: Sendable {
    var title: String
    var freed: Int64 = 0
    var movedCount = 0
    var failures: [(name: String, reason: String)] = []
    var hint: String?
    /// O pacote do app foi para a Lixeira.
    var appRemoved = false
    /// Caminhos originais de tudo o que foi para a Lixeira (alimenta o histórico).
    var movedPaths: [String] = []
}

enum UninstallerScanner {
    static let selfIDs: Set<String> = {
        var s: Set<String> = ["br.local.filediet"]
        if let id = Bundle.main.bundleIdentifier { s.insert(id.lowercased()) }
        return s
    }()

    /// Pastas com nomes de fabricantes que vários apps dividem (avisadas como tal na lista).
    static let sharedVendorNames: Set<String> = [
        "google", "microsoft", "adobe", "apple", "mozilla", "jetbrains", "oracle", "autodesk",
        "steam", "valve", "electron", "crashreporter", "logs", "caches", "cache", "data", "temp", "tmp",
    ]

    // MARK: - Apps

    /// Lista os .app das pastas de aplicativos (e de subpastas um nível abaixo). Não calcula tamanho.
    static func listApps(paths: UninstallerPaths) -> [UninstallerApp] {
        let fm = FileManager.default
        var seen = Set<String>()
        var result: [UninstallerApp] = []

        func consider(_ path: String) {
            let resolved = (path as NSString).resolvingSymlinksInPath
            if resolved.hasPrefix("/System/") || !seen.insert(resolved).inserted { return }
            if let app = readApp(at: path) { result.append(app) }
        }

        for dir in paths.appDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where !item.hasPrefix(".") {
                let full = (dir as NSString).appendingPathComponent(item)
                if item.hasSuffix(".app") {
                    consider(full)
                    continue
                }
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue,
                      let inner = try? fm.contentsOfDirectory(atPath: full) else { continue }
                for sub in inner where sub.hasSuffix(".app") && !sub.hasPrefix(".") {
                    consider((full as NSString).appendingPathComponent(sub))
                }
            }
        }
        return result
    }

    private static func infoPlist(_ bundlePath: String) -> [String: Any]? {
        let p = (bundlePath as NSString).appendingPathComponent("Contents/Info.plist")
        return NSDictionary(contentsOfFile: p) as? [String: Any]
    }

    static func readApp(at path: String) -> UninstallerApp? {
        let fm = FileManager.default
        guard let info = infoPlist(path) else { return nil }
        let fileName = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        let bundleID = info["CFBundleIdentifier"] as? String ?? ""
        let display = (info["CFBundleDisplayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let bundleName = (info["CFBundleName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let short = info["CFBundleShortVersionString"] as? String
        let build = info["CFBundleVersion"] as? String
        let version = short ?? build ?? "—"

        var names: [String] = []
        for n in [display, bundleName, fileName].compactMap({ $0 }) where !names.contains(n) { names.append(n) }

        let receipt = (path as NSString).appendingPathComponent("Contents/_MASReceipt")
        let owner = (try? fm.attributesOfItem(atPath: path))?[.ownerAccountID] as? NSNumber

        return UninstallerApp(path: path, name: display ?? fileName, bundleID: bundleID, version: version,
                              lastUsed: lastUsedDate(path), fromAppStore: fm.fileExists(atPath: receipt),
                              ownedByRoot: owner?.intValue == 0, embeddedIDs: embeddedIDs(path), names: names)
    }

    static func lastUsedDate(_ path: String) -> Date? {
        guard let item = MDItemCreate(kCFAllocatorDefault, path as CFString) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    /// Bundle ids de extensões, ajudantes e serviços dentro do app.
    static func embeddedIDs(_ appPath: String) -> [String] {
        let fm = FileManager.default
        let places = ["Contents/PlugIns", "Contents/Library/LoginItems", "Contents/Library/LaunchServices",
                      "Contents/Library/SystemExtensions", "Contents/XPCServices", "Contents/Helpers",
                      "Contents/Frameworks"]
        var ids: [String] = []
        for place in places {
            let dir = (appPath as NSString).appendingPathComponent(place)
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items {
                let ext = (item as NSString).pathExtension
                guard ["app", "appex", "xpc", "systemextension"].contains(ext) else { continue }
                let full = (dir as NSString).appendingPathComponent(item)
                if let id = infoPlist(full)?["CFBundleIdentifier"] as? String, !id.isEmpty, !ids.contains(id) {
                    ids.append(id)
                }
            }
        }
        return ids
    }

    /// Team id e grupos de apps declarados na assinatura do app.
    static func signingInfo(_ appPath: String) -> (team: String?, groups: [String]) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: appPath) as CFURL, [], &code) == errSecSuccess,
              let code else { return (nil, []) }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
            == errSecSuccess, let dict = info as? [String: Any] else { return (nil, []) }
        let team = dict[kSecCodeInfoTeamIdentifier as String] as? String
        let ents = dict[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        let groups = ents?["com.apple.security.application-groups"] as? [String] ?? []
        return (team, groups)
    }

    // MARK: - Sobras

    /// Procura sobras do app em ~/Library. Casa só por bundle id exato (do app ou de extensões dele)
    /// ou pelo nome exato do app. Calcula o tamanho de cada item.
    static func leftovers(for app: UninstallerApp, paths: UninstallerPaths) -> [UninstallerLeftover] {
        let fm = FileManager.default
        let lib = paths.library
        let libStd = (lib as NSString).standardizingPath
        // Só contam como do app os ids de componentes que levam o bundle id dele no nome
        // (com.empresa.app.ajudante). Componentes de terceiros embutidos (ex.: com.github.Electron.helper,
        // org.sparkle-project.*) são usados por muitos apps: viram sugestão desmarcada.
        let main = app.bundleID.lowercased()
        let all = Set(app.allIDs.map { $0.lowercased() }).subtracting([""])
        let ids = all.filter { $0 == main || $0.hasPrefix(main + ".") || $0.hasPrefix(main + "-") }
        let foreignIDs = all.subtracting(ids)
        let names = Set(app.names.map { $0.lowercased() }.filter { $0.count >= 3 })
        let signing = signingInfo(app.path)
        var found: [String: UninstallerLeftover] = [:]

        func add(_ path: String, _ kind: String, _ safety: Safety, checked: Bool = true, _ reason: String) {
            let std = (path as NSString).standardizingPath
            guard std.hasPrefix(libStd + "/"), found[std] == nil, !FileOps.isProtected(std) else { return }
            found[std] = UninstallerLeftover(path: std, kind: kind, safety: safety,
                                             checkedByDefault: checked, reason: reason)
        }

        func list(_ sub: String) -> [String] {
            (try? fm.contentsOfDirectory(atPath: (lib as NSString).appendingPathComponent(sub))) ?? []
        }

        func scan(_ sub: String, byName: Bool, suffixes: [String] = [""]) {
            let dir = (lib as NSString).appendingPathComponent(sub)
            for item in list(sub) {
                let low = item.lowercased()
                for suffix in suffixes {
                    guard suffix.isEmpty || low.hasSuffix(suffix) else { continue }
                    let base = String(low.dropLast(suffix.count))
                    if ids.contains(base) {
                        add((dir as NSString).appendingPathComponent(item), sub, .safe, "bundle id")
                    } else if foreignIDs.contains(base) {
                        add((dir as NSString).appendingPathComponent(item), sub, .careful, checked: false,
                            "componente embutido, pode ser de outro app")
                    } else if byName, suffix.isEmpty, names.contains(base) {
                        // Nome igual não prova que a pasta é deste app (outro app pode ter o mesmo nome):
                        // aparece como sugestão, desmarcada.
                        add((dir as NSString).appendingPathComponent(item), sub, .careful, checked: false,
                            sharedVendorNames.contains(base) ? "pasta de fabricante, pode ser de outros apps"
                                                             : "nome do app")
                    }
                }
            }
        }

        scan("Application Support", byName: true)
        scan("Caches", byName: true)
        scan("Logs", byName: true)
        scan("Preferences", byName: false, suffixes: [".plist"])
        scan("Containers", byName: false)
        scan("Saved Application State", byName: false, suffixes: [".savedstate"])
        scan("HTTPStorages", byName: false, suffixes: ["", ".binarycookies"])
        scan("WebKit", byName: false)
        scan("Cookies", byName: false, suffixes: [".binarycookies"])
        scan("Application Scripts", byName: false)

        // Preferences/ByHost: <bundle id>.<UUID>.plist
        let byHost = (lib as NSString).appendingPathComponent("Preferences/ByHost")
        for item in list("Preferences/ByHost") {
            let low = item.lowercased()
            guard low.hasSuffix(".plist") else { continue }
            let stem = String(low.dropLast(6))
            for id in ids where stem.hasPrefix(id + ".") && !stem.dropFirst(id.count + 1).contains(".") {
                add((byHost as NSString).appendingPathComponent(item), "Preferences", .safe, "bundle id")
            }
        }

        // Group Containers: grupos declarados na assinatura, ou "<team id>.<bundle id>".
        let groupNames = Set(signing.groups.map { $0.lowercased() })
        var teamGroups = Set<String>()
        if let team = signing.team?.lowercased() { for id in ids { teamGroups.insert(team + "." + id) } }
        let gdir = (lib as NSString).appendingPathComponent("Group Containers")
        for item in list("Group Containers") {
            let low = item.lowercased()
            let full = (gdir as NSString).appendingPathComponent(item)
            if teamGroups.contains(low) || ids.contains(low) {
                add(full, "Group Containers", .safe, "bundle id")
            } else if groupNames.contains(low), !low.hasPrefix("com.apple.") {
                // Grupo pode ser dividido com outros apps do mesmo fabricante: só marca se tiver o bundle id.
                let own = ids.contains { low.hasSuffix("." + $0) || low == "group." + $0 }
                add(full, "Group Containers", own ? .safe : .careful, checked: own,
                    own ? "grupo do app" : "grupo possivelmente compartilhado")
            }
        }
        // Preferências de grupos.
        let pdir = (lib as NSString).appendingPathComponent("Preferences")
        for item in list("Preferences") {
            let low = item.lowercased()
            guard low.hasSuffix(".plist") else { continue }
            let stem = String(low.dropLast(6))
            if teamGroups.contains(stem) {
                add((pdir as NSString).appendingPathComponent(item), "Preferences", .safe, "grupo do app")
            }
        }

        // LaunchAgents: <bundle id>.plist, <bundle id>.<algo>.plist ou que execute algo de dentro do app.
        let adir = (lib as NSString).appendingPathComponent("LaunchAgents")
        let appPrefix = (app.path as NSString).standardizingPath + "/"
        for item in list("LaunchAgents") {
            let low = item.lowercased()
            guard low.hasSuffix(".plist") else { continue }
            let full = (adir as NSString).appendingPathComponent(item)
            let stem = String(low.dropLast(6))
            if ids.contains(stem) || ids.contains(where: { stem.hasPrefix($0 + ".") && $0.split(separator: ".").count >= 3 }) {
                add(full, "LaunchAgents", .safe, "bundle id")
                continue
            }
            if let plist = NSDictionary(contentsOfFile: full) as? [String: Any] {
                var programs: [String] = []
                if let p = plist["Program"] as? String { programs.append(p) }
                if let a = (plist["ProgramArguments"] as? [String])?.first { programs.append(a) }
                if let bid = plist["AssociatedBundleIdentifiers"] as? [String],
                   bid.contains(where: { ids.contains($0.lowercased()) }) {
                    add(full, "LaunchAgents", .safe, "bundle id")
                } else if programs.contains(where: { ($0 as NSString).standardizingPath.hasPrefix(appPrefix) }) {
                    add(full, "LaunchAgents", .safe, "executa o app")
                }
            }
        }

        var items = Array(found.values)
        for i in items.indices { items[i].size = DiskUsage.size(of: items[i].path).bytes }
        return items.sorted { ($0.kind, $0.name.lowercased()) < ($1.kind, $1.name.lowercased()) }
    }

    // MARK: - Sobras órfãs

    /// Se o nome parece um bundle id (com.empresa.app).
    static func looksLikeBundleID(_ s: String) -> Bool {
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 3, parts.allSatisfy({ !$0.isEmpty }) else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return parts.allSatisfy { $0.unicodeScalars.allSatisfy { allowed.contains($0) } }
            && parts[0].unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) }
    }

    /// Pastas em Containers e Application Support com nome de bundle id que não bate com nenhum app
    /// instalado. Quem chama ainda deve descartar ids que o Launch Services conheça.
    static func orphanCandidates(installed: [UninstallerApp], paths: UninstallerPaths) -> [UninstallerLeftover] {
        let fm = FileManager.default
        let known = Set(installed.flatMap(\.allIDs).map { $0.lowercased() })
        var out: [UninstallerLeftover] = []
        for sub in ["Containers", "Application Support"] {
            let dir = (paths.library as NSString).appendingPathComponent(sub)
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where looksLikeBundleID(item) {
                let low = item.lowercased()
                if low.hasPrefix("com.apple.") || low.hasPrefix("group.com.apple.") || selfIDs.contains(low) { continue }
                if known.contains(low) { continue }
                // Conservador: qualquer parentesco com um id instalado (ex.: com.empresa.app e com.empresa.app.helper).
                if known.contains(where: { $0.hasPrefix(low + ".") || low.hasPrefix($0 + ".") }) { continue }
                let full = (dir as NSString).appendingPathComponent(item)
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue else { continue }
                var o = UninstallerLeftover(path: full, kind: sub, safety: .careful, checkedByDefault: false,
                                            reason: "nenhum app instalado com este id")
                o.size = DiskUsage.size(of: full).bytes
                out.append(o)
            }
        }
        return out.sorted { $0.size > $1.size }
    }

    // MARK: - Remoção

    /// Move o app (se houver) e as sobras para a Lixeira. Se o app falhar, as sobras ficam intactas.
    static func remove(appPath: String?, appOwnedByRoot: Bool, leftovers: [String], title: String) -> UninstallerOutcome {
        var outcome = UninstallerOutcome(title: title)
        let name = { (p: String) in (p as NSString).lastPathComponent }

        if let appPath {
            let r = FileOps.trash([appPath])
            outcome.freed += r.freed
            outcome.movedCount += r.moved.count
            outcome.movedPaths += r.moved
            if r.moved.isEmpty {
                for f in r.failed { outcome.failures.append((name(f.path), f.reason)) }
                outcome.hint = appOwnedByRoot
                    ? "Este app pertence ao administrador do sistema (root) e o FileDiet não pede senha. "
                        + "Arraste-o para a Lixeira pelo Finder e depois use “Remover só as sobras”."
                    : "O macOS bloqueou a remoção. Verifique em Ajustes do Sistema › Privacidade e Segurança › "
                        + "Gerenciamento de Apps se o FileDiet tem permissão, ou apague o app pelo Finder."
                outcome.title = "Não foi possível desinstalar"
                return outcome
            }
            outcome.appRemoved = true
        }

        let r = FileOps.trash(leftovers)
        outcome.freed += r.freed
        outcome.movedCount += r.moved.count
        outcome.movedPaths += r.moved
        for f in r.failed { outcome.failures.append((name(f.path), f.reason)) }
        if !r.failed.isEmpty, outcome.hint == nil {
            outcome.hint = "Algumas pastas (como as de Containers) podem exigir Acesso Total ao Disco para o FileDiet."
        }
        return outcome
    }
}
