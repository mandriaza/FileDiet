import Foundation

// Extensões e plug-ins instalados no Mac: lógica sem interface.

enum ExtensionKind: String, CaseIterable, Sendable, Identifiable {
    case safari, browser, internetPlugin, preferencePane, quickLook, screenSaver, spotlight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safari: "Extensões do Safari"
        case .browser: "Extensões de navegadores"
        case .internetPlugin: "Plug-ins de internet"
        case .preferencePane: "Painéis de preferências"
        case .quickLook: "Plug-ins do Quick Look"
        case .screenSaver: "Protetores de tela"
        case .spotlight: "Importadores do Spotlight"
        }
    }

    var shortTitle: String {
        switch self {
        case .safari: "Safari"
        case .browser: "Navegadores"
        case .internetPlugin: "Internet"
        case .preferencePane: "Preferências"
        case .quickLook: "Quick Look"
        case .screenSaver: "Protetor de tela"
        case .spotlight: "Spotlight"
        }
    }

    var symbol: String {
        switch self {
        case .safari: "safari"
        case .browser: "globe"
        case .internetPlugin: "network"
        case .preferencePane: "gearshape"
        case .quickLook: "eye"
        case .screenSaver: "sparkles.tv"
        case .spotlight: "magnifyingglass"
        }
    }
}

struct ExtensionItem: Identifiable, Sendable, Hashable {
    var id: String { kind.rawValue + "|" + path }
    let kind: ExtensionKind
    let name: String
    let version: String?
    /// App, navegador ou fabricante a que pertence.
    let owner: String
    /// Detalhe extra (perfil do navegador, bundle id).
    let detail: String?
    let path: String
    /// Id do app do navegador, para avisar quando está aberto.
    let browserBundleID: String?
    /// Se pode ir para a Lixeira daqui. Falso para itens de /Library e extensões embutidas em apps.
    let removable: Bool
    /// Por que não pode ser removido (mostrado na linha).
    let note: String?
    var size: Int64 = 0
}

// MARK: - manifest.json

enum ManifestParser {
    struct Info: Equatable, Sendable {
        var name: String?
        var version: String?
    }

    /// Lê `manifest.json` de uma pasta de versão de extensão (a que contém manifest.json e _locales).
    /// Resolve nomes `__MSG_chave__` pelos arquivos de `_locales`, tentando primeiro `locales` (em ordem),
    /// depois o `default_locale` e por fim qualquer idioma disponível.
    static func parse(versionDir: String, locales: [String] = ["pt_BR", "pt_PT", "pt", "en_US", "en"]) -> Info? {
        let manifestPath = (versionDir as NSString).appendingPathComponent("manifest.json")
        guard var data = FileManager.default.contents(atPath: manifestPath) else { return nil }
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { data = data.dropFirst(3) }
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let version = (json["version_name"] as? String).flatMap(nonEmpty) ?? (json["version"] as? String)
        let defaultLocale = json["default_locale"] as? String

        var chosen: String?
        for key in ["name", "short_name"] {
            if let raw = json[key] as? String, let value = resolve(raw, versionDir: versionDir,
                                                                    locales: locales, defaultLocale: defaultLocale) {
                chosen = value
                break
            }
        }
        return Info(name: chosen, version: version)
    }

    private static func nonEmpty(_ s: String) -> String? { s.trimmingCharacters(in: .whitespaces).isEmpty ? nil : s }

    /// Texto final de um campo. Sem `__MSG_…__` devolve o próprio texto; se não achar a chave, nil.
    static func resolve(_ raw: String, versionDir: String, locales: [String], defaultLocale: String?) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("__MSG_"), text.hasSuffix("__"), text.count > 8 else { return nonEmpty(text) }
        let key = String(text.dropFirst(6).dropLast(2)).lowercased()

        let localesDir = (versionDir as NSString).appendingPathComponent("_locales")
        guard let available = try? FileManager.default.contentsOfDirectory(atPath: localesDir) else { return nil }
        func norm(_ s: String) -> String { s.replacingOccurrences(of: "-", with: "_").lowercased() }
        let byNorm = Dictionary(available.map { (norm($0), $0) }, uniquingKeysWith: { a, _ in a })

        var order: [String] = []
        for l in locales + [defaultLocale].compactMap({ $0 }) {
            if let real = byNorm[norm(l)], !order.contains(real) { order.append(real) }
        }
        // Mesma língua, outra região (ex.: "pt" pedido, só existe "pt_BR").
        for l in locales {
            let lang = norm(l).split(separator: "_").first.map(String.init) ?? norm(l)
            for a in available.sorted() where norm(a).hasPrefix(lang) && !order.contains(a) { order.append(a) }
        }
        for a in available.sorted() where !order.contains(a) { order.append(a) }

