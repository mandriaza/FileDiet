import AppKit
import SwiftUI

// MARK: - Mensagem curta

private struct ExtrasMessage: View {
    let text: String
    let isError: Bool
    let dismiss: () -> Void

    var body: some View {
        let tint: Color = isError ? .orange : Theme.green
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(tint)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: Design.Radius.m))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.m).stroke(tint.opacity(0.3)))
    }
}

// MARK: - Extensões

struct ExtensionsPane: View {
    @ObservedObject var model: ExtensionsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            toolbar
            if let m = model.message {
                ExtrasMessage(text: m, isError: model.messageIsError) { model.message = nil }
            }
            let running = model.runningBrowsers
            if !running.isEmpty {
                UninstallerNotice(symbol: "exclamationmark.circle.fill", tint: .orange,
                                  text: "\(running.joined(separator: ", ")) \(running.count == 1 ? "está aberto" : "estão abertos"). "
                                      + "Uma extensão removida só some depois de reiniciar o navegador.")
            }
            content
            footer
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Buscar extensão ou dono", text: $model.query).textFieldStyle(.plain)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .accessibilityLabel("Limpar busca").help("Limpar busca")
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.s))
            .frame(maxWidth: 300)

            Picker("Tipo", selection: $model.filter) {
                Text("Todos os tipos").tag(ExtensionKind?.none)
                ForEach(ExtensionKind.allCases) { k in
                    Text("\(k.shortTitle) (\(model.count(k)))").tag(ExtensionKind?.some(k))
                }
            }
            .pickerStyle(.menu).fixedSize()

            Spacer()
            if model.loading || model.busy { ProgressView().controlSize(.small) }
            Button { Task { await model.reload() } } label: { Image(systemName: "arrow.clockwise") }
                .help("Procurar de novo")
                .disabled(model.loading || model.busy)
        }
    }

    @ViewBuilder private var content: some View {
        let list = model.visible
        if !model.loaded {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
        } else if list.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "puzzlepiece.extension").font(.title).foregroundStyle(.secondary)
                Text("Nenhuma extensão encontrada.").font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2, pinnedViews: []) {
                    ForEach(ExtensionKind.allCases) { kind in
                        let group = list.filter { $0.kind == kind }
                        if !group.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: kind.symbol).foregroundStyle(Theme.teal)
                                Text(kind.title).font(.subheadline.weight(.semibold))
                                Text("\(group.count)").font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 2)
                            ForEach(group) { item in ExtensionRow(model: model, item: item) }
                        }
                    }
                }
                .padding(8)
            }
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
        }
    }

    private var footer: some View {
        let list = model.visible
        let removable = list.filter(\.removable)
        return HStack {
            Text("\(list.count) item(ns) · \(formatBytes(list.reduce(0) { $0 + $1.size }))")
            Spacer()
            Text("\(removable.count) podem ser removidos aqui")
        }
        .font(.caption).foregroundStyle(.secondary)
    }
}

