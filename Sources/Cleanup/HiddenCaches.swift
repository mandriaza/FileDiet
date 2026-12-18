import AppKit

// Caches guardados fora de ~/Library/Caches: os de apps conhecidos (CapCut, Premiere) e pastas de cache
// grandes achadas pelo nome em Application Support, Filmes, Música, Imagens e Documentos.
// Nunca entra em links simbólicos, pacotes, Containers (pediria permissão de dados de outros apps) nem
// em pastas já contadas por outro alvo.

enum HiddenCaches {
    /// Pastas de cache de apps conhecidos: o app recria o conteúdo quando precisar.
    static var knownPaths: [String] {
        ["Movies/CapCut/User Data/Cache",
         "Library/Application Support/Adobe/Common/Media Cache Files",
         "Library/Application Support/Adobe/Common/Media Cache"].map(CleanupCatalog.h)
    }

    /// O que fica dentro do cache do CapCut mas não é cache: bancos de login e de recursos, rascunhos na nuvem,
    /// histórico e configurações. Apagar esses deslogava o CapCut (achado pelo dono em 2026-12-18).
    static var knownKeep: [String] {
        ["ressdk_db", "ILASDKDB", "cloudDraft", "strategy", "stable", "agencycache", "agentCache", "heycan",
         "DraftConverter", "TemplateUpgrade", "materialSearchHistory", "tryInputText", "FeedbackOtherInfo.json",
         "AutomatedTesting", "bytebench", "C2PACache", "DigitalHumanClone", "Watermark"]
            .map { CleanupCatalog.h("Movies/CapCut/User Data/Cache/" + $0) }
    }

    /// Onde procurar pastas de cache pelo nome.
    static var roots: [String] {
        ["Library/Application Support", "Movies", "Music", "Pictures", "Documents"].map(CleanupCatalog.h)
    }

    /// Nomes (minúsculos) de pastas que só guardam cache.
    static let cacheNames: Set<String> = [
        "cache", "caches", "gpucache", "code cache", "shadercache", "grshadercache", "dawncache",
        "dawngraphitecache", "dawnwebgpucache", "cachestorage", "cacheclip", "media cache", "media cache files",
    ]

    static let minBytes: Int64 = 100 * 1024 * 1024
    static let maxDepth = 7

    private static let skipDirs: Set<String> = [".git", ".Trash", "node_modules", "MobileSync", "Containers",
                                                "Group Containers"]
    private static let packageExtensions: Set<String> = ["app", "photoslibrary", "musiclibrary", "tvlibrary",
                                                         "fcpbundle", "framework", "bundle", "xcodeproj",
                                                         "xcworkspace", "rtfd", "pkg", "imovielibrary"]

    struct Found: Sendable {
        let path: String
        let label: String
        let bytes: Int64
        let files: Int
    }

    /// Pastas de cache de `minBytes` ou mais dentro de `roots`, fora de `excluding` (e do que estiver dentro delas).
    static func find(in roots: [String], excluding: [String]) -> [Found] {
        var found: [Found] = []
        for root in roots {
            walk(root, root: root, depth: 0, excluding: excluding, into: &found)
        }
        return found
    }

    private static func walk(_ dir: String, root: String, depth: Int, excluding: [String], into found: inout [Found]) {
        if Task.isCancelled || depth > maxDepth { return }
        guard let names = ProtectedPaths.list(dir) else { return }
        for name in names {
            if Task.isCancelled { return }
            if skipDirs.contains(name) { continue }
            if packageExtensions.contains((name as NSString).pathExtension.lowercased()) { continue }
            let full = dir + "/" + name
            if excluding.contains(where: { full == $0 || full.hasPrefix($0 + "/") }) {
                continue
            }
            guard isRealDirectory(full) else { continue }
            if cacheNames.contains(name.lowercased()) {
                let r = DiskUsage.size(of: full)
                if r.bytes >= minBytes {
                    found.append(Found(path: full, label: label(full, root: root), bytes: r.bytes, files: r.files))
                }
                continue
            }
            walk(full, root: root, depth: depth + 1, excluding: excluding, into: &found)
        }
    }

    /// "Google › Chrome › Default › Cache" (caminho a partir da pasta onde foi achado).
    static func label(_ path: String, root: String) -> String {
        let rel = path.hasPrefix(root + "/") ? String(path.dropFirst(root.count + 1)) : path
        return rel.split(separator: "/").joined(separator: " › ")
    }

    private static func isRealDirectory(_ path: String) -> Bool {
        guard let v = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        else { return false }
        return v.isDirectory == true && v.isSymbolicLink != true
    }
}

// MARK: - App dono aberto

/// Descobre se o app que usa uma pasta está aberto, pelo nome das pastas do caminho comparado ao nome e ao
/// identificador dos apps em execução ("Movies/CapCut/…" ↔ CapCut; "Google/Chrome/…" ↔ Google Chrome).
/// Na dúvida, bloqueia: limpar o cache de um app aberto pode estragar o que ele está fazendo.
struct RunningApps: Sendable {
    struct App: Sendable {
        let name: String
        let words: Set<String>
        let bundleParts: Set<String>
    }

    let apps: [App]

    /// Pastas comuns que não identificam app nenhum.
    private static let genericParts: Set<String> = [
        "library", "application support", "movies", "music", "pictures", "documents", "user data", "default",
        "data", "common", "profile", "profiles", "users", "storage", "local", "shared",
    ]

    static func current() -> RunningApps {
        let list = NSWorkspace.shared.runningApplications.compactMap { a -> App? in
            guard let name = a.localizedName, a.activationPolicy != .prohibited else { return nil }
            return App(name: name, words: Set(name.lowercased().split(separator: " ").map(String.init)),
                       bundleParts: Set((a.bundleIdentifier ?? "").lowercased().split(separator: ".").map(String.init)))
        }
        return RunningApps(apps: list)
    }

    /// Nome do app aberto que usa `path`, ou nil. Só olha as pastas abaixo da pasta pessoal.
    func owner(of path: String) -> String? {
        let home = CleanupCatalog.home
        let rel = path.hasPrefix(home + "/") ? String(path.dropFirst(home.count + 1)) : path
        let parts = rel.lowercased().split(separator: "/").map(String.init)
            .filter { !Self.genericParts.contains($0) && !HiddenCaches.cacheNames.contains($0) && $0.count >= 3 }
        for part in parts {
            let partWords = part.split(separator: " ").map(String.init)
            for app in apps {
                if app.name.lowercased() == part { return app.name }
                if partWords.count == 1, app.words.contains(part) || app.bundleParts.contains(part) { return app.name }
                if partWords.count > 1, Set(partWords).isSubset(of: app.words) { return app.name }
            }
        }
        return nil
    }
}
