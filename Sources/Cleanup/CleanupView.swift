import SwiftUI

struct CleanupView: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                ModuleHeader(module: .cleanup,
                             subtitle: "Caches, logs e restos que ocupam espaço sem necessidade.")
                if model.hasResults || model.isCleaning { CleanupControlBar(model: model) }
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)

            if !model.hasResults {
                CleanupEmptyState(model: model)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if let r = model.report { CleanupReportBanner(report: r, dismiss: model.dismissReport) }
                        if model.needsFullDiskAccess { CleanupAccessBanner(model: model) }
                        CleanupSummaryStrip(model: model)
                        ForEach(model.categories) { c in
                            CleanupCategoryCard(model: model, category: c)
                        }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 18)
                }
                CleanupFooter(model: model)
            }
        }
        .disabled(model.isCleaning)
    }
}

// MARK: - Barra de controle

struct CleanupControlBar: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        HStack(spacing: 14) {
            if model.isScanning {
                ProgressView(value: model.progress).tint(Theme.green).frame(maxWidth: 260)
                Text(model.status).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button("Cancelar") { model.cancelScan() }
            } else if model.isCleaning {
                ProgressView().controlSize(.small)
                Text("Limpando… não feche o app.").font(.callout).foregroundStyle(.secondary)
                Spacer()
            } else {
                if let at = model.scannedAt {
                    Label("Escaneado \(at.formatted(date: .omitted, time: .shortened)) · "
                          + String(format: "%.1f s", model.scanSeconds), systemImage: "checkmark.circle")
                        .font(.callout).foregroundStyle(.secondary)
                } else if !model.status.isEmpty {
                    Text(model.status).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.scan() } label: {
                    Label(model.hasResults ? "Escanear de novo" : "Escanear", systemImage: "magnifyingglass")
                }
                .primaryActionStyle()
                .keyboardShortcut("r")
            }
        }
        .frame(minHeight: 40)
    }
}

struct CleanupEmptyState: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            LayeredHeroIllustration(module: .cleanup, satellites: [
                ("doc.text.fill", Color(red: 0.35, green: 0.55, blue: 1.0)),
                ("archivebox.fill", Color(red: 1.0, green: 0.62, blue: 0.2)),
                ("trash.fill", Theme.green),
                ("hammer.fill", Color(red: 0.7, green: 0.45, blue: 0.95)),
            ])
            if model.isScanning {
                VStack(spacing: 12) {
                    Text("Procurando o que pode ser limpo…")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    ProgressView(value: model.progress).tint(Theme.green).frame(width: 320)
                    Text(model.status).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: 460)
                    Button("Cancelar") { model.cancelScan() }
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 8) {
                    Text("Libere espaço sem medo")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("Caches, logs, temporários e restos do Xcode. Nada é apagado sem a sua confirmação.")
                        .font(.title3).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 480)
                    if !model.status.isEmpty {
                        Text(model.status).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Button { model.scan() } label: {
                    Label("Escanear", systemImage: "magnifyingglass")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 22).padding(.vertical, 6)
                }
                .primaryActionStyle()
                .keyboardShortcut("r")
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 24)
    }
}

// MARK: - Faixas de aviso e resumo

