import Foundation

/// Varredura e limpeza. Tudo aqui roda fora da main actor.
enum PrivacyScanner {
    private static let dbCompanions = ["-journal", "-wal", "-shm"]
    private static let chromiumCacheDirs = ["Cache", "Code Cache", "GPUCache", "DawnCache", "DawnGraphiteCache",
                                            "DawnWebGPUCache", "Service Worker/CacheStorage",
                                            "Service Worker/ScriptCache"]

    // MARK: Navegadores

    /// Mede um navegador. `appPath` é o app instalado (se houver). Devolve nil se não há app nem dados.
    static func scan(_ b: PrivacyBrowser, home: String, appPath: String?) -> PrivacyBrowserResult? {
        let fm = FileManager.default
        let data = join(home, b.dataDir)
        let cache = join(home, b.cacheDir)
        guard appPath != nil || fm.fileExists(atPath: data) || fm.fileExists(atPath: cache) else { return nil }

        var raw: [(kind: PrivacyKind, profile: String, paths: [String])] = []
        var profiles: [String] = []
        var denied = false

        switch b.engine {
        case .chromium:
            denied = isDenied(data) || isDenied(cache)
            let names = chromiumProfileNames(data)
            for dir in chromiumProfiles(b, data: data, cache: cache) {
                let pData = dir.isEmpty ? data : join(data, dir)
                let pCache = dir.isEmpty ? cache : join(cache, dir)
                let name = names[dir] ?? (dir.isEmpty ? "Perfil principal" : dir)
                profiles.append(name)
                raw.append((.cache, name, existing([pCache] + chromiumCacheDirs.map { join(pData, $0) })))
                raw.append((.history, name, database(join(pData, "History"))))
                raw.append((.cookies, name, database(join(pData, "Cookies"))
                                + database(join(pData, "Network/Cookies"))))
                raw.append((.forms, name, database(join(pData, "Web Data"))))
            }
        case .firefox:
            denied = isDenied(data) || isDenied(cache)
            let dirs = Set(subdirectories(data) + subdirectories(cache)).sorted()
            for dir in dirs {
                let pData = join(data, dir)
                let name = firefoxProfileName(dir)
                profiles.append(name)
                raw.append((.cache, name, existing([join(cache, dir), join(pData, "cache2"),
                                                    join(pData, "startupCache")])))
                // places.sqlite guarda favoritos junto com o histórico: nunca é oferecido.
                raw.append((.cookies, name, database(join(pData, "cookies.sqlite"))))
                raw.append((.forms, name, database(join(pData, "formhistory.sqlite"))))
            }
        case .safari:
            let container = join(home, "Library/Containers/com.apple.Safari/Data/Library")
            let cookiesDir = join(home, "Library/Cookies")
            denied = isDenied(data) || isDenied(cache) || isDenied(container) || isDenied(cookiesDir)
                || isDenied(join(container, "Caches")) || isDenied(join(container, "Cookies"))
            profiles = ["Safari"]
            raw.append((.cache, "Safari", children(of: cache) + children(of: join(container, "Caches"))))
            var history = children(of: data).filter { ($0 as NSString).lastPathComponent.hasPrefix("History.db") }
            if history.isEmpty { history = database(join(data, "History.db")) + existing([join(data, "History.db-lock")]) }
            raw.append((.history, "Safari", history))
            raw.append((.cookies, "Safari", existing([join(cookiesDir, "Cookies.binarycookies")])
                            + children(of: join(container, "Cookies"))))
        }

        let items = raw.filter { !$0.paths.isEmpty }.map { r in
            makeItem(owner: b.id, kind: r.kind, profile: r.profile, paths: r.paths)
        }
        return PrivacyBrowserResult(browser: b, appPath: appPath, items: items, profiles: profiles,
                                    needsAccess: denied)
    }

    /// Pastas de perfil Chromium (nomes relativos à pasta de dados; "" = a própria raiz).
    static func chromiumProfiles(_ b: PrivacyBrowser, data: String, cache: String) -> [String] {
        if b.rootProfile { return [""] }
        let fm = FileManager.default
        var found = Set<String>()
        for dir in subdirectories(data) where looksLikeProfile(dir)
            || fm.fileExists(atPath: join(join(data, dir), "Preferences")) {
            found.insert(dir)
        }
        // Sem acesso à pasta de dados, os perfis ainda aparecem pela pasta de cache.
        for dir in subdirectories(cache) where looksLikeProfile(dir) { found.insert(dir) }
        found.remove("System Profile")
        return found.sorted { a, b in
            if a == "Default" || b == "Default" { return a == "Default" }
            return a.localizedStandardCompare(b) == .orderedAscending
        }
    }

