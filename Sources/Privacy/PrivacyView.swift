import AppKit
import SwiftUI

struct PrivacyView: View {
    @ObservedObject var model: PrivacyModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                ModuleHeader(module: .privacy,
                             subtitle: "Rastros de navegação e de uso que ficam guardados no Mac.")
                PrivacyControlBar(model: model)
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)

            if !model.hasResults {
                PrivacyEmptyState(model: model)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if let r = model.report { PrivacyReportBanner(report: r, dismiss: model.dismissReport) }
                        if model.needsFullDiskAccess { PrivacyAccessBanner(model: model) }
                        if model.browsers.isEmpty {
                            Text("Nenhum navegador conhecido foi encontrado.")
                                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
                        }
                        ForEach(model.browsers) { r in PrivacyBrowserCard(model: model, result: r) }
                        if let s = model.system { PrivacySystemCard(model: model, system: s) }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 18)
                }
                PrivacyFooter(model: model)
            }
        }
        .disabled(model.isCleaning)
        .onAppear { model.refreshRunning(); model.scanIfNeeded() }
        .onReceive(NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in model.refreshRunning() }
        .onReceive(NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in model.refreshRunning() }
    }
}

// MARK: - Barra de controle e estado vazio

struct PrivacyControlBar: View {
    @ObservedObject var model: PrivacyModel

    var body: some View {
        HStack(spacing: 14) {
            if model.isScanning {
                ProgressView().controlSize(.small)
                Text("Procurando navegadores e rastros…").font(.callout).foregroundStyle(.secondary)
            } else if model.isCleaning {
                ProgressView().controlSize(.small)
                Text("Limpando… não feche o app.").font(.callout).foregroundStyle(.secondary)
            } else if let at = model.scannedAt {
                Label("Verificado às \(at.formatted(date: .omitted, time: .shortened))",
                      systemImage: "checkmark.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if !model.isBusy {
                Button { model.scan() } label: {
                    Label(model.hasResults ? "Verificar de novo" : "Verificar", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut("r")
            }
        }
        .frame(minHeight: 40)
    }
}

struct PrivacyEmptyState: View {
    @ObservedObject var model: PrivacyModel

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "hand.raised")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(Theme.gradient)
                .symbolEffect(.pulse, isActive: model.isScanning)
            Text(model.isScanning ? "Procurando rastros…" : "Nenhuma verificação ainda").font(.title3.bold())
            Text("Cache, histórico e cookies dos navegadores, além de listas de itens recentes. "
                 + "Senhas, favoritos e extensões nunca são tocados.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Faixas

struct PrivacyReportBanner: View {
    let report: PrivacyReport
    let dismiss: () -> Void

    private var ok: Bool { report.failures.isEmpty && report.quickLook?.ok != false }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.title2).foregroundStyle(ok ? Theme.green : .orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Limpeza concluída: \(formatBytes(report.freed))").font(.headline)
                    if report.moved > 0 {
                        Text("\(report.moved == 1 ? "1 item movido" : "\(report.moved) itens movidos") para a Lixeira.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let q = report.quickLook {
                        Text(q.message).font(.callout).foregroundStyle(q.ok ? Color.secondary : Color.orange)
                    }
                    if report.moved == 0 && report.quickLook == nil {
                        Text("Nada foi removido.").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless).help("Fechar")
            }
            if !report.failures.isEmpty {
                DisclosureGroup("\(report.failures.count) \(report.failures.count == 1 ? "item não pôde ser removido" : "itens não puderam ser removidos")") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(report.failures.prefix(30)) { f in
                            HStack(alignment: .firstTextBaseline) {
                                Text(PrivacyScanner.tilde(f.path)).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(f.reason).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .font(.caption)
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.callout)
            }
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder((ok ? Theme.green : Color.orange).opacity(0.35)))
    }
}

struct PrivacyAccessBanner: View {
    @ObservedObject var model: PrivacyModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield").font(.title2).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Parte dos dados está protegida pelo macOS").font(.headline)
                Text("O Safari e as listas de itens recentes exigem Acesso Total ao Disco. Ative o FileDiet "
                     + "em Ajustes: o FileDiet verifica de novo sozinho quando o acesso chegar.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Abrir Ajustes") { model.openFullDiskAccessSettings() }
        }
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.orange.opacity(0.3)))
    }
}