struct CleanupReportBanner: View {
    let report: CleanupReport
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: report.failures.isEmpty ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(report.failures.isEmpty ? Theme.green : .orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Limpeza concluída: \(formatBytes(report.total))").font(.headline)
                    ForEach(Self.lines(report), id: \.self) { line in
                        Text(line).font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless).help("Fechar")
            }
            if !report.failures.isEmpty {
                DisclosureGroup("\(report.failures.count) \(report.failures.count == 1 ? "item não pôde ser limpo" : "itens não puderam ser limpos")") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(report.failures.prefix(40)) { f in
                            HStack(alignment: .firstTextBaseline) {
                                Text(CleanupScanner.tilde(f.path)).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(f.reason).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .font(.caption)
                        }
                        if report.failures.count > 40 {
                            Text("e mais \(report.failures.count - 40)…").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.callout)
            }
        }
        .padding(18)
        .widgetCard(tint: report.failures.isEmpty ? Theme.green : .orange, tintOpacity: 0.18)
    }

    static func lines(_ r: CleanupReport) -> [String] {
        var out: [String] = []
        if r.movedCount > 0 {
            out.append("\(formatBytes(r.movedBytes)) movidos para a Lixeira (\(r.movedCount) itens). "
                       + "Esvazie a Lixeira para liberar o espaço de vez.")
        }
        if r.deletedCount > 0 {
            out.append("\(formatBytes(r.deletedBytes)) apagados de vez da Lixeira (\(r.deletedCount) itens).")
        }
        if r.adminCount > 0 {
            out.append("\(formatBytes(r.adminBytes)) de arquivos de sistema apagados de vez como administrador "
                       + "(\(r.adminCount) itens).")
        }
        if r.adminCanceled {
            out.append("Senha de administrador não informada: \(r.adminCanceledCount == 1 ? "1 item de sistema ficou" : "\(r.adminCanceledCount) itens de sistema ficaram") como estava.")
        }
        if r.simctlRan {
            out.append("Simuladores indisponíveis removidos: \(formatBytes(r.simctlFreed)).")
        }
        if out.isEmpty { out.append("Nada foi removido.") }
        return out
    }
}

struct CleanupAccessBanner: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Algumas pastas não puderam ser lidas").font(.headline)
                Text("Dê Acesso Total ao Disco ao FileDiet para medir tudo (por exemplo, a Lixeira). "
                     + "O FileDiet escaneia de novo sozinho quando o acesso chegar.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Liberar acesso") { model.openFullDiskAccessSettings() }
        }
        .padding(16)
        .widgetCard(tint: .orange, tintOpacity: 0.18)
    }
}

struct CleanupSummaryStrip: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        HStack(spacing: 12) {
            CleanupStat(title: "Pode ser limpo", value: formatBytes(model.junkBytes),
                        symbol: "sparkles", tint: Theme.teal)
            CleanupStat(title: "Seguro de apagar", value: formatBytes(model.safeBytes),
                        symbol: "checkmark.shield.fill", tint: Theme.green)
            if let d = model.disk {
                CleanupStat(title: "Espaço livre", value: formatBytes(d.free),
                            symbol: "internaldrive.fill", tint: Color(red: 0.35, green: 0.55, blue: 1.0))
            }
            CleanupStat(title: "Snapshots locais", value: model.snapshots.map { "\($0.count)" } ?? "—",
                        symbol: "clock.arrow.circlepath", tint: Color(red: 0.7, green: 0.45, blue: 0.95))
                .help("Cópias locais do Time Machine. O macOS as apaga sozinho quando precisa de espaço; "
                      + "aqui é só informativo.")
        }
        .padding(.bottom, 6)
    }
}

struct CleanupStat: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TintedSquareIcon(symbol: symbol, tint: tint, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(title).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .widgetCard(tint: tint)
        .help(title)
    }
}

// MARK: - Categorias

struct CleanupCheckbox: View {
    let state: CleanupCheckState
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(state == .off ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(Theme.green))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }

    private var symbol: String {
        switch state {
        case .on: "checkmark.square.fill"
        case .mixed: "minus.square.fill"
        case .off: "square"
        }
    }
}

struct CleanupCategoryCard: View {
    @ObservedObject var model: CleanupModel
    let category: CleanupCategory

    private static let visibleItems = 12

