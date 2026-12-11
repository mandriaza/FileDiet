import Foundation

// Lógica pura do módulo "Atualizações de apps": comparação de versões e leitura dos formatos das fontes
// (appcast do Sparkle, JSON do Homebrew e do iTunes). Sem rede, sem AppKit: tudo testável.

/// De onde veio a informação de versão nova.
enum UpdateSource: String, Sendable {
    case sparkle, homebrew, appStore

    var label: String {
        switch self {
        case .sparkle: "Sparkle"
        case .homebrew: "Homebrew"
        case .appStore: "App Store"
        }
    }

    var symbol: String {
        switch self {
        case .sparkle: "arrow.down.app"
        case .homebrew: "terminal"
        case .appStore: "bag"
        }
    }
}

// MARK: - Versões

enum VersionCompare {
    private struct Parsed {
        var numbers: [Int]
        /// nil = versão final. Senão (ordem, número): dev < alpha < beta < pre < rc.
        var pre: (rank: Int, num: Int)?
    }

    private static func parse(_ raw: String) -> Parsed {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasPrefix("v") { s.removeFirst() }
        // Só a parte antes de vírgula/espaço/parêntese (ex.: "1.2.3,456", "1.2 (build 4)").
        if let i = s.firstIndex(where: { $0 == "," || $0 == " " || $0 == "(" }) { s = String(s[..<i]) }

        var numbers: [Int] = []
        var rest = Substring(s)
        while true {
            let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
            if digits.isEmpty { break }
            numbers.append(Int(digits.prefix(9)) ?? 0)
            rest = rest.dropFirst(digits.count)
            if rest.first == ".", rest.dropFirst().first?.isNumber == true { rest = rest.dropFirst() } else { break }
        }
        let tag = rest.drop(while: { $0 == "-" || $0 == "_" || $0 == "." || $0 == "+" })
        let word = String(tag.prefix(while: { $0.isLetter }))
        let num = Int(tag.dropFirst(word.count).drop(while: { !$0.isNumber }).prefix(while: { $0.isNumber }).prefix(9)) ?? 0
        let rank: Int?
        switch word {
        case "dev", "snapshot", "nightly": rank = 0
        case "alpha", "a": rank = 1
        case "beta", "b": rank = 2
        case "pre", "preview": rank = 3
        case "rc", "cr": rank = 4
        default: rank = nil
        }
        return Parsed(numbers: numbers, pre: rank.map { ($0, num) })
    }

    /// -1 se a < b, 0 se iguais, 1 se a > b. 1.10 > 1.9; 1.0 == 1.0.0; 2.0-beta < 2.0 < 2.0.1.
    static func compare(_ a: String, _ b: String) -> Int {
        let x = parse(a), y = parse(b)
        let n = max(x.numbers.count, y.numbers.count)
        for i in 0..<n {
            let p = i < x.numbers.count ? x.numbers[i] : 0
            let q = i < y.numbers.count ? y.numbers[i] : 0
            if p != q { return p < q ? -1 : 1 }
        }
        switch (x.pre, y.pre) {
        case (nil, nil): return 0
        case (nil, _): return 1
        case (_, nil): return -1
        case let (p?, q?):
            if p.rank != q.rank { return p.rank < q.rank ? -1 : 1 }
            if p.num != q.num { return p.num < q.num ? -1 : 1 }
            return 0
        }
    }

    static func isNewer(_ candidate: String, than installed: String) -> Bool {
        compare(candidate, installed) > 0
    }

    /// Versão com cara de pré-lançamento (beta, rc…).
    static func isPrerelease(_ v: String) -> Bool { parse(v).pre != nil }
}

// MARK: - Sparkle (appcast)

struct AppcastEntry: Equatable, Sendable {
    var shortVersion: String?
    var build: String?
    var enclosureURL: URL?
    var link: URL?
    var minimumSystem: String?

    /// Versão para mostrar ao usuário.
    var display: String? { shortVersion ?? build }
}