        for loc in order {
            let file = (localesDir as NSString).appendingPathComponent(loc + "/messages.json")
            guard var d = FileManager.default.contents(atPath: file) else { continue }
            if d.starts(with: [0xEF, 0xBB, 0xBF]) { d = d.dropFirst(3) }
            guard let dict = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { continue }
            // As chaves não diferenciam maiúsculas de minúsculas.
            for (k, v) in dict where k.lowercased() == key {
                if let m = (v as? [String: Any])?["message"] as? String, let ok = nonEmpty(m) { return ok }
            }
        }
        return nil
    }
}

// MARK: - Varredura

struct ExtensionRoots: Sendable {
    var home: String
    var systemLibrary: String
    var appDirs: [String]

    static var standard: ExtensionRoots {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ExtensionRoots(home: home, systemLibrary: "/Library", appDirs: ["/Applications", home + "/Applications"])
    }
}

enum ExtensionScanner {
    struct Browser: Sendable {
        let name: String
        /// Pasta dentro de Application Support.
        let support: String
        let bundleID: String
    }

    static let browsers: [Browser] = [
        Browser(name: "Google Chrome", support: "Google/Chrome", bundleID: "com.google.Chrome"),
        Browser(name: "Brave", support: "BraveSoftware/Brave-Browser", bundleID: "com.brave.Browser"),
        Browser(name: "Microsoft Edge", support: "Microsoft Edge", bundleID: "com.microsoft.edgemac"),
        Browser(name: "Arc", support: "Arc/User Data", bundleID: "company.thebrowser.Browser"),
        Browser(name: "Chromium", support: "Chromium", bundleID: "org.chromium.Chromium"),
        Browser(name: "Vivaldi", support: "Vivaldi", bundleID: "com.vivaldi.Vivaldi"),
    ]

    static let safariID = "com.apple.Safari"

    private static let pluginDirs: [(sub: String, kind: ExtensionKind, exts: [String])] = [
        ("Internet Plug-Ins", .internetPlugin, ["plugin", "webplugin"]),
        ("PreferencePanes", .preferencePane, ["prefpane"]),
        ("QuickLook", .quickLook, ["qlgenerator"]),
        ("Screen Savers", .screenSaver, ["saver"]),
        ("Spotlight", .spotlight, ["mdimporter"]),
    ]

    /// Lista tudo. Calcula tamanho de cada item. Pode rodar fora da main actor.
    static func scan(roots: ExtensionRoots = .standard, locales: [String] = preferredLocales()) -> [ExtensionItem] {
        let apps = installedApps(roots.appDirs)
        var out: [ExtensionItem] = []
        out += safariExtensions(apps: apps)
        out += browserExtensions(home: roots.home, locales: locales)
        out += plugins(roots: roots, apps: apps)
        for i in out.indices where out[i].size == 0 { out[i].size = DiskUsage.size(of: out[i].path).bytes }
        return out.sorted {
            ($0.kind.rawValue, $0.name.lowercased()) < ($1.kind.rawValue, $1.name.lowercased())
        }
    }

    static func preferredLocales() -> [String] {
        var l = Locale.preferredLanguages.map { $0.replacingOccurrences(of: "-", with: "_") }
        l += ["pt_BR", "pt", "en_US", "en"]
        var seen = Set<String>()
        return l.filter { seen.insert($0).inserted }
    }

    // MARK: Apps

    struct AppRef: Sendable {
        let path: String
        let name: String
        let bundleID: String
    }

