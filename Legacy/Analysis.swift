import Foundation

func formatBytes(_ b: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
}

/// Estado da análise, compartilhado com a interface.
@MainActor
final class Analysis: ObservableObject {
    @Published private(set) var results: [Measured] = []
    @Published private(set) var running = false
    @Published private(set) var progress = 0.0
    @Published private(set) var snapshots: [String] = []
    @Published private(set) var disk: (total: Int64, free: Int64)?
    @Published private(set) var finishedAt: Date?
    @Published private(set) var seconds = 0.0

    var total: Int64 { results.reduce(0) { $0 + $1.bytes } }
    var anyPartial: Bool { results.contains { $0.partial } }

    func sum(_ s: Safety) -> Int64 {
        results.filter { $0.target.safety == s }.reduce(0) { $0 + $1.bytes }
    }

    func run() {
        guard !running else { return }
        running = true
        progress = 0
        results = []
        let targets = Catalog.all
        let start = Date()

        Task {
            disk = await Task.detached { Scanner.disk() }.value
            async let snaps = Task.detached { Scanner.localSnapshots() }.value

            await withTaskGroup(of: Measured.self) { group in
                for t in targets { group.addTask { Scanner.measure(t) } }
                var done = 0
                for await m in group {
                    done += 1
                    progress = Double(done) / Double(targets.count)
                    if !m.existing.isEmpty { results.append(m) }
                    results.sort { $0.bytes > $1.bytes }
                }
            }
            snapshots = await snaps
            seconds = Date().timeIntervalSince(start)
            finishedAt = Date()
            running = false
        }
    }

    /// Relatório em Markdown com o que foi medido.
    func markdown() -> String {
        let date = (finishedAt ?? Date()).formatted(date: .abbreviated, time: .shortened)
        var s = "# FileDiet — relatório de \(date)\n\n"
        if let d = disk {
            s += "Disco: \(formatBytes(d.free)) livres de \(formatBytes(d.total)).\n\n"
        }
        s += "| Item | Tamanho | Arquivos | Segurança | Observação |\n|---|---:|---:|---|---|\n"
        for m in results {
            let note = m.partial ? "parcial (sem permissão em parte)" : ""
            s += "| \(m.target.name) | \(formatBytes(m.bytes)) | \(m.files) | \(m.target.safety.label) | \(note) |\n"
        }
        s += "\n**Total medido:** \(formatBytes(total)) — seguro: \(formatBytes(sum(.safe))), "
        s += "cuidado: \(formatBytes(sum(.careful))), não mexer: \(formatBytes(sum(.keep))).\n\n"
        s += "Snapshots locais do Time Machine: \(snapshots.count)\n"
        for n in snapshots { s += "- \(n)\n" }
        for m in results where !m.parts.isEmpty {
            s += "\n## \(m.target.name)\n\n"
            for p in m.parts { s += "- \(formatBytes(p.bytes)) — `\(p.path)`\n" }
        }
        return s
    }
}
