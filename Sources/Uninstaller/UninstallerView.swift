import AppKit
import SwiftUI

struct UninstallerView: View {
    @ObservedObject var model: UninstallerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ModuleHeader(module: .uninstaller,
                         subtitle: "Remova apps por completo, junto com o que eles deixam em ~/Library.")
            HStack {
                Picker(selection: $model.section) {
                    ForEach(UninstallerSection.allCases) { Text($0.title).tag($0) }
                } label: { EmptyView() }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                Spacer()
            }
            switch model.section {
            case .apps:
                UninstallerToolbar(model: model)
                HStack(alignment: .top, spacing: 14) {
                    UninstallerAppList(model: model)
                        .frame(width: 340)
                    UninstallerDetail(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            case .extensions:
                ExtensionsPane(model: model.extensions)
            case .history:
                RemovalHistoryPane(model: model.history)
            }
        }
        .padding(24)
        .task { await model.loadIfNeeded() }
        .task(id: model.section) {
            switch model.section {
            case .apps: break
            case .extensions: await model.extensions.loadIfNeeded()
            case .history: await model.history.reload()
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in
            model.objectWillChange.send()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in
            model.objectWillChange.send()
        }
    }
}

// MARK: - Formatação

enum UninstallerFormat {
    static let locale = Locale(identifier: "pt_BR")

    static func date(_ d: Date) -> String {
        d.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
    }

    static func relative(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: Date())
    }

    static func lastUsed(_ d: Date?) -> String {
        guard let d else { return "Uso não registrado" }
        return "Usado \(relative(d))"
    }

    static func isStale(_ d: Date?) -> Bool {
        guard let d, let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: Date()) else { return false }
        return d < cutoff
    }
}

// MARK: - Barra de ferramentas

struct UninstallerToolbar: View {
    @ObservedObject var model: UninstallerModel

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Buscar app ou bundle id", text: $model.query)
                    .textFieldStyle(.plain)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .accessibilityLabel("Limpar busca").help("Limpar busca")
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Design.Radius.l, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
            .frame(maxWidth: 300)

            Picker("Ordenar", selection: $model.sort) {
                ForEach(UninstallerSort.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()

            Toggle(isOn: $model.onlyUnused) {
                Label("Sem uso há 6+ meses", systemImage: "moon.zzz")
            }
            .toggleStyle(.button)
            .help("Mostra só os apps cujo último uso registrado foi há mais de seis meses")

            Spacer()

            if model.loading {
                ProgressView().controlSize(.small)
                Text("Procurando apps…").font(.callout).foregroundStyle(.secondary)
            } else if model.sizingTotal > 0 && model.sizingDone < model.sizingTotal {
                ProgressView(value: Double(model.sizingDone), total: Double(model.sizingTotal))
                    .frame(width: 110)
                    .tint(Theme.green)
                Text("Medindo \(model.sizingDone) de \(model.sizingTotal)")
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }

            Button { Task { await model.reload() } } label: { Image(systemName: "arrow.clockwise") }
                .help("Procurar apps de novo")
                .disabled(model.loading || model.busy)
        }
    }
}

// MARK: - Lista de apps

struct UninstallerAppList: View {
    @ObservedObject var model: UninstallerModel