    private static func looksLikeProfile(_ dir: String) -> Bool {
        dir == "Default" || dir.hasPrefix("Profile ") || dir == "Guest Profile"
    }

    /// Nomes dados pelo usuário aos perfis, lidos do "Local State".
    static func chromiumProfileNames(_ data: String) -> [String: String] {
        guard let d = FileManager.default.contents(atPath: join(data, "Local State")),
              let json = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let profile = json["profile"] as? [String: Any],
              let cache = profile["info_cache"] as? [String: Any]
        else { return [:] }
        var out: [String: String] = [:]
        for (dir, info) in cache {
            if let name = (info as? [String: Any])?["name"] as? String, !name.isEmpty {
                out[dir] = name == dir ? dir : "\(name) (\(dir))"
            }
        }
        return out
    }

    /// "a1b2c3.default-release" vira "default-release".
    static func firefoxProfileName(_ dir: String) -> String {
        guard let dot = dir.firstIndex(of: "."), dir.index(after: dot) < dir.endIndex else { return dir }
        return String(dir[dir.index(after: dot)...])
    }

    // MARK: Sistema

    static func scanSystem(home: String) -> PrivacySystemResult {
        var r = PrivacySystemResult()
        let sfl = join(home, "Library/Application Support/com.apple.sharedfilelist")
        r.needsAccess = isDenied(sfl)
        let markers = ["RecentDocuments", "RecentApplications", "RecentServers"]
        var recents: [String] = []
        for path in children(of: sfl) {
            let name = (path as NSString).lastPathComponent
            guard markers.contains(where: { name.contains($0) }) else { continue }
            if isSFL(name) {
                recents.append(path)
            } else if isDirectory(path) {
                // Pasta com os recentes de cada app (menus Abrir Recente).
                recents += children(of: path).filter { isSFL(($0 as NSString).lastPathComponent) }
            }
        }
        if !recents.isEmpty {
            r.items.append(makeItem(owner: PrivacyItem.systemID, kind: .recents, profile: "Sistema", paths: recents))
        }

        // Miniaturas da Visualização Rápida: limpas pelo qlmanage, nunca por caminho.
        var qlBytes: Int64 = 0
        var qlPartial = false
        if let userCache = darwinUserCacheDir() {
            let s = DiskUsage.size(of: join(userCache, "com.apple.QuickLook.thumbnailcache"))
            qlBytes = s.bytes
            qlPartial = s.partial
        }
        r.items.append(PrivacyItem(id: "\(PrivacyItem.systemID)|quickLook", ownerID: PrivacyItem.systemID,
                                   kind: .quickLook, profile: "Sistema", paths: [], bytes: qlBytes,
                                   partial: qlPartial))

        let wifi = wifiNetworks()
        r.wifiInterface = wifi.interface
        r.wifiNetworks = wifi.networks
        return r
    }

