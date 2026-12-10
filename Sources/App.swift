import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct FileDietApp: App {
    @StateObject private var analysis = Analysis()

    var body: some Scene {
        WindowGroup("FileDiet") {
            ContentView(analysis: analysis)
                .frame(minWidth: 640, minHeight: 480)
        }
        .windowResizability(.contentMinSize)
    }
}

struct ContentView: View {
    @ObservedObject var analysis: Analysis

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if analysis.results.isEmpty && !analysis.running {
                ContentUnavailableView("Nenhuma análise ainda", systemImage: "internaldrive",
                                       description: Text("Clique em Analisar para medir o que ocupa Dados do Sistema. Nada é apagado."))
            } else {
                list
            }
            Divider()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Dados do Sistema").font(.headline)
                if let d = analysis.disk {
                    Text("Disco: \(formatBytes(d.free)) livres de \(formatBytes(d.total))")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Só leitura: nada é apagado.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if analysis.running {
                ProgressView(value: analysis.progress).frame(width: 140)
            }
            Button(analysis.results.isEmpty ? "Analisar" : "Analisar de novo") { analysis.run() }
                .keyboardShortcut("r")
                .disabled(analysis.running)
        }
        .padding(12)
    }

    private var list: some View {
        List {
            ForEach(analysis.results) { m in
                Row(m: m)
            }
            if analysis.finishedAt != nil {
                HStack {
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(.secondary)
                    Text("Snapshots locais do Time Machine")
                    Spacer()
                    Text("\(analysis.snapshots.count)").monospacedDigit()
                    Badge(safety: .careful)
                }
                .help("O macOS não informa o tamanho deles. Ele apaga sozinho quando falta espaço; "
                      + "dá para apagar com tmutil deletelocalsnapshots.")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            if analysis.finishedAt != nil {
                Text("Total: \(formatBytes(analysis.total))").bold()
                Text("Seguro: \(formatBytes(analysis.sum(.safe)))").foregroundStyle(.green)
                Text("Cuidado: \(formatBytes(analysis.sum(.careful)))").foregroundStyle(.orange)
                if analysis.anyPartial {
                    Label("Parcial", systemImage: "lock")
                        .foregroundStyle(.secondary)
                        .help("Algumas pastas não puderam ser lidas. Dê Acesso Total ao Disco ao FileDiet em "
                              + "Ajustes do Sistema → Privacidade e Segurança para medir tudo.")
                }
                Spacer()
                Text(String(format: "%.1f s", analysis.seconds)).foregroundStyle(.secondary)
                Button("Exportar…", action: export)
            } else {
                Spacer()
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        let day = (analysis.finishedAt ?? Date()).formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "filediet-\(day).md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? analysis.markdown().write(to: url, atomically: true, encoding: .utf8)
    }
}

struct Row: View {
    let m: Measured

    var body: some View {
        if m.parts.isEmpty {
            line
        } else {
            DisclosureGroup {
                ForEach(m.parts) { p in
                    HStack {
                        Text((p.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(formatBytes(p.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        FinderButton(paths: [p.path])
                    }
                    .font(.callout)
                }
            } label: { line }
        }
    }

    private var line: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(m.target.name)
                    if m.partial {
                        Image(systemName: "lock").foregroundStyle(.secondary)
                            .help("Sem permissão para ler parte desta pasta: o tamanho é parcial.")
                    }
                }
                Text(m.target.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(formatBytes(m.bytes)).monospacedDigit().bold()
                Text("\(m.files) arquivos").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Badge(safety: m.target.safety)
            FinderButton(paths: m.existing)
        }
        .padding(.vertical, 2)
    }
}

struct Badge: View {
    let safety: Safety

    var body: some View {
        Text(safety.label)
            .font(.caption.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
            .frame(width: 78)
    }

    private var color: Color {
        switch safety {
        case .safe: .green
        case .careful: .orange
        case .keep: .gray
        }
    }
}

struct FinderButton: View {
    let paths: [String]

    var body: some View {
        Button {
            NSWorkspace.shared.activateFileViewerSelecting(paths.map { URL(fileURLWithPath: $0) })
        } label: {
            Image(systemName: "folder")
        }
        .buttonStyle(.borderless)
        .help("Mostrar no Finder")
    }
}