    var body: some View {
        let apps = model.visibleApps
        VStack(spacing: 0) {
            orphanEntry
                .padding(8)
            Divider().opacity(0.4)
            if !model.loaded {
                Spacer()
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Procurando apps…").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            } else if apps.isEmpty {
                Spacer()
                VStack(spacing: 6) {
                    Image(systemName: "tray").font(.title).foregroundStyle(.secondary)
                    Text(model.onlyUnused ? "Nenhum app parado há mais de 6 meses." : "Nenhum app encontrado.")
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(apps) { app in
                            UninstallerAppRow(model: model, app: app,
                                              selected: model.selection == .app(app.path))
                        }
                    }
                    .padding(8)
                }
            }
            Divider().opacity(0.4)
            HStack {
                Text("\(apps.count) de \(model.apps.count) apps")
                Spacer()
                Text(formatBytes(model.totalAppsSize)).monospacedDigit()
            }
            .font(.caption).foregroundStyle(.secondary)
            .padding(.horizontal, 14).padding(.vertical, 8)
        }
        .widgetCard(tint: Theme.green, tintOpacity: 0.06)
    }

    private var orphanEntry: some View {
        let selected = model.selection == .orphans
        return Button { model.select(.orphans) } label: {
            HStack(spacing: 10) {
                TintedSquareIcon(symbol: "questionmark.folder.fill", tint: Color(red: 1.0, green: 0.62, blue: 0.2), size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Sobras órfãs").font(.body.weight(.medium))
                    Text("Restos de apps que já foram apagados").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(8)
            .contentShape(Rectangle())
            .background(selected ? Theme.green.opacity(0.16) : Color.primary.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: Design.Radius.l, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct UninstallerAppRow: View {
    @ObservedObject var model: UninstallerModel
    let app: UninstallerApp
    let selected: Bool

    var body: some View {
        Button { model.select(.app(app.path)) } label: {
            HStack(spacing: 10) {
                Image(nsImage: model.icon(for: app.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(app.name).font(.body.weight(.medium)).lineLimit(1)
                        if app.protectionReason != nil {
                            Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                        }
                        if app.fromAppStore {
                            Image(systemName: "bag.fill").font(.caption2).foregroundStyle(Theme.teal)
                                .help("Instalado pela App Store")
                        }
                    }
                    Text(UninstallerFormat.lastUsed(app.lastUsed))
                        .font(.caption)
                        .foregroundStyle(UninstallerFormat.isStale(app.lastUsed) ? AnyShapeStyle(.orange)
                                                                                    : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let s = app.size {
                    Text(formatBytes(s)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.mini)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 7)
            .contentShape(Rectangle())
            .background(selected ? Theme.green.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: Design.Radius.l, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Design.Radius.l, style: .continuous).stroke(selected ? Theme.green.opacity(0.35) : .clear))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Detalhe

struct UninstallerDetail: View {
    @ObservedObject var model: UninstallerModel

    var body: some View {
        VStack(spacing: 12) {
            if let o = model.outcome {
                UninstallerOutcomeBanner(outcome: o) { model.outcome = nil }
            }
            switch model.selection {
            case .orphans?:
                UninstallerOrphansPane(model: model)
            case .app?:
                if let app = model.selectedApp {
                    UninstallerAppPane(model: model, app: app)
                } else {
                    placeholder
                }
            case nil:
                placeholder
            }
        }
    }

    private var placeholder: some View {
        VStack(spacing: 16) {
            LayeredHeroIllustration(module: .uninstaller, satellites: [
                ("folder.fill", Color(red: 0.35, green: 0.55, blue: 1.0)),
                ("archivebox.fill", Color(red: 1.0, green: 0.62, blue: 0.2)),
                ("gearshape.fill", Theme.green),
            ])
            .scaleEffect(0.85).frame(height: 230)
            Text("Escolha um app na lista")
                .font(Design.Typo.metric)
            Text("Você verá o tamanho dele e tudo o que ele guardou em ~/Library antes de decidir.")
                .font(.title3).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetCard(tint: Theme.green, tintOpacity: 0.10)
    }
}

struct UninstallerOutcomeBanner: View {
    let outcome: UninstallerOutcome
    let dismiss: () -> Void

    var body: some View {
        let ok = outcome.failures.isEmpty
        let tint: Color = ok ? Theme.green : .orange
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title2).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(outcome.title).font(.headline)
                if outcome.movedCount > 0 {
                    Text("\(outcome.movedCount) item(ns) na Lixeira · \(formatBytes(outcome.freed)) liberados")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(Array(outcome.failures.prefix(5).enumerated()), id: \.offset) { _, f in
                    Text("Falhou: \(f.name) — \(f.reason)").font(.caption).foregroundStyle(.orange)
                        .lineLimit(2)
                }
                if outcome.failures.count > 5 {
                    Text("e mais \(outcome.failures.count - 5) falha(s)").font(.caption).foregroundStyle(.orange)
                }
                if let h = outcome.hint {
                    Text(h).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
        }
        .padding(16)
        .widgetCard(tint: tint, tintOpacity: 0.18)
    }
}

struct UninstallerNotice: View {
    let symbol: String
    let tint: Color
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
            }
        }
        .padding(12)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
    }
}

struct UninstallerAppPane: View {
    @ObservedObject var model: UninstallerModel
    let app: UninstallerApp

    var body: some View {
        let running = !model.runningInstances(of: app).isEmpty
        let protected = app.protectionReason
        VStack(alignment: .leading, spacing: 14) {
            header

            if let protected {
                UninstallerNotice(symbol: "lock.fill", tint: .gray,
                                  text: "Protegido: \(protected) O FileDiet não desinstala este app.")
            } else {
                if running {
                    UninstallerNotice(symbol: "play.circle.fill", tint: .orange,
                                      text: "\(app.name) está aberto agora. Ele será encerrado antes da desinstalação.",
                                      actionTitle: "Encerrar agora") {
                        Task { _ = await model.quit(app) }
                    }
                }
                if app.ownedByRoot {
                    UninstallerNotice(symbol: "person.badge.key.fill", tint: Theme.teal,
                                      text: "Este app pertence ao administrador do sistema. Se o macOS recusar a "
                                          + "remoção, apague-o pelo Finder e use “Remover só as sobras”.")
                }
                leftoverSection
                resetCard
                actionBar
            }
            if protected != nil { Spacer() }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .widgetCard(tint: Theme.green, tintOpacity: 0.08)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(nsImage: model.icon(for: app.path))
                .resizable().interpolation(.high)
                .frame(width: 84, height: 84)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(app.name).font(Design.Typo.metric)
                    Text("versão \(app.version)").font(.callout).foregroundStyle(.secondary)
                }
                Text(app.bundleID.isEmpty ? "sem bundle id" : app.bundleID)
                    .font(.callout.monospaced()).foregroundStyle(.secondary)
                    .textSelection(.enabled)
                HStack(spacing: 6) {
                    UninstallerChip(symbol: app.fromAppStore ? "bag.fill" : "shippingbox",
                                    text: app.fromAppStore ? "App Store" : "Instalado à parte")
                    UninstallerChip(symbol: "internaldrive",
                                    text: app.size.map { formatBytes($0) + (app.sizePartial ? "+" : "") } ?? "medindo…")
                    UninstallerChip(symbol: "clock",
                                    text: app.lastUsed.map { "Último uso em \(UninstallerFormat.date($0))" }
                                        ?? "Uso não registrado",
                                    warn: UninstallerFormat.isStale(app.lastUsed))
                }
                HStack(spacing: 4) {
                    Text(app.path).font(.caption).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                    FinderButton(paths: [app.path]).controlSize(.small)
                }
            }
            Spacer()
        }
    }

    private var leftoverSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Sobras em ~/Library").font(.headline)
                if !model.leftovers.isEmpty {
                    Text("\(model.leftovers.count)").font(.caption.bold())
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Theme.slate.opacity(0.6), in: Capsule())
                }
                Spacer()
                if !model.leftovers.isEmpty {
                    let all = model.leftovers.allSatisfy { model.isChecked($0.path) }
                    Button(all ? "Desmarcar todas" : "Marcar todas") { model.setAll(model.leftovers, !all) }
                        .buttonStyle(.borderless).font(.callout)
                }
            }
            if model.leftoversLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.regular)
                    Text("Procurando sobras…").font(.headline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.leftovers.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 34)).foregroundStyle(Theme.gradient)
                    Text("Nenhuma sobra encontrada para este app.").font(.headline)
                    Text("Só o app em si ocupa espaço.").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.leftovers) { item in
                            UninstallerLeftoverRow(model: model, item: item)
                        }
                    }
                }
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var resetCard: some View {
        HStack(spacing: 12) {
            TintedSquareIcon(symbol: "arrow.counterclockwise", tint: Theme.teal, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("Resetar \(app.name)").font(.callout.weight(.semibold))
                Text("Move para a Lixeira só as configurações e os dados do app, mantendo o app instalado. "
                     + "Ele perde as configurações e volta ao estado de primeira abertura.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Resetar…") { Task { await model.reset(app) } }
                .disabled(model.busy || model.leftoversLoading)
        }
        .padding(14)
        .background(Theme.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
    }

    private var actionBar: some View {
        let leftoverBytes = model.checkedSize(in: model.leftovers)
        let count = model.leftovers.filter { model.isChecked($0.path) }.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Total a liberar").font(.caption).foregroundStyle(.secondary)
                Text(formatBytes((app.size ?? 0) + leftoverBytes))
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.gradient)
                Text("App + \(count) sobra(s) marcada(s) · \(formatBytes(leftoverBytes)) em sobras")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.busy { ProgressView().controlSize(.small) }
            Button("Remover só as sobras") { Task { await model.uninstall(app, includeApp: false) } }
                .controlSize(.large)
                .disabled(model.busy || count == 0 || model.leftoversLoading)
            Button { Task { await model.uninstall(app, includeApp: true) } } label: {
                Label("Desinstalar", systemImage: "trash")
            }
            .primaryActionStyle()
            .disabled(model.busy || model.leftoversLoading)
            .opacity(model.busy || model.leftoversLoading ? 0.5 : 1)
        }
        .padding(.top, 4)
    }
}

