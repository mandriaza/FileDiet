import AppKit
import Darwin
import SwiftUI

// MARK: - Lógica pura (testável)

/// Uma leitura de um processo: tempo de CPU acumulado (ns) e memória.
struct HeavyProcSample: Equatable, Sendable {
    let pid: Int32
    let path: String
    let name: String
    let cpuNanos: UInt64
    let memory: Int64
}

/// Um app (ou processo avulso) com os auxiliares somados.
struct HeavyAppGroup: Identifiable, Equatable, Sendable {
    let key: String            // caminho do .app ou nome do executável
    let name: String
    let bundlePath: String?
    var cpu: Double            // % de um núcleo (pode passar de 100)
    var memory: Int64
    var processCount: Int
    var id: String { key }
}

enum HeavyAppsLogic {
    /// Caminho do .app mais externo que contém o executável, ou nil.
    static func bundlePath(forExecutable path: String) -> String? {
        guard let r = path.range(of: ".app/") else { return nil }
        return String(path[path.startIndex..<r.upperBound].dropLast())
    }

    static func appName(forBundlePath p: String) -> String {
        let last = (p as NSString).lastPathComponent
        return last.hasSuffix(".app") ? String(last.dropLast(4)) : last
    }

    /// CPU em % de um núcleo entre duas leituras do mesmo processo.
    static func cpuPercent(previousNanos: UInt64, currentNanos: UInt64, elapsedNanos: UInt64) -> Double {
        guard elapsedNanos > 0, currentNanos >= previousNanos else { return 0 }
        return Double(currentNanos - previousNanos) / Double(elapsedNanos) * 100
    }

    /// Agrupa processos por app dono. `previous` são as leituras anteriores (por pid) para o cálculo de CPU.
    static func group(current: [HeavyProcSample], previous: [Int32: HeavyProcSample],
                      elapsedNanos: UInt64) -> [HeavyAppGroup] {
        var groups: [String: HeavyAppGroup] = [:]
        for s in current {
            let bundle = bundlePath(forExecutable: s.path)
            let key = bundle ?? (s.name.isEmpty ? "pid-\(s.pid)" : s.name)
            let cpu: Double
            if let p = previous[s.pid], p.path == s.path {
                cpu = cpuPercent(previousNanos: p.cpuNanos, currentNanos: s.cpuNanos, elapsedNanos: elapsedNanos)
            } else { cpu = 0 }
            if var g = groups[key] {
                g.cpu += cpu; g.memory += s.memory; g.processCount += 1
                groups[key] = g
            } else {
                groups[key] = HeavyAppGroup(key: key, name: bundle.map(appName(forBundlePath:)) ?? s.name,
                                            bundlePath: bundle, cpu: cpu, memory: s.memory, processCount: 1)
            }
        }
        return Array(groups.values)
    }

    static func top(_ groups: [HeavyAppGroup], byMemory: Bool, limit: Int = 8) -> [HeavyAppGroup] {
        let sorted = groups.sorted {
            byMemory ? ($0.memory, $0.cpu) > ($1.memory, $1.cpu) : ($0.cpu, Double($0.memory)) > ($1.cpu, Double($1.memory))
        }
        return Array(sorted.prefix(limit))
    }

    static let protectedBundleIDs: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.systemuiserver",
        "com.apple.WindowServer", "com.apple.notificationcenterui", "com.apple.controlcenter",
    ]
    static let protectedNames: Set<String> = [
        "finder", "dock", "windowserver", "loginwindow", "systemuiserver", "launchd", "kernel_task",
    ]

    /// Motivo da recusa em encerrar (nil = pode encerrar).
    static func refusalReason(name: String, bundleID: String?, bundlePath: String?,
                              selfBundleID: String?, isUserApp: Bool) -> String? {
        if let b = bundleID, let me = selfBundleID, b == me { return "Este é o próprio FileDiet." }
        if let b = bundleID, protectedBundleIDs.contains(b) { return "App essencial do macOS." }
        if protectedNames.contains(name.lowercased()) { return "Processo essencial do macOS." }
        if let p = bundlePath, p.hasPrefix("/System/") { return "App do sistema." }
        if !isUserApp { return "Não é um app de usuário." }
        return nil
    }
}

// MARK: - Amostragem (libproc)

enum HeavyAppsSampler {
    struct Snapshot: Sendable { let uptimeNanos: UInt64; let procs: [HeavyProcSample] }

    nonisolated(unsafe) private static let timebase: mach_timebase_info_data_t = {
        var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return t
    }()