    var body: some View {
        DisclosureGroup(isExpanded: model.expandedBinding(category.id)) {
            details.padding(.top, 12)
        } label: {
            header
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .widgetCard(tint: category.selectable ? Theme.teal : Theme.slate, tintOpacity: 0.08)
        .opacity(category.selectable ? 1 : 0.78)
    }

    private var header: some View {
        HStack(spacing: 12) {
            CleanupCheckbox(state: category.selectable ? model.state(of: category) : .off,
                            enabled: category.selectable) { model.toggle(category) }
                .help(category.selectable ? (category.needsAdmin ? Self.adminHelp : "Marcar para limpar") : hint)
            TintedSquareIcon(symbol: category.target.symbol,
                             tint: category.selectable ? Theme.teal : Theme.slate, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(category.target.name).font(.headline)
                    SafetyBadge(safety: category.target.safety)
                    if category.needsAdmin && category.selectable {
                        CleanupAdminBadge().help(Self.adminHelp)
                    }
                }
                Text(category.target.detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                if !hint.isEmpty {
                    Label(hint, systemImage: hintSymbol).font(.caption).foregroundStyle(hintColor)
                }
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatBytes(category.bytes) + (category.partial ? "+" : ""))
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                Text(cleanupFilesText(category.files)).font(.caption).foregroundStyle(.secondary)
            }
            FinderButton(paths: category.existing)
        }
        .padding(.vertical, 2)
    }

    static let adminHelp = "Arquivos de sistema: ao limpar, o macOS vai pedir a sua senha de administrador. "
        + "Eles são apagados de vez (não vão para a Lixeira), porque pertencem ao sistema."

    private var hint: String {
        let partialNote = category.partial ? " Tamanho parcial: sem permissão para ler tudo." : ""
        if category.target.action == .info {
            return category.needsAdmin ? "Só para informação: gerido pelo macOS." : "Só para informação: limpe pelo próprio app."
        }
        if category.needsAdmin {
            if category.selectable {
                let blocked = category.items.count - category.cleanableItems.count
                let blockedNote = blocked == 0 ? ""
                    : " \(blocked == 1 ? "1 item protegido" : "\(blocked) itens protegidos") pelo macOS não pode\(blocked == 1 ? "" : "m") ser apagado\(blocked == 1 ? "" : "s")."
                return "Pede a senha de administrador e apaga de vez, sem passar pela Lixeira." + blockedNote + partialNote
            }
            if !category.items.isEmpty { return "Itens protegidos pelo macOS: não podem ser apagados." + partialNote }
        }
        if category.partial { return "Tamanho parcial: sem permissão para ler tudo." }
        if category.items.isEmpty { return "Vazio." }
        if category.usesSimctl { return "Remove só simuladores de sistemas que não estão mais instalados." }
        if category.target.action == .emptyTrash { return "Esvaziar apaga de vez, sem volta." }
        return ""
    }

    private var hintSymbol: String {
        if category.needsAdmin && category.target.action != .info { return "lock.fill" }
        if category.target.action == .info { return "info.circle" }
        if category.target.action == .emptyTrash && !category.partial { return "exclamationmark.triangle" }
        return category.partial ? "eye.slash" : "info.circle"
    }

    private var hintColor: Color {
        category.target.needsAdmin || category.partial || category.target.action == .emptyTrash
            ? .orange : .secondary
    }

    @ViewBuilder
    private var details: some View {
        let items = category.items
        let shown = Array(items.prefix(Self.visibleItems))
        let rest = Array(items.dropFirst(Self.visibleItems))
        let itemsSelectable = category.selectable && !category.usesSimctl

        VStack(alignment: .leading, spacing: 0) {
            if items.isEmpty {
                Text(category.partial ? "Sem permissão para listar o conteúdo." : "Nada aqui.")
                    .font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
            }
            if category.usesSimctl {
                Text("Ao limpar, roda “xcrun simctl delete unavailable”. Os simuladores abaixo são só informativos.")
                    .font(.caption).foregroundStyle(.secondary).padding(.bottom, 6)
            }
            ForEach(shown) { item in
                CleanupItemRow(name: item.name, bytes: item.bytes, files: item.files, paths: [item.path],
                               state: model.isSelected(item) ? .on : .off,
                               enabled: itemsSelectable && item.blockedReason == nil,
                               note: itemNote(item)) {
                    model.toggle(ids: [item.id])
                }
            }
            if !rest.isEmpty {
                let restIds = rest.filter { $0.blockedReason == nil }.map(\.id)
                CleanupItemRow(name: "Outros \(rest.count) itens",
                               bytes: rest.reduce(0) { $0 + $1.bytes },
                               files: rest.reduce(0) { $0 + $1.files },
                               paths: category.existing,
                               state: model.state(restIds), enabled: itemsSelectable && !restIds.isEmpty,
                               note: category.needsAdmin && restIds.count < rest.count
                                   ? "Só os itens que o macOS permite apagar são marcados." : nil) {
                    model.toggle(ids: restIds)
                }
            }
        }
        .padding(.leading, 30)
    }