struct UninstallerChip: View {
    let symbol: String
    let text: String
    var warn = false

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background((warn ? Color.orange : Theme.slate).opacity(warn ? 0.18 : 0.45), in: Capsule())
            .foregroundStyle(warn ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
    }
}

struct UninstallerLeftoverRow: View {
    @ObservedObject var model: UninstallerModel
    let item: UninstallerLeftover

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { model.isChecked(item.path) },
                                     set: { model.setChecked(item.path, $0) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
            TintedSquareIcon(symbol: Self.symbol(item.kind), tint: Theme.teal, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.callout).lineLimit(1).truncationMode(.middle)
                Text("\(item.kind) · \(item.reason)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if item.safety != .safe { SafetyBadge(safety: item.safety) }
            Text(formatBytes(item.size)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .frame(minWidth: 70, alignment: .trailing)
            FinderButton(paths: [item.path])
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .help(item.path)
    }

    static func symbol(_ kind: String) -> String {
        switch kind {
        case "Application Support": "folder.fill"
        case "Caches": "archivebox"
        case "Preferences": "slider.horizontal.3"
        case "Containers", "Group Containers": "shippingbox"
        case "Saved Application State": "rectangle.stack"
        case "Logs": "doc.text"
        case "HTTPStorages", "Cookies", "WebKit": "globe"
        case "LaunchAgents": "bolt.fill"
        case "Application Scripts": "applescript"
        default: "doc"
        }
    }
}

// MARK: - Sobras órfãs

struct UninstallerOrphansPane: View {
    @ObservedObject var model: UninstallerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                TintedSquareIcon(symbol: "questionmark.folder.fill", tint: Color(red: 1.0, green: 0.62, blue: 0.2), size: 60)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sobras órfãs").font(Design.Typo.metric)
                    Text("Pastas em Containers e Application Support com o identificador de um app que não está "
                         + "mais instalado. Confira cada uma: algumas podem ser de ferramentas instaladas fora da "
                         + "pasta Aplicativos. Nada vem marcado.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button { Task { model.orphansLoaded = false; await model.loadOrphans() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Procurar de novo")
                .disabled(model.orphansLoading || model.busy)
            }

            if model.orphansLoading || !model.orphansLoaded {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.regular)
                    Text("Procurando sobras órfãs…").font(.headline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.orphans.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 34)).foregroundStyle(Theme.gradient)
                    Text("Nenhuma sobra órfã encontrada.").font(.headline)
                    Text("Seu ~/Library está em ordem.").font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.orphans) { item in
                            UninstallerLeftoverRow(model: model, item: item)
                        }
                    }
                }
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
            }

            let count = model.orphans.filter { model.isChecked($0.path) }.count
            HStack {
                Text("\(count) marcada(s) · \(formatBytes(model.checkedSize(in: model.orphans)))")
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button { Task { await model.removeOrphans() } } label: {
                    Label("Remover selecionadas", systemImage: "trash")
                }
                .primaryActionStyle()
                .disabled(model.busy || count == 0)
                .opacity(model.busy || count == 0 ? 0.5 : 1)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .widgetCard(tint: Color(red: 1.0, green: 0.62, blue: 0.2), tintOpacity: 0.08)
    }
}
