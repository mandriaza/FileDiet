import Foundation

// Leitor do sistema e consultas de rede do módulo "Atualizações de apps". Só leitura, só HTTPS.

struct InstalledApp: Identifiable, Equatable, Sendable {
    var name: String
    var version: String
    var build: String
    var bundleID: String
    var path: String
    var feedURL: URL?
    var isAppStore: Bool
    var id: String { path }
}

struct UpdateInfo: Equatable, Sendable {
    var source: UpdateSource
    var newVersion: String
    var caskToken: String?
    /// Página ou arquivo a abrir no navegador (Sparkle) ou na App Store.
    var url: URL?

    /// Comando para o Terminal (só Homebrew).
    var command: String? {
        guard source == .homebrew, let t = caskToken, BrewParser.isSafeToken(t) else { return nil }
        return "brew upgrade --cask \(t)"
    }
}

enum UpdateStatus: Equatable, Sendable {
    case upToDate
    case update(UpdateInfo)
    /// App sem fonte consultável (sem Sparkle, sem App Store, fora do Homebrew).
    case unchecked
    case failed(String)
}

struct AppUpdateItem: Identifiable, Equatable, Sendable {
    var app: InstalledApp
    var status: UpdateStatus
    var id: String { app.id }
    var updateInfo: UpdateInfo? { if case .update(let u) = status { u } else { nil } }
}

enum AppUpdatesScanner {
    static let maxConcurrent = 4
    static let feedLimit = 2 * 1024 * 1024
    static let feedTimeout: TimeInterval = 10
    static let brewTimeout: TimeInterval = 30

    // MARK: Descoberta

    static func discoverApps() -> [InstalledApp] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var found: [InstalledApp] = []
        var seen = Set<String>()

        func scan(_ dir: String, depth: Int) {
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { return }
            for n in names.sorted() where !n.hasPrefix(".") {
                let path = (dir as NSString).appendingPathComponent(n)
                if n.hasSuffix(".app") {
                    if let app = readApp(at: path), seen.insert(app.bundleID.isEmpty ? path : app.bundleID).inserted {
                        found.append(app)
                    }
                } else if depth > 0, n != "Utilities" {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue { scan(path, depth: depth - 1) }
                }
            }
        }
        scan("/Applications", depth: 1)
        scan(home + "/Applications", depth: 1)
        return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func readApp(at path: String) -> InstalledApp? {
        let plistURL = URL(fileURLWithPath: path + "/Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        let id = (plist["CFBundleIdentifier"] as? String) ?? ""
        let file = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        let name = (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String) ?? file
        if shouldSkip(bundleID: id, name: name, fileName: file, path: path) { return nil }
        let short = (plist["CFBundleShortVersionString"] as? String) ?? ""
        let build = (plist["CFBundleVersion"] as? String) ?? ""
        guard !short.isEmpty || !build.isEmpty else { return nil }
        var feed: URL?
        if let s = plist["SUFeedURL"] as? String { feed = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let mas = FileManager.default.fileExists(atPath: path + "/Contents/_MASReceipt")
        return InstalledApp(name: name, version: short.isEmpty ? build : short, build: build, bundleID: id,
                            path: path, feedURL: feed, isAppStore: mas)
    }

    /// Apps da Apple, do sistema e o próprio FileDiet ficam de fora.
    static func shouldSkip(bundleID: String, name: String, fileName: String, path: String) -> Bool {
        let id = bundleID.lowercased()
        if id.hasPrefix("com.apple.") || path.hasPrefix("/System/") { return true }
        if id.contains("filediet") || fileName.lowercased() == "filediet" || name.lowercased() == "filediet" { return true }
        if let own = Bundle.main.bundleIdentifier?.lowercased(), !own.isEmpty, own == id { return true }
        return false
    }

    // MARK: Verificação

    static func checkAll(apps: [InstalledApp], progress: @escaping @Sendable (Int) -> Void) async -> [AppUpdateItem] {
        let brewPath = brewExecutable()
        // Uma única chamada ao brew (com tempo limite), em paralelo com as consultas de rede.
        async let casks: [OutdatedCask]? = outdatedCasksIfAvailable(brewPath)

        let results = await limitedParallel(apps, limit: maxConcurrent, progress: progress) { app -> AppUpdateItem in
            await checkNetwork(app)
        }
        let brew = await casks
        var items = results
        if let brew {
            for i in items.indices {
                guard let c = BrewParser.match(appName: items[i].app.name, in: brew)
                        ?? BrewParser.match(appName: ((items[i].app.path as NSString).lastPathComponent), in: brew)
                else { continue }
                let new = BrewParser.cleanVersion(c.current)
                if !new.isEmpty, items[i].updateInfo == nil {
                    items[i].status = .update(UpdateInfo(source: .homebrew, newVersion: new, caskToken: c.token, url: nil))
                }
            }
        }
        return items
    }

    /// Roda `work` em todos os itens com no máximo `limit` ao mesmo tempo; mantém a ordem.
    static func limitedParallel<T: Sendable, R: Sendable>(
        _ inputs: [T], limit: Int, progress: @escaping @Sendable (Int) -> Void,
        work: @escaping @Sendable (T) async -> R
    ) async -> [R] {
        var results = [R?](repeating: nil, count: inputs.count)
        var done = 0
        await withTaskGroup(of: (Int, R).self) { group in
            var next = 0
            func launch() {
                guard next < inputs.count else { return }
                let i = next, item = inputs[i]
                next += 1
                group.addTask { (i, await work(item)) }
            }
            for _ in 0..<min(limit, inputs.count) { launch() }
            while let (i, r) = await group.next() {
                results[i] = r
                done += 1
                progress(done)
                if Task.isCancelled { group.cancelAll() } else { launch() }
            }
        }
        return results.compactMap { $0 }
    }

    /// Sparkle ou App Store; o Homebrew é tratado à parte.
    static func checkNetwork(_ app: InstalledApp) async -> AppUpdateItem {
        var item = AppUpdateItem(app: app, status: .unchecked)
        if app.isAppStore, !app.bundleID.isEmpty {
            item.status = await checkAppStore(app)
        } else if let feed = app.feedURL {
            item.status = await checkSparkle(app, feed: feed)
        }
        return item
    }

    static func checkSparkle(_ app: InstalledApp, feed: URL) async -> UpdateStatus {
        guard feed.scheme == "https" else { return .failed("o endereço de atualização não usa HTTPS") }
        do {
            let data = try await fetch(feed, limit: feedLimit, timeout: feedTimeout)
            let os = ProcessInfo.processInfo.operatingSystemVersion
            let osString = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
            guard let entry = AppcastParser.newest(from: data, osVersion: osString) else {
                return AppcastParser.entries(from: data) == nil ? .failed("feed inválido") : .upToDate
            }
            guard AppcastParser.isUpdate(entry, installedShort: app.version, installedBuild: app.build),
                  let shown = entry.display else { return .upToDate }
            let link = entry.link ?? entry.enclosureURL
            return .update(UpdateInfo(source: .sparkle, newVersion: shown, caskToken: nil,
                                      url: link?.scheme == "https" ? link : nil))
        } catch {
            return .failed(describe(error))
        }
    }

    static func checkAppStore(_ app: InstalledApp) async -> UpdateStatus {
        guard let url = ITunesParser.lookupURL(bundleID: app.bundleID) else { return .failed("consulta inválida") }
        do {
            let data = try await fetch(url, limit: feedLimit, timeout: feedTimeout)
            guard let info = ITunesParser.parse(data) else { return .failed("app não encontrado na App Store") }
            guard VersionCompare.isNewer(info.version, than: app.version) else { return .upToDate }
            var page = info.viewURL
            if let id = info.trackID { page = URL(string: "macappstore://apps.apple.com/app/id\(id)") ?? page }
            return .update(UpdateInfo(source: .appStore, newVersion: info.version, caskToken: nil, url: page))
        } catch {
            return .failed(describe(error))
        }
    }

    static func describe(_ error: Error) -> String {
        if let e = error as? FetchError { return e.text }
        if (error as? URLError)?.code == .timedOut { return "tempo esgotado" }
        return "sem resposta"
    }

    // MARK: Rede

    enum FetchError: Error {
        case notHTTPS, tooBig, badStatus(Int)
        var text: String {
            switch self {
            case .notHTTPS: "redirecionamento sem HTTPS"
            case .tooBig: "resposta grande demais"
            case .badStatus(let c): "servidor respondeu \(c)"
            }
        }
    }

    private final class HTTPSOnly: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(request.url?.scheme == "https" ? request : nil)
        }
    }

