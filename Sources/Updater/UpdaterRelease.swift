import Foundation

// Consulta da versão mais recente publicada no GitHub e comparação de versões.

/// Versão no formato X.Y.Z (aceita "v" na frente). Compara número a número.
struct UpdaterVersion: Comparable, Sendable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        let pieces = t.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(pieces.count) else { return nil }
        var nums: [Int] = []
        for p in pieces {
            guard !p.isEmpty, p.allSatisfy(\.isASCII), p.allSatisfy(\.isNumber), let n = Int(p) else { return nil }
            nums.append(n)
        }
        while nums.count < 3 { nums.append(0) }
        parts = nums
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    static func == (a: UpdaterVersion, b: UpdaterVersion) -> Bool { compare(a, b) == 0 }
    static func < (a: UpdaterVersion, b: UpdaterVersion) -> Bool { compare(a, b) < 0 }

    private static func compare(_ a: UpdaterVersion, _ b: UpdaterVersion) -> Int {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    /// Versão do app em execução (CFBundleShortVersionString).
    static var running: UpdaterVersion? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(UpdaterVersion.init)
    }
}

/// Uma release publicada.
struct UpdaterRelease: Sendable {
    struct Asset: Sendable, Decodable {
        let name: String
        let url: URL
        let size: Int

        enum CodingKeys: String, CodingKey {
            case name, size
            case url = "browser_download_url"
        }
    }

    let tag: String
    let version: UpdaterVersion
    let title: String
    let notes: String
    let page: URL
    let assets: [Asset]

    /// FileDiet-X.Y.Z.zip
    var zipAsset: Asset? { assets.first { $0.name == "FileDiet-\(version).zip" } }
    /// FileDiet-X.Y.Z.zip.sha256
    var checksumAsset: Asset? { assets.first { $0.name == "FileDiet-\(version).zip.sha256" } }
}

enum UpdaterError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self { case .message(let m): m }
    }
}

enum UpdaterChecker {
    static let latestURL = URL(string: "https://api.github.com/repos/mandriaza/FileDiet/releases/latest")!
    /// Só aceita arquivos publicados nas releases do próprio repositório.
    static let downloadPrefix = "https://github.com/mandriaza/FileDiet/releases/download/"
    static let userAgent = "FileDiet-Updater"

    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 15 * 60
        return URLSession(configuration: c)
    }()

    private struct RawRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: URL
        let draft: Bool
        let prerelease: Bool
        let assets: [UpdaterRelease.Asset]
    }

    /// Busca a release mais recente (ignora rascunhos e pré-lançamentos).
    static func fetchLatest() async throws -> UpdaterRelease {
        var req = URLRequest(url: latestURL)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, resp): (Data, URLResponse)
        do {
            (data, resp) = try await session.data(for: req)
        } catch {
            throw UpdaterError.message("Não foi possível falar com o GitHub: \(error.localizedDescription)")
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: break
        case 404: throw UpdaterError.message("Nenhuma versão publicada foi encontrada.")
        case 403, 429: throw UpdaterError.message("O GitHub limitou as consultas por enquanto. Tente de novo mais tarde.")
        default: throw UpdaterError.message("O GitHub respondeu com o código \(status).")
        }
        let raw: RawRelease
        do {
            raw = try JSONDecoder().decode(RawRelease.self, from: data)
        } catch {
            throw UpdaterError.message("A resposta do GitHub veio num formato inesperado.")
        }
        guard !raw.draft, !raw.prerelease else {
            throw UpdaterError.message("A versão mais recente ainda não foi publicada como definitiva.")
        }
        guard let version = UpdaterVersion(raw.tag_name), raw.tag_name.hasPrefix("v") else {
            throw UpdaterError.message("A versão publicada tem um nome inválido (\(raw.tag_name)).")
        }
        // Só arquivos cujo endereço é exatamente .../releases/download/<tag>/<nome> do próprio repositório.
        let assets = raw.assets.filter { $0.url.absoluteString == downloadPrefix + raw.tag_name + "/" + $0.name }
        let title = raw.name.flatMap { $0.isEmpty ? nil : $0 } ?? "FileDiet \(version)"
        return UpdaterRelease(tag: raw.tag_name, version: version, title: title, notes: raw.body ?? "",
                              page: raw.html_url, assets: assets)
    }
}

/// Registro simples em ~/Library/Logs/FileDiet/updater.log.
enum UpdaterLog {
    static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/FileDiet/updater.log")
    private static let queue = DispatchQueue(label: "br.local.filediet.updater.log")

    static func write(_ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        queue.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
            guard let h = try? FileHandle(forWritingTo: url) else { return }
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data(line.utf8))
        }
    }
}