struct ExtensionRow: View {
    @ObservedObject var model: ExtensionsModel
    let item: ExtensionItem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.kind.symbol)
                .foregroundStyle(Theme.teal)
                .frame(width: 30, height: 30)
                .background(Theme.green.opacity(0.1), in: RoundedRectangle(cornerRadius: Design.Radius.xs))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name).font(.body.weight(.medium)).lineLimit(1).truncationMode(.tail)
                    if let v = item.version { Text(v).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    if !item.removable {
                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                            .help(item.note ?? "Só informativo")
                    }
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 6)
            if item.kind == .browser, model.isBrowserRunning(item) {
                Text("navegador aberto").font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.orange.opacity(0.18), in: Capsule()).foregroundStyle(.orange)
                    .help("A extensão só some ao reiniciar o navegador")
            }
            Text(formatBytes(item.size)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .frame(minWidth: 62, alignment: .trailing)
            FinderButton(paths: [item.path])
            if item.removable {
                Button { model.trash(item) } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless)
                    .help("Mover para a Lixeira")
                    .disabled(model.busy)
            } else {
                Image(systemName: "trash").foregroundStyle(.quaternary)
                    .help(item.note ?? "Não pode ser removido daqui")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .help(item.path)
    }

    private var subtitle: String {
        var parts = ["Dono: \(item.owner)"]
        if let d = item.detail, item.kind == .browser { parts.append(d) }
        else if !item.removable, let n = item.note { parts.append(n) }
        else if let d = item.detail { parts.append(d) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Histórico

struct RemovalHistoryPane: View {
    @ObservedObject var model: RemovalLogModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tudo o que o Desinstalador moveu para a Lixeira. Itens que ainda estão lá podem voltar ao lugar de origem.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { Task { await model.reload() } } label: { Image(systemName: "arrow.clockwise") }
                    .help("Atualizar")
            }
            if let m = model.message {
                ExtrasMessage(text: m, isError: model.messageIsError) { model.message = nil }
            }
            if !model.loaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
            } else if model.entries.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath").font(.title).foregroundStyle(.secondary)
                    Text("Nenhuma remoção registrada ainda.").font(.callout).foregroundStyle(.secondary)
                    Text("Desinstalações, resets e extensões removidas aparecem aqui.")
                        .font(.caption).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(model.entries) { e in RemovalEntryCard(model: model, entry: e) }
                    }
                    .padding(10)
                }
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
            }
            Text("\(model.entries.count) registro(s) · guarda os 200 mais recentes")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct RemovalEntryCard: View {
    @ObservedObject var model: RemovalLogModel
    let entry: RemovalEntry
    var body: some View {
        let expanded = model.expanded.contains(entry.id)
        let back = entry.paths.filter { model.isInTrash(entry, $0) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: entry.kind?.symbol ?? "trash")
                    .foregroundStyle(Theme.teal)
                    .frame(width: 30, height: 30)
                    .background(Theme.green.opacity(0.1), in: RoundedRectangle(cornerRadius: Design.Radius.xs))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(entry.app).font(.body.weight(.semibold)).lineLimit(1)
                        Text(entry.kind?.title ?? entry.action).font(.caption)
                            .padding(.horizontal, 7).padding(.vertical, 1)
                            .background(Theme.slate.opacity(0.5), in: Capsule())
                    }
                    Text("\(RemovalFormat.date(entry.date)) · \(entry.paths.count) item(ns) · \(formatBytes(entry.bytes))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if back.isEmpty {
                    Text("Não está mais na Lixeira").font(.caption).foregroundStyle(.tertiary)
                } else {
                    Button { model.restoreAll(entry) } label: {
                        Label(entry.paths.count > 1 ? "Colocar tudo de volta" : "Colocar de volta",
                              systemImage: "arrow.uturn.backward")
                    }
                    .controlSize(.small)
                }
                Button { model.toggleExpanded(entry) } label: {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
                .help(expanded ? "Ocultar caminhos" : "Ver caminhos")
            }
            if expanded {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(entry.paths, id: \.self) { p in
                        HStack(spacing: 8) {
                            Text(p).font(.caption.monospaced()).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 6)
                            if model.isInTrash(entry, p) {
                                Button("Colocar de volta") { model.restore(entry, path: p) }
                                    .controlSize(.small)
                            }
                        }
                    }
                }
                .padding(.leading, 40)
            }
        }
        .padding(10)
        .background(Theme.background.opacity(0.5), in: RoundedRectangle(cornerRadius: Design.Radius.m))
    }
}

enum RemovalFormat {
    static func date(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(Locale(identifier: "pt_BR")))
    }
}

// MARK: - SelfTest

extension UninstallerModel {
    /// Só para o SelfTest. Extensões: varredura real, somente leitura. Histórico: dados de mentira.
    static func demo(_ section: UninstallerSection) -> UninstallerModel {
        let log = RemovalLogModel(url: FileManager.default.temporaryDirectory.appendingPathComponent("filediet-demo-removals.json"))
        let m = UninstallerModel(history: log)
        m.section = section
        switch section {
        case .extensions:
            m.extensions.loadNow()
        case .history:
            let now = Date()
            let list = [
                RemovalEntry(date: now.addingTimeInterval(-600), app: "Exemplo Editor", action: .uninstall,
                             paths: ["/Applications/Exemplo Editor.app", "/Users/voce/Library/Application Support/Exemplo Editor",
                                     "/Users/voce/Library/Caches/com.exemplo.editor"], bytes: 812_000_000),
                RemovalEntry(date: now.addingTimeInterval(-86_400 * 2), app: "Player de Vídeo", action: .reset,
                             paths: ["/Users/voce/Library/Preferences/com.exemplo.player.plist",
                                     "/Users/voce/Library/Caches/com.exemplo.player"], bytes: 148_000_000),
                RemovalEntry(date: now.addingTimeInterval(-86_400 * 5), app: "Bloqueador de Anúncios", action: .extension,
                             paths: ["/Users/voce/Library/Application Support/Google/Chrome/Default/Extensions/abcdefghijklmnopabcdefghijklmnop"],
                             bytes: 3_400_000),
                RemovalEntry(date: now.addingTimeInterval(-86_400 * 9), app: "Sobras órfãs", action: .leftovers,
                             paths: ["/Users/voce/Library/Containers/com.antigo.app"], bytes: 52_000_000),
            ]
            log.loadDemo(list, inTrash: [(0, 0), (0, 1), (0, 2), (1, 0), (1, 1)])
            log.message = "“Exemplo Editor.app” não voltou: já existe algo no local original."
            log.messageIsError = true
        case .apps:
            break
        }
        return m
    }
}
