import Foundation

/// Retrato de uma varredura concluída.
struct ScanSnapshot: Codable, Sendable, Equatable {
    var date: Date
    /// Soma medida de todas as categorias.
    var total: Int64
    /// Espaço livre do disco na hora (0 se não soube).
    var free: Int64
    /// id do alvo -> bytes.
    var categories: [String: Int64]
}

/// Guarda os retratos em `history.json` (no máximo 52).
struct HistoryStore: Sendable {
    static let maxSnapshots = 52
    let fileURL: URL

    init(fileURL: URL) { self.fileURL = fileURL }

    /// Pasta padrão: ~/Library/Application Support/FileDiet.
    init(directory: URL? = nil) {
        let dir = directory ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/FileDiet", isDirectory: true)
        self.fileURL = dir.appendingPathComponent("history.json")
    }

    static var standard: HistoryStore { HistoryStore() }

    /// Retratos do mais antigo para o mais novo. Arquivo ausente ou corrompido = lista vazia.
    func load() -> [ScanSnapshot] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let list = try? dec.decode([ScanSnapshot].self, from: data) else { return [] }
        return Array(list.sorted { $0.date < $1.date }.suffix(Self.maxSnapshots))
    }

    /// Acrescenta um retrato e devolve a lista gravada.
    @discardableResult
    func append(_ snap: ScanSnapshot) -> [ScanSnapshot] {
        var list = load()
        list.append(snap)
        list.sort { $0.date < $1.date }
        list = Array(list.suffix(Self.maxSnapshots))
        write(list)
        return list
    }

    private func write(_ list: [ScanSnapshot]) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(list) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// Variação de uma categoria entre dois retratos.
struct GrowthChange: Equatable, Sendable {
    let id: String
    let name: String
    let delta: Int64
}

/// Comparação entre o retrato mais novo e o anterior.
struct GrowthReport: Equatable, Sendable {
    static let minGap: TimeInterval = 3600
    static let minChange: Int64 = 50 * 1_048_576
    static let alertThreshold: Int64 = 5 * 1_073_741_824

    let since: Date
    let current: Date
    let totalDelta: Int64
    /// nil se algum dos retratos não tem o espaço livre.
    let freeDelta: Int64?
    let grew: [GrowthChange]
    let shrank: [GrowthChange]
    /// Variação do total em relação ao retrato de ~7 dias atrás, se existir.
    let weekDelta: Int64?
    let weekDate: Date?

    var isAlert: Bool { totalDelta > Self.alertThreshold }

    /// nil quando não há dois retratos com pelo menos 1 hora de diferença.
    static func make(from snapshots: [ScanSnapshot], name: (String) -> String) -> GrowthReport? {
        let list = snapshots.sorted { $0.date < $1.date }
        guard let newest = list.last else { return nil }
        guard let prev = list.last(where: { newest.date.timeIntervalSince($0.date) >= minGap }) else { return nil }

        var changes: [GrowthChange] = []
        for id in Set(newest.categories.keys).union(prev.categories.keys) {
            let d = (newest.categories[id] ?? 0) - (prev.categories[id] ?? 0)
            if abs(d) >= minChange { changes.append(GrowthChange(id: id, name: name(id), delta: d)) }
        }
        let grew = Array(changes.filter { $0.delta > 0 }.sorted { $0.delta > $1.delta }.prefix(5))
        let shrank = Array(changes.filter { $0.delta < 0 }.sorted { $0.delta < $1.delta }.prefix(5))

        // Retrato mais próximo de 7 dias atrás (janela de 5 a 9 dias).
        let target = newest.date.addingTimeInterval(-7 * 86_400)
        let week = list.filter {
            let age = newest.date.timeIntervalSince($0.date)
            return age >= 5 * 86_400 && age <= 9 * 86_400
        }.min { abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target)) }

        let freeDelta: Int64? = (newest.free > 0 && prev.free > 0) ? newest.free - prev.free : nil
        return GrowthReport(since: prev.date, current: newest.date, totalDelta: newest.total - prev.total,
                            freeDelta: freeDelta, grew: grew, shrank: shrank,
                            weekDelta: week.map { newest.total - $0.total }, weekDate: week?.date)
    }
}

/// Regra do aviso de crescimento: no máximo um por dia e só se `alerts.enabled` não for false.
enum GrowthAlert {
    static let lastKey = "growth.lastNotified"

    static func shouldNotify(_ report: GrowthReport, defaults: UserDefaults = .standard, now: Date = Date(),
                             calendar: Calendar = .current) -> Bool {
        guard report.isAlert else { return false }
        if defaults.object(forKey: "alerts.enabled") as? Bool == false { return false }
        if let last = defaults.object(forKey: lastKey) as? Date, calendar.isDate(last, inSameDayAs: now) {
            return false
        }
        return true
    }

    static func markNotified(defaults: UserDefaults = .standard, now: Date = Date()) {
        defaults.set(now, forKey: lastKey)
    }
}