    static func take() -> Snapshot {
        let now = DispatchTime.now().uptimeNanoseconds
        let cap = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard cap > 0 else { return Snapshot(uptimeNanos: now, procs: []) }
        var pids = [Int32](repeating: 0, count: Int(cap) / MemoryLayout<Int32>.size + 32)
        let got = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<Int32>.size))
        let n = max(0, Int(got) / MemoryLayout<Int32>.size)
        var out: [HeavyProcSample] = []
        let numer = UInt64(timebase.numer), denom = UInt64(max(timebase.denom, 1))
        var pathBuf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        for pid in pids.prefix(n) where pid > 0 {
            var ri = rusage_info_v4()
            let ok = withUnsafeMutablePointer(to: &ri) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard ok == 0 else { continue }
            let len = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
            let path = len > 0 ? String(cString: pathBuf) : ""
            let ticks = ri.ri_user_time &+ ri.ri_system_time
            out.append(HeavyProcSample(pid: pid, path: path,
                                       name: path.isEmpty ? "" : (path as NSString).lastPathComponent,
                                       cpuNanos: ticks / denom * numer + ticks % denom * numer / denom,
                                       memory: Int64(ri.ri_phys_footprint)))
        }
        return Snapshot(uptimeNanos: now, procs: out)
    }
}

// MARK: - Modelo

struct HeavyAppRow: Identifiable {
    let group: HeavyAppGroup
    let icon: NSImage?
    let displayName: String
    let refusal: String?
    var id: String { group.key }
}

@MainActor
final class HeavyAppsModel: ObservableObject {
    @Published private(set) var rows: [HeavyAppRow] = []
    @Published var sortByMemory = false { didSet { rebuild() } }
    @Published private(set) var isLoading = false
    @Published private(set) var message: String?
    /// Apps para os quais já pedimos o encerramento (chave -> quando).
    @Published private(set) var terminating: [String: Date] = [:]

    static let forceDelay: TimeInterval = 5

    private var groups: [HeavyAppGroup] = []
    private var previous: HeavyAppsSampler.Snapshot?
    private var timer: Timer?
    private var busy = false

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate(); timer = nil
    }

    func refresh() {
        guard !busy else { return }
        busy = true
        let prev = previous
        isLoading = rows.isEmpty
        Task.detached(priority: .utility) {
            var base = prev
            if base == nil {
                base = HeavyAppsSampler.take()
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
            let cur = HeavyAppsSampler.take()
            let b = base!
            let elapsed = cur.uptimeNanos &- b.uptimeNanos
            let byPid = Dictionary(b.procs.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
            let g = HeavyAppsLogic.group(current: cur.procs, previous: byPid, elapsedNanos: elapsed)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.previous = cur
                self.groups = g
                self.busy = false
                self.isLoading = false
                self.rebuild()
            }
        }
    }

    private func runningApp(for g: HeavyAppGroup) -> NSRunningApplication? {
        guard let bp = g.bundlePath else { return nil }
        return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == bp }
    }

    private func rebuild() {
        let top = HeavyAppsLogic.top(groups, byMemory: sortByMemory)
        let me = Bundle.main.bundleIdentifier
        rows = top.map { g in
            let app = runningApp(for: g)
            var icon = app?.icon
            if icon == nil, let bp = g.bundlePath { icon = NSWorkspace.shared.icon(forFile: bp) }
            let refusal = HeavyAppsLogic.refusalReason(
                name: g.name, bundleID: app?.bundleIdentifier, bundlePath: g.bundlePath, selfBundleID: me,
                isUserApp: app?.activationPolicy == .regular)
            return HeavyAppRow(group: g, icon: icon, displayName: app?.localizedName ?? g.name, refusal: refusal)
        }
        // Esquece pedidos de apps que já fecharam.
        for k in terminating.keys where !groups.contains(where: { $0.key == k }) { terminating[k] = nil }
    }

    func canForce(_ row: HeavyAppRow, now: Date = Date()) -> Bool {
        guard let t = terminating[row.id] else { return false }
        return now.timeIntervalSince(t) >= Self.forceDelay
    }

    func quit(_ row: HeavyAppRow) {
        guard row.refusal == nil, let app = runningApp(for: row.group) else { return }
        guard FileOps.confirm(title: "Encerrar \(row.displayName)?",
                              message: "O app será pedido para fechar normalmente. Trabalho não salvo pode ser perdido se ele não perguntar antes.",
                              button: "Encerrar") else { return }
        message = nil
        _ = app.terminate()
        terminating[row.id] = Date()
        // Reavalia depois do prazo para mostrar "Forçar encerramento" se o app continuar aberto.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((Self.forceDelay + 0.2) * 1_000_000_000))
            self?.objectWillChange.send()
            self?.refresh()
        }
        refresh()
    }

    func forceQuit(_ row: HeavyAppRow) {
        guard row.refusal == nil, canForce(row), let app = runningApp(for: row.group) else {
            terminating[row.id] = nil; return
        }
        guard FileOps.confirm(title: "Forçar o encerramento de \(row.displayName)?",
                              message: "O app não respondeu ao pedido para fechar. Forçar o encerramento descarta qualquer trabalho não salvo nele.",
                              button: "Forçar encerramento") else { return }
        _ = app.forceTerminate()
        terminating[row.id] = nil
        message = "Encerramento forçado pedido para \(row.displayName)."
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            self?.refresh()
        }
    }
}