// MARK: - Cartões

struct PrivacyCheckbox: View {
    let state: PrivacyCheckState
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: state == .on ? "checkmark.circle.fill" : state == .mixed ? "minus.circle.fill" : "circle")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(state == .off ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(Theme.green))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}

struct PrivacyBrowserCard: View {
    @ObservedObject var model: PrivacyModel
    let result: PrivacyBrowserResult

    private var isRunning: Bool { model.running.contains(result.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(14)
            if isRunning { runningStrip }
            VStack(alignment: .leading, spacing: 0) {
                let groups = model.groups(result.items)
                if groups.isEmpty {
                    Text(result.needsAccess ? "Sem acesso aos dados deste navegador." : "Nada para limpar.")
                        .font(.callout).foregroundStyle(.secondary).padding(.vertical, 10)
                }
                ForEach(groups, id: \.kind) { g in
                    PrivacyKindRow(model: model, rowID: "\(result.id)|\(g.kind.rawValue)", kind: g.kind,
                                   engine: result.browser.engine, items: g.items, blocked: isRunning)
                }
                if result.browser.engine == .firefox {
                    Label("O histórico do Firefox fica no mesmo arquivo dos favoritos. Para não perder favoritos, "
                          + "apague o histórico pelo próprio Firefox.", systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary).padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 6)
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .strokeBorder(isRunning ? Color.orange.opacity(0.35) : Color.white.opacity(0.05)))
    }

    private var header: some View {
        HStack(spacing: 12) {
            Group {
                if let icon = model.icon(for: result) {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: "globe").font(.system(size: 22)).foregroundStyle(Theme.gradient)
                }
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.browser.name).font(.title3.bold())
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            let total = result.items.reduce(0) { $0 + $1.bytes }
            Text(formatBytes(total)).font(.headline.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if result.appPath == nil { parts.append("App não encontrado; restam dados") }
        if result.browser.engine != .safari && !result.profiles.isEmpty {
            parts.append(result.profiles.count == 1 ? "1 perfil" : "\(result.profiles.count) perfis")
        }
        if result.needsAccess { parts.append("acesso parcial") }
        return parts.isEmpty ? "Dados do usuário" : parts.joined(separator: " · ")
    }

    private var runningStrip: some View {
        let b = result.browser
        let quitting = model.quitting.contains(b.id)
        return HStack(spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(.orange)
            Text(quitting ? "Aguardando o \(b.name) fechar…"
                 : model.stubborn.contains(b.id)
                    ? "O \(b.name) não fechou. Veja se ele está esperando alguma resposta."
                    : "O \(b.name) está aberto. Feche-o para liberar a limpeza destes itens.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if quitting {
                ProgressView().controlSize(.small)
            } else {
                if model.stubborn.contains(b.id) {
                    Button("Forçar encerramento") { model.forceQuit(b) }
                }
                Button("Encerrar \(b.name)") { model.quit(b) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Color.orange.opacity(0.10))
    }
}

struct PrivacyKindRow: View {
    @ObservedObject var model: PrivacyModel
    let rowID: String
    let kind: PrivacyKind
    let engine: PrivacyEngine?
    let items: [PrivacyItem]
    let blocked: Bool

    private var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
    private var partial: Bool { items.contains(where: \.partial) }
    private var showProfiles: Bool { items.count > 1 }
    private var isOpen: Bool { model.expanded.contains(rowID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                PrivacyCheckbox(state: model.state(items), enabled: !blocked) { model.toggle(items) }
                    .padding(.top, 1)
                Image(systemName: kind.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(kind.safety == .safe ? Theme.green : Color.orange)
                    .frame(width: 28, height: 28)
                    .background((kind.safety == .safe ? Theme.green : Color.orange).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(kind.title).font(.headline)
                        SafetyBadge(safety: kind.safety)
                        if showProfiles {
                            Button { model.toggleExpanded(rowID) } label: {
                                Label("\(items.count) perfis", systemImage: isOpen ? "chevron.up" : "chevron.down")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    Text(kind.explanation(for: engine))
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if partial {
                        Label("Tamanho parcial: sem permissão para ler tudo.", systemImage: "eye.slash")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 12)
                Text(kind == .quickLook && bytes == 0 ? "—" : formatBytes(bytes) + (partial ? "+" : ""))
                    .font(.callout.monospacedDigit()).frame(minWidth: 70, alignment: .trailing)
                let paths = items.flatMap(\.paths)
                if !paths.isEmpty { FinderButton(paths: Array(paths.prefix(20))) }
            }
            .padding(.vertical, 10)
            .opacity(blocked ? 0.55 : 1)

            if showProfiles && isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 10) {
                            PrivacyCheckbox(state: model.selection.contains(item.id) ? .on : .off,
                                            enabled: !blocked) { model.toggle([item]) }
                            Text(item.profile).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(formatBytes(item.bytes)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            FinderButton(paths: Array(item.paths.prefix(20)))
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(.leading, 74).padding(.bottom, 8)
                .opacity(blocked ? 0.55 : 1)
            }
        }
        .overlay(alignment: .top) { Divider().opacity(0.35) }
    }
}

struct PrivacySystemCard: View {
    @ObservedObject var model: PrivacyModel
    let system: PrivacySystemResult

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "macwindow")
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.gradient)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sistema").font(.title3.bold())
                    Text("Rastros do macOS fora dos navegadores").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(14)
            VStack(alignment: .leading, spacing: 0) {
                if !system.items.contains(where: { $0.kind == .recents }) {
                    Text(system.needsAccess ? "Itens recentes: sem acesso (precisa de Acesso Total ao Disco)."
                                            : "Itens recentes: nada guardado.")
                        .font(.callout).foregroundStyle(.secondary).padding(.vertical, 10)
                }
                ForEach(model.groups(system.items), id: \.kind) { g in
                    PrivacyKindRow(model: model, rowID: "system|\(g.kind.rawValue)", kind: g.kind, engine: nil,
                                   items: g.items, blocked: false)
                }
                wifi
            }
            .padding(.horizontal, 14).padding(.bottom, 10)
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.05)))
    }

    private var wifi: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider().opacity(0.35)
            DisclosureGroup(isExpanded: model.expandedBinding("system|wifi")) {
                VStack(alignment: .leading, spacing: 4) {
                    if let nets = system.wifiNetworks, !nets.isEmpty {
                        ForEach(Array(nets.enumerated()), id: \.offset) { _, name in
                            Label(name, systemImage: "wifi").font(.callout)
                        }
                    } else {
                        Text(system.wifiNetworks == nil ? "Não foi possível ler a lista." : "Nenhuma rede guardada.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Text("Só para consulta: o FileDiet não apaga redes. Para esquecer uma, use Ajustes › Wi‑Fi.")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                }
                .padding(.leading, 40).padding(.top, 6)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "wifi")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.teal)
                        .frame(width: 28, height: 28)
                        .background(Theme.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    Text("Redes Wi‑Fi conhecidas").font(.headline)
                    Text("Informativo").font(.caption.bold())
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Theme.slate.opacity(0.35), in: Capsule())
                    Spacer()
                    if let n = system.wifiNetworks?.count {
                        Text(n == 1 ? "1 rede" : "\(n) redes").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 10)
        }
    }
}

// MARK: - Rodapé

struct PrivacyFooter: View {
    @ObservedObject var model: PrivacyModel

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
                if model.blockedSelectedCount > 0 {
                    Label("\(model.blockedSelectedCount) bloqueado(s): navegador aberto", systemImage: "lock.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
                Spacer()
                Text("Os arquivos vão para a Lixeira.").font(.caption).foregroundStyle(.secondary)
                Button { model.cleanSelected() } label: { Label("Limpar", systemImage: "hand.raised.fill") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(empty || model.isBusy)
                    .opacity(empty || model.isBusy ? 0.4 : 1)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(Theme.panel.opacity(0.6))
        }
    }
}