    private func itemNote(_ item: CleanupItem) -> String? {
        if let why = item.blockedReason { return "Não pode ser apagado: \(why)." }
        if category.needsAdmin && category.selectable { return Self.adminHelp }
        return nil
    }
}

/// Selo de itens que pedem a senha de administrador.
struct CleanupAdminBadge: View {
    var body: some View {
        Label("Administrador", systemImage: "lock.fill")
            .labelStyle(.titleAndIcon)
            .font(.caption.bold())
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Color.orange.opacity(0.18), in: Capsule())
            .foregroundStyle(.orange)
    }
}

struct CleanupItemRow: View {
    let name: String
    let bytes: Int64
    let files: Int
    let paths: [String]
    let state: CleanupCheckState
    let enabled: Bool
    var note: String? = nil
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            CleanupCheckbox(state: enabled ? state : .off, enabled: enabled, action: toggle)
                .help(note ?? (enabled ? "Marcar para limpar" : ""))
            if note != nil && !enabled {
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary).help(note ?? "")
            }
            Text(name).lineLimit(1).truncationMode(.middle)
                .help(paths.count == 1 ? CleanupScanner.tilde(paths[0]) : name)
            Spacer(minLength: 12)
            Text(cleanupFilesText(files)).font(.caption).foregroundStyle(.secondary)
            Text(formatBytes(bytes)).font(.callout.monospacedDigit()).frame(minWidth: 70, alignment: .trailing)
            FinderButton(paths: paths)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Divider().opacity(0.3) }
    }
}

func cleanupFilesText(_ n: Int) -> String {
    n == 1 ? "1 arquivo" : "\(n.formatted()) arquivos"
}

// MARK: - Rodapé

struct CleanupFooter: View {
    @ObservedObject var model: CleanupModel
    @StateObject private var preview = CleanupPreviewPresenter()

    var body: some View {
        let empty = model.selectedCount == 0
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Selecionado").font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(formatBytes(model.selectedBytes))
                            .font(.title2.bold().monospacedDigit()).foregroundStyle(Theme.gradient)
                        Text(model.selectedCount == 1 ? "em 1 item" : "em \(model.selectedCount) itens")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(model.selectedAdminCount == 0
                     ? "Os itens vão para a Lixeira."
                     : "Itens de sistema são apagados de vez e pedem a senha; os demais vão para a Lixeira.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                Button { preview.show(plan: model.selectedPlan()) } label: {
                    Label("Ver arquivos…", systemImage: "list.bullet.rectangle")
                }
                .disabled(empty || model.isBusy)
                .help("Mostra quais arquivos vão sair, antes de confirmar.")
                Button { model.cleanSelected() } label: { Label("Limpar", systemImage: "sparkles") }
                    .primaryActionStyle()
                    .disabled(empty || model.isBusy)
                    .opacity(empty || model.isBusy ? 0.4 : 1)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(Theme.panel.opacity(0.6))
        }
        .sheet(item: $preview.current) { m in
            CleanupPreviewSheet(model: m,
                                confirm: { preview.close(); model.cleanSelected(confirmed: true) },
                                cancel: { preview.close() })
        }
    }
}
