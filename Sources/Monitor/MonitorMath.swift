import Foundation

// Cálculos puros do monitor e regras dos avisos: sem leitura do sistema, fáceis de testar.

/// Contadores de ticks de CPU somados de todos os núcleos.
struct CPUTicks: Equatable, Sendable {
    var user: UInt64
    var system: UInt64
    var idle: UInt64
    var nice: UInt64

    var total: UInt64 { user &+ system &+ idle &+ nice }
}

/// Páginas de memória como o kernel informa (host_statistics64).
struct VMPages: Equatable, Sendable {
    var pageSize: UInt64
    var internalPages: UInt64
    var purgeable: UInt64
    var wired: UInt64
    var compressed: UInt64
}

enum MemoryPressure: Int, Sendable {
    case normal = 1, warning = 2, critical = 4

    init(level: Int) {
        switch level {
        case 4...: self = .critical
        case 2...3: self = .warning
        default: self = .normal
        }
    }

    var isHigh: Bool { self != .normal }

    var label: String {
        switch self {
        case .normal: "Normal"
        case .warning: "Moderada"
        case .critical: "Alta"
        }
    }
}

struct MemoryStats: Equatable, Sendable {
    var used: Int64
    var compressed: Int64
    var total: Int64
    var pressure: MemoryPressure

    var fraction: Double { total > 0 ? min(1, max(0, Double(used) / Double(total))) : 0 }
}

enum MonitorMath {
    /// Uso de CPU (0…1) entre duas amostras consecutivas. Sem variação, 0.
    static func cpuUsage(previous: CPUTicks, current: CPUTicks) -> Double {
        guard current.total > previous.total else { return 0 }
        let total = Double(current.total - previous.total)
        let idle = Double(current.idle &- previous.idle)
        return min(1, max(0, 1 - idle / total))
    }

    /// Memória em uso como o Monitor de Atividade mostra: app (interna menos purgável) + fixa + comprimida.
    static func memoryUsed(_ p: VMPages) -> Int64 {
        let app = p.internalPages > p.purgeable ? p.internalPages - p.purgeable : 0
        return Int64((app + p.wired + p.compressed) * p.pageSize)
    }

    static func memory(_ p: VMPages, total: UInt64, pressureLevel: Int) -> MemoryStats {
        MemoryStats(used: memoryUsed(p), compressed: Int64(p.compressed * p.pageSize), total: Int64(total),
                    pressure: MemoryPressure(level: pressureLevel))
    }

    /// Texto curto do rótulo da barra de menus: "165 GB".
    static func shortBytes(_ b: Int64) -> String {
        let gb = Double(b) / 1_000_000_000
        if gb >= 10 { return "\(Int(gb.rounded())) GB" }
        if gb >= 1 { return String(format: "%.1f GB", gb).replacingOccurrences(of: ".", with: ",") }
        return "\(Int((Double(b) / 1_000_000).rounded())) MB"
    }
}

// MARK: - Avisos

enum AlertKind: String, CaseIterable, Sendable {
    case lowSpace, bigTrash, memoryPressure, bigDownloads
}

struct AlertSettings: Equatable, Sendable {
    var enabled = true
    var lowSpaceGB = 15.0
    var lowSpacePercent = 10.0
    var trashGB = 2.0
    var downloadsGB = 10.0
}

struct AlertInputs: Sendable {
    var free: Int64?
    var total: Int64?
    var trashBytes: Int64?
    var downloadsBytes: Int64?
    /// Desde quando a pressão de memória está alta sem interrupção.
    var pressureHighSince: Date?
}

struct AlertMessage: Equatable, Sendable {
    var kind: AlertKind
    var title: String
    var body: String
}

enum AlertEvaluator {
    static let cooldown: TimeInterval = 24 * 3600
    static let sustainedPressure: TimeInterval = 5 * 60

    static func evaluate(_ i: AlertInputs, settings s: AlertSettings, lastFired: [AlertKind: Date],
                         now: Date) -> [AlertMessage] {
        guard s.enabled else { return [] }
        func ready(_ k: AlertKind) -> Bool {
            guard let last = lastFired[k] else { return true }
            return now.timeIntervalSince(last) >= cooldown || last > now
        }
        var out: [AlertMessage] = []

        if ready(.lowSpace), let free = i.free, let total = i.total, total > 0 {
            let pct = Double(free) / Double(total) * 100
            if pct < s.lowSpacePercent || Double(free) < s.lowSpaceGB * 1_000_000_000 {
                out.append(AlertMessage(kind: .lowSpace, title: "Pouco espaço livre no disco",
                                        body: "Restam \(formatBytes(free)) livres. Abra o FileDiet para ver o que dá para liberar."))
            }
        }
        if ready(.bigTrash), let t = i.trashBytes, Double(t) > s.trashGB * 1_000_000_000 {
            out.append(AlertMessage(kind: .bigTrash, title: "A Lixeira está grande",
                                    body: "A Lixeira ocupa \(formatBytes(t)). Esvazie-a no Finder para recuperar o espaço."))
        }
        if ready(.bigDownloads), let d = i.downloadsBytes, Double(d) > s.downloadsGB * 1_000_000_000 {
            out.append(AlertMessage(kind: .bigDownloads, title: "A pasta Downloads está grande",
                                    body: "Downloads ocupa \(formatBytes(d)). Abra Grandes e antigos no FileDiet para ver o que dá para tirar."))
        }
        if ready(.memoryPressure), let since = i.pressureHighSince, now.timeIntervalSince(since) >= sustainedPressure {
            out.append(AlertMessage(kind: .memoryPressure, title: "Memória sob pressão",
                                    body: "O Mac está há alguns minutos com pouca memória disponível. Feche apps que não está usando."))
        }
        return out
    }
}