    static func installedApps(_ dirs: [String]) -> [AppRef] {
        let fm = FileManager.default
        var out: [AppRef] = []
        var seen = Set<String>()
        func add(_ path: String) {
            guard seen.insert(path).inserted,
                  let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist") as? [String: Any] else { return }
            let file = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            let name = (info["CFBundleDisplayName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? file
            out.append(AppRef(path: path, name: name, bundleID: info["CFBundleIdentifier"] as? String ?? ""))
        }
        for dir in dirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where !item.hasPrefix(".") {
                let full = (dir as NSString).appendingPathComponent(item)
                if item.hasSuffix(".app") { add(full); continue }
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue,
                      let inner = try? fm.contentsOfDirectory(atPath: full) else { continue }
                for sub in inner where sub.hasSuffix(".app") && !sub.hasPrefix(".") {
                    add((full as NSString).appendingPathComponent(sub))
                }
            }
        }
        return out
    }

    // MARK: Safari

    static func safariExtensions(apps: [AppRef]) -> [ExtensionItem] {
        let fm = FileManager.default
        var out: [ExtensionItem] = []
        for app in apps {
            let dir = app.path + "/Contents/PlugIns"
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".appex") {
                let full = (dir as NSString).appendingPathComponent(item)
                guard let info = NSDictionary(contentsOfFile: full + "/Contents/Info.plist") as? [String: Any],
                      let ext = info["NSExtension"] as? [String: Any],
                      let point = ext["NSExtensionPointIdentifier"] as? String,
                      point.hasPrefix("com.apple.Safari.") else { continue }
                let file = ((item as NSString).deletingPathExtension)
                let name = (info["CFBundleDisplayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? (info["CFBundleName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? file
                let version = info["CFBundleShortVersionString"] as? String
                out.append(ExtensionItem(kind: .safari, name: name, version: version, owner: app.name,
                                         detail: info["CFBundleIdentifier"] as? String, path: full,
                                         browserBundleID: safariID, removable: false,
                                         note: "Faz parte do app \(app.name): para remover, desinstale o app."))
            }
        }
        return out
    }

    // MARK: Navegadores

    static func browserExtensions(home: String, locales: [String]) -> [ExtensionItem] {
        let fm = FileManager.default
        var out: [ExtensionItem] = []
        for b in browsers {
            let root = home + "/Library/Application Support/" + b.support
            guard let profiles = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for profile in profiles.sorted() where !profile.hasPrefix(".") {
                let extDir = root + "/" + profile + "/Extensions"
                guard let ids = try? fm.contentsOfDirectory(atPath: extDir) else { continue }
                for id in ids where looksLikeExtensionID(id) {
                    let idDir = extDir + "/" + id
                    guard let versions = try? fm.contentsOfDirectory(atPath: idDir) else { continue }
                    let newest = versions.filter { !$0.hasPrefix(".") }
                        .max { $0.compare($1, options: .numeric) == .orderedAscending }
                    let info = newest.flatMap { ManifestParser.parse(versionDir: idDir + "/" + $0, locales: locales) }
                    out.append(ExtensionItem(kind: .browser, name: info?.name ?? id, version: info?.version ?? newest,
                                             owner: b.name, detail: "Perfil \(profile) · \(id)", path: idDir,
                                             browserBundleID: b.bundleID, removable: true, note: nil))
                }
            }
        }
        return out
    }

    /// Ids de extensões do Chromium têm 32 letras de "a" a "p".
    static func looksLikeExtensionID(_ s: String) -> Bool {
        s.count == 32 && s.allSatisfy { ("a"..."p").contains($0) }
    }

    // MARK: Plug-ins

    static func plugins(roots: ExtensionRoots, apps: [AppRef]) -> [ExtensionItem] {
        let fm = FileManager.default
        var out: [ExtensionItem] = []
        let userLib = roots.home + "/Library"
        for (sub, kind, exts) in pluginDirs {
            for (base, user) in [(userLib, true), (roots.systemLibrary, false)] {
                let dir = base + "/" + sub
                guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
                for item in items where !item.hasPrefix(".") && exts.contains((item as NSString).pathExtension.lowercased()) {
                    let full = (dir as NSString).appendingPathComponent(item)
                    let info = NSDictionary(contentsOfFile: full + "/Contents/Info.plist") as? [String: Any]
                    let id = info?["CFBundleIdentifier"] as? String
                    let file = (item as NSString).deletingPathExtension
                    let name = (info?["CFBundleName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? file
                    let version = info?["CFBundleShortVersionString"] as? String
                    let owner = ownerName(forBundleID: id, apps: apps)
                    let isApple = id?.lowercased().hasPrefix("com.apple.") ?? false
                    let removable = user && !isApple
                    let note: String? = removable ? nil
                        : (isApple ? "Item da Apple, parte do sistema." : "Instalado para todos os usuários, em /Library: só informativo.")
                    out.append(ExtensionItem(kind: kind, name: name, version: version,
                                             owner: owner ?? (isApple ? "Apple" : "Não identificado"),
                                             detail: id, path: full, browserBundleID: nil, removable: removable,
                                             note: note))
                }
            }
        }
        return out
    }

    /// App cujo bundle id é igual ao do plug-in ou prefixo dele (com.empresa.app → com.empresa.app.plugin).
    static func ownerName(forBundleID id: String?, apps: [AppRef]) -> String? {
        guard let id = id?.lowercased(), !id.isEmpty else { return nil }
        return apps.filter { !$0.bundleID.isEmpty && (id == $0.bundleID.lowercased() || id.hasPrefix($0.bundleID.lowercased() + ".")) }
            .max { $0.bundleID.count < $1.bundleID.count }?.name
    }
}
