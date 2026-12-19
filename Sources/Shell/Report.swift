import AppKit
import UniformTypeIdentifiers

/// Relatório em Markdown do que o FileDiet já mediu nesta sessão (Arquivo › Exportar relatório…).
/// Só leitura: junta o disco, a Limpeza, Grandes e antigos e Duplicados; módulos não medidos ficam de fora.
@MainActor
enum Report {
    static func markdown(_ m: AppModels, now: Date = Date()) -> String {
        let date = now.formatted(date: .long, time: .shortened)
        var out = ["# Relatório do FileDiet", "", "Gerado em \(date).", ""]
        if let d = DiskUsage.disk() {
            out += ["## Disco", "",
                    "- Livre: **\(formatBytes(d.free))** de \(formatBytes(d.total))",
                    "- Usado: \(formatBytes(d.total - d.free))", ""]
        }
        // Só o que pode ser limpo: categorias informativas (swap, Application Support) não entram na soma.
        let cats = m.cleanup.categories.filter { $0.selectable && $0.cleanableBytes > 0 }
        var measured = false
        if m.cleanup.hasResults && !cats.isEmpty {
            measured = true
            out += ["## Limpeza", "", "| Categoria | Pode ser limpo | Arquivos |", "|---|---:|---:|"]
            for c in cats.sorted(by: { $0.cleanableBytes > $1.cleanableBytes }) {
                out.append("| \(c.target.name) | \(formatBytes(c.cleanableBytes))\(c.partial ? "+" : "") | \(c.files.formatted()) |")
            }
            out += ["", "Total: **\(formatBytes(cats.reduce(0) { $0 + $1.cleanableBytes }))**", ""]
        }
        let large = m.largeFiles.items.sorted { $0.size > $1.size }.prefix(25)
        if !large.isEmpty {
            measured = true
            out += ["## Grandes e antigos", "", "| Arquivo | Tamanho | Último acesso |", "|---|---:|---|"]
            for i in large {
                let when = i.accessed?.formatted(date: .abbreviated, time: .omitted) ?? "—"
                out.append("| `\(tilde(i.path))` | \(formatBytes(i.size)) | \(when) |")
            }
            out.append("")
        }
        let groups = m.duplicates.fileGroups.sorted { $0.reclaimable > $1.reclaimable }.prefix(20)
        if !groups.isEmpty {
            measured = true
            let total = m.duplicates.fileGroups.reduce(0) { $0 + $1.reclaimable }
            out += ["## Duplicados", "", "\(m.duplicates.fileGroups.count) grupos; \(formatBytes(total)) liberáveis.", ""]
            for g in groups {
                out.append("- **\(g.keeper.name)** (\(g.files.count) cópias, \(formatBytes(g.reclaimable)) liberáveis)")
                for f in g.files { out.append("  - `\(tilde(f.path))`\(f.path == g.keeper.path ? " (manter)" : "")") }
            }
            out.append("")
        }
        if !measured {
            out += ["Nada medido ainda: rode o Escaneamento rápido, Grandes e antigos ou Duplicados antes de exportar.", ""]
        }
        return out.joined(separator: "\n")
    }

    private static func tilde(_ p: String) -> String { CleanupScanner.tilde(p) }

    /// Pergunta onde salvar e grava o arquivo.
    static func export(_ m: AppModels) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = "Relatório FileDiet \(Date().formatted(.iso8601.year().month().day())).md"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try markdown(m).write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            let a = NSAlert(); a.messageText = "Não foi possível salvar o relatório"
            a.informativeText = error.localizedDescription; a.runModal()
        }
    }
}