    /// GET só por HTTPS, com limite de tamanho e de tempo total.
    static func fetch(_ url: URL, limit: Int, timeout: TimeInterval) async throws -> Data {
        guard url.scheme == "https" else { throw FetchError.notHTTPS }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeout
        cfg.timeoutIntervalForResource = timeout
        cfg.httpCookieStorage = nil
        cfg.urlCache = nil
        let session = URLSession(configuration: cfg)
        defer { session.finishTasksAndInvalidate() }
        var req = URLRequest(url: url)
        req.setValue("FileDiet", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: req, delegate: HTTPSOnly())
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FetchError.badStatus(http.statusCode)
        }
        if response.expectedContentLength > Int64(limit) { throw FetchError.tooBig }
        var data = Data()
        for try await b in bytes {
            data.append(b)
            if data.count > limit { throw FetchError.tooBig }
        }
        return data
    }

    // MARK: Homebrew

    static func brewExecutable() -> String? {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func outdatedCasksIfAvailable(_ brew: String?) async -> [OutdatedCask]? {
        guard let brew else { return nil }
        return await outdatedCasks(brew: brew)
    }

    static func outdatedCasks(brew: String) async -> [OutdatedCask]? {
        await Task.detached(priority: .utility) { () -> [OutdatedCask]? in
            guard let data = runProcess(brew, ["outdated", "--cask", "--greedy", "--json=v2"], timeout: brewTimeout),
                  var casks = BrewParser.outdatedCasks(from: data) else { return nil }
            let room = ((brew as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent + "/Caskroom"
            let fm = FileManager.default
            for i in casks.indices {
                let base = room + "/" + casks[i].token
                var apps: [String] = []
                for v in (try? fm.contentsOfDirectory(atPath: base)) ?? [] where !v.hasPrefix(".") {
                    apps += ((try? fm.contentsOfDirectory(atPath: base + "/" + v)) ?? []).filter { $0.hasSuffix(".app") }
                }
                casks[i].appNames = apps
            }
            return casks
        }.value
    }

    /// Executa um programa lendo a saída; encerra se passar do tempo. nil se falhar.
    static func runProcess(_ path: String, _ args: [String], timeout: TimeInterval) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        env["HOMEBREW_NO_ANALYTICS"] = "1"
        env["HOMEBREW_NO_ENV_HINTS"] = "1"
        p.environment = env
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        killer.cancel()
        return p.terminationStatus == 0 ? data : nil
    }
}