enum AppcastParser {
    /// Todas as entradas do canal padrão (sem `sparkle:channel`), na ordem do arquivo. XML inválido → nil.
    static func entries(from data: Data) -> [AppcastEntry]? {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), delegate.sawRoot else { return nil }
        return delegate.entries
    }

    /// A entrada mais nova que roda neste macOS (`osVersion`, se informado), ignorando betas por canal.
    static func newest(from data: Data, osVersion: String? = nil) -> AppcastEntry? {
        guard let list = entries(from: data) else { return nil }
        let usable = list.filter { e in
            guard e.display != nil else { return false }
            if let os = osVersion, let min = e.minimumSystem, VersionCompare.isNewer(min, than: os) { return false }
            return true
        }
        return usable.max(by: { isOrdered($0, before: $1) })
    }

    private static func isOrdered(_ a: AppcastEntry, before b: AppcastEntry) -> Bool {
        if let x = a.shortVersion, let y = b.shortVersion {
            let c = VersionCompare.compare(x, y)
            if c != 0 { return c < 0 }
        }
        if let x = a.build, let y = b.build { return VersionCompare.compare(x, y) < 0 }
        return false
    }

    /// Há atualização? Compara a versão curta; sem ela, o número de build.
    static func isUpdate(_ e: AppcastEntry, installedShort: String?, installedBuild: String?) -> Bool {
        if let s = e.shortVersion, let cur = installedShort, !cur.isEmpty {
            return VersionCompare.isNewer(s, than: cur)
        }
        if let b = e.build, let cur = installedBuild, !cur.isEmpty {
            return VersionCompare.isNewer(b, than: cur)
        }
        if let s = e.shortVersion, let cur = installedBuild, !cur.isEmpty { return VersionCompare.isNewer(s, than: cur) }
        return false
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var entries: [AppcastEntry] = []
        var sawRoot = false
        private var current: AppcastEntry?
        private var hasChannel = false
        private var path: [String] = []
        private var text = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes a: [String: String] = [:]) {
            if name == "rss" || name == "feed" || name == "channel" { sawRoot = true }
            path.append(name)
            text = ""
            switch name {
            case "item":
                current = AppcastEntry(); hasChannel = false
            case "enclosure":
                // Ignora enclosures de atualizações delta.
                guard current != nil, !path.contains("sparkle:deltas") else { return }
                if let u = a["url"], let url = URL(string: u) { current?.enclosureURL = url }
                if current?.build == nil { current?.build = a["sparkle:version"] }
                if current?.shortVersion == nil { current?.shortVersion = a["sparkle:shortVersionString"] }
                if current?.minimumSystem == nil { current?.minimumSystem = a["sparkle:minimumSystemVersion"] }
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            text += String(decoding: CDATABlock, as: UTF8.self)
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            defer { path.removeLast(); text = "" }
            guard current != nil else { return }
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let isItemChild = path.count >= 2 && path[path.count - 2] == "item"
            switch name {
            case "item":
                if let e = current, !hasChannel { entries.append(e) }
                current = nil
            case "sparkle:version" where isItemChild && !value.isEmpty: current?.build = value
            case "sparkle:shortVersionString" where isItemChild && !value.isEmpty: current?.shortVersion = value
            case "sparkle:minimumSystemVersion" where isItemChild && !value.isEmpty: current?.minimumSystem = value
            case "sparkle:channel" where isItemChild: hasChannel = true
            case "link" where isItemChild:
                if let u = URL(string: value), u.scheme == "https" { current?.link = u }
            default: break
            }
        }
    }
}

// MARK: - Homebrew

struct OutdatedCask: Equatable, Sendable {
    var token: String
    var installed: String
    var current: String
    /// Nomes de .app encontrados na Caskroom deste cask (preenchido pelo leitor do sistema).
    var appNames: [String] = []
}

enum BrewParser {
    /// Saída de `brew outdated --cask --greedy --json=v2`. JSON inválido → nil.
    static func outdatedCasks(from data: Data) -> [OutdatedCask]? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let casks = obj["casks"] as? [[String: Any]] ?? []
        return casks.compactMap { c in
            guard let token = (c["name"] as? String) ?? (c["token"] as? String), !token.isEmpty else { return nil }
            let installed: String
            if let arr = c["installed_versions"] as? [String] { installed = arr.last ?? "" }
            else { installed = (c["installed_versions"] as? String) ?? "" }
            let current = (c["current_version"] as? String) ?? ""
            return OutdatedCask(token: token, installed: installed, current: current)
        }
    }

    /// "Nome do App.app" → "nome-do-app".
    static func normalized(_ appName: String) -> String {
        var s = appName.lowercased()
        if s.hasSuffix(".app") { s.removeLast(4) }
        var out = ""
        var lastDash = false
        for ch in s {
            if ch.isLetter || ch.isNumber { out.append(ch); lastDash = false }
            else if !lastDash { out.append("-"); lastDash = true }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    /// Cask que corresponde ao app: token igual ao nome normalizado ou .app de mesmo nome na Caskroom.
    static func match(appName: String, in casks: [OutdatedCask]) -> OutdatedCask? {
        let n = normalized(appName)
        guard !n.isEmpty else { return nil }
        if let c = casks.first(where: { $0.token == n }) { return c }
        let file = appName.lowercased().hasSuffix(".app") ? appName.lowercased() : appName.lowercased() + ".app"
        return casks.first(where: { $0.appNames.contains(where: { $0.lowercased() == file }) })
    }

    /// Versão do cask sem o sufixo de build ("1.2.3,456" → "1.2.3").
    static func cleanVersion(_ v: String) -> String {
        String(v.split(separator: ",", maxSplits: 1).first ?? Substring(v))
    }

    /// Token seguro para colar num terminal.
    static func isSafeToken(_ t: String) -> Bool {
        !t.isEmpty && t.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "@" || $0 == "." || $0 == "+") }
    }
}

// MARK: - Mac App Store (iTunes lookup)

struct StoreInfo: Equatable, Sendable {
    var version: String
    var trackID: Int?
    var viewURL: URL?
}

enum ITunesParser {
    static func parse(_ data: Data) -> StoreInfo? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["results"] as? [[String: Any]],
              let first = results.first,
              let version = first["version"] as? String, !version.isEmpty else { return nil }
        let id = (first["trackId"] as? Int) ?? (first["trackId"] as? NSNumber)?.intValue
        var view: URL?
        if let s = first["trackViewUrl"] as? String, let u = URL(string: s), u.scheme == "https" { view = u }
        return StoreInfo(version: version, trackID: id, viewURL: view)
    }

    static func lookupURL(bundleID: String, country: String = "br") -> URL? {
        var c = URLComponents(string: "https://itunes.apple.com/lookup")
        c?.queryItems = [URLQueryItem(name: "bundleId", value: bundleID),
                         URLQueryItem(name: "country", value: country),
                         URLQueryItem(name: "entity", value: "macSoftware")]
        return c?.url
    }
}