    static func wifiNetworks() -> (interface: String?, networks: [String]?) {
        var device = "en0"
        if let out = run("/usr/sbin/networksetup", ["-listallhardwareports"])?.output {
            let lines = out.components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where line.contains("Wi-Fi") || line.contains("AirPort") {
                if i + 1 < lines.count, lines[i + 1].hasPrefix("Device: ") {
                    device = String(lines[i + 1].dropFirst("Device: ".count)).trimmingCharacters(in: .whitespaces)
                    break
                }
            }
        }
        guard let out = run("/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", device]),
              out.status == 0 else { return (device, nil) }
        let names = out.output.components(separatedBy: "\n").dropFirst()
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return (device, names)
    }

    private static func darwinUserCacheDir() -> String? {
        let n = confstr(_CS_DARWIN_USER_CACHE_DIR, nil, 0)
        guard n > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: n)
        guard confstr(_CS_DARWIN_USER_CACHE_DIR, &buf, n) > 0 else { return nil }
        return String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func isSFL(_ name: String) -> Bool {
        (name as NSString).pathExtension.lowercased().hasPrefix("sfl")
    }

    // MARK: Limpeza

    /// Manda os itens para a Lixeira (ou o destino injetado) e roda o reset da Visualização Rápida se pedido.
    static func clean(_ items: [PrivacyItem], actions: PrivacyActions) -> PrivacyReport {
        var report = PrivacyReport()
        var paths: [String] = []
        var seen = Set<String>()
        for item in items where item.kind != .quickLook {
            for p in item.paths where seen.insert(p).inserted {
                // Última barreira: senhas, favoritos e configurações nunca vão para a Lixeira.
                if isNeverCleaned(p) {
                    report.failures.append(PrivacyFailure(path: p, reason: "senhas, favoritos ou configurações"))
                } else {
                    paths.append(p)
                }
            }
        }
        if !paths.isEmpty {
            let r = actions.trash(paths)
            report.freed = r.freed
            report.moved = r.moved.count
            report.failures += r.failed.map { PrivacyFailure(path: $0.path, reason: $0.reason) }
        }
        if items.contains(where: { $0.kind == .quickLook }) {
            report.quickLook = actions.resetQuickLook()
            if report.quickLook?.ok == true {
                report.freed += items.filter { $0.kind == .quickLook }.reduce(0) { $0 + $1.bytes }
            }
        }
        return report
    }

    /// Arquivos que guardam senhas, chaves, favoritos ou configurações dos navegadores.
    private static let neverCleaned: Set<String> = [
        "login data", "login data for account", "logins.json", "logins-backup.json", "key4.db", "key3.db",
        "cert9.db", "signons.sqlite", "bookmarks", "bookmarks.bak", "bookmarks.plist", "places.sqlite",
        "favicons.sqlite", "preferences", "secure preferences", "local state", "prefs.js", "user.js",
        "extensions", "keychains", "passwords.plist",
    ]

    /// O caminho (ou um arquivo auxiliar dele, como -wal) é de senhas, favoritos ou configurações.
    static func isNeverCleaned(_ path: String) -> Bool {
        var name = (path as NSString).lastPathComponent.lowercased()
        for suffix in dbCompanions where name.hasSuffix(suffix) { name.removeLast(suffix.count) }
        return neverCleaned.contains(name)
    }

    // MARK: Utilitários

    static func makeItem(owner: String, kind: PrivacyKind, profile: String, paths: [String]) -> PrivacyItem {
        var bytes: Int64 = 0
        var partial = false
        for p in paths {
            let s = DiskUsage.size(of: p)
            bytes += s.bytes
            partial = partial || s.partial
        }
        return PrivacyItem(id: "\(owner)|\(kind.rawValue)|\(profile)", ownerID: owner, kind: kind,
                           profile: profile, paths: paths, bytes: bytes, partial: partial)
    }

    static func join(_ a: String, _ b: String) -> String { (a as NSString).appendingPathComponent(b) }

    /// O arquivo de banco e os arquivos auxiliares que existirem (-journal, -wal, -shm).
    static func database(_ path: String) -> [String] {
        existing([path] + dbCompanions.map { path + $0 })
    }

    static func existing(_ paths: [String]) -> [String] {
        let fm = FileManager.default
        return paths.filter { fm.fileExists(atPath: $0) || isSymlink($0) }
    }

    private static func isSymlink(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    static func isDirectory(_ path: String) -> Bool {
        var d: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &d) && d.boolValue && !isSymlink(path)
    }

    static func children(of dir: String) -> [String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
        return names.filter { $0 != ".DS_Store" }.sorted().map { join(dir, $0) }
    }

    static func subdirectories(_ dir: String) -> [String] {
        children(of: dir).filter(isDirectory).map { ($0 as NSString).lastPathComponent }
    }

    /// A pasta existe, mas o macOS não deixa ler (falta Acesso Total ao Disco).
    static func isDenied(_ dir: String) -> Bool {
        guard FileManager.default.fileExists(atPath: dir) else {
            // Pode existir sem que dê para ver: o stat também é bloqueado em algumas pastas.
            let parent = (dir as NSString).deletingLastPathComponent
            return (try? FileManager.default.contentsOfDirectory(atPath: parent))?
                .contains((dir as NSString).lastPathComponent) == true
        }
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: dir)
            return false
        } catch {
            let ns = error as NSError
            if ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError { return true }
            if let u = ns.userInfo[NSUnderlyingErrorKey] as? NSError, u.domain == NSPOSIXErrorDomain,
               u.code == Int(EPERM) || u.code == Int(EACCES) { return true }
            return false
        }
    }

    /// Roda um programa e devolve a saída. Nil se não deu para iniciar.
    static func run(_ tool: String, _ args: [String]) -> (status: Int32, output: String)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    static func tilde(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}
