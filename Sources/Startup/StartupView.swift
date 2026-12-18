import AppKit
import SwiftUI

struct StartupView: View {
    @ObservedObject var model: StartupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ModuleHeader(module: .startup,
                         subtitle: "Veja o que abre sozinho com o Mac e desligue o que você não usa.")
            StartupSummaryBar(model: model)
            if let o = model.outcome {
                StartupOutcomeBanner(outcome: o) { model.outcome = nil }
            }
            if !model.loaded {
                Spacer()
                HStack { Spacer(); ProgressView("Lendo itens de início…"); Spacer() }
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        StartupSettingsTip(model: model)
                        if model.brokenCount > 0 {
                            StartupBrokenNotice(count: model.brokenCount)
                        }
                        StartupLoginSection(model: model)
                        StartupSection(model: model,
                                       title: "Agentes do usuário",
                                       subtitle: "Programas que o macOS abre na sua sessão (~/Library/LaunchAgents).",
                                       symbol: "person.crop.circle.badge.clock",
                                       items: model.userAgents,
                                       empty: "Nenhum agente na sua pasta pessoal.")
                        StartupSection(model: model,
                                       title: "Agentes e serviços do sistema",
                                       subtitle: "De outros fabricantes, para todos os usuários (/Library). "
                                           + "Componentes da Apple ficam de fora.",
                                       symbol: "gearshape.2",
                                       items: model.systemItems,
                                       empty: "Nenhum agente ou serviço de terceiros instalado no sistema.")
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await model.loadIfNeeded() }
    }
}

// MARK: - Resumo

struct StartupSummaryBar: View {
    @ObservedObject var model: StartupModel

    var body: some View {
        HStack(spacing: 10) {
            StartupStat(value: model.allItems.count, label: "itens", symbol: "power", color: Theme.teal)
            StartupStat(value: model.runningCount, label: "rodando agora", symbol: "bolt.fill", color: Theme.green)
            StartupStat(value: model.brokenCount, label: "quebrados", symbol: "bandage.fill",
                        color: model.brokenCount > 0 ? .orange : Theme.slate)
            Spacer()
            if model.loading && model.loaded {
                ProgressView().controlSize(.small)
            }
            Button { Task { await model.reload() } } label: {
                Label("Atualizar", systemImage: "arrow.clockwise")
            }
            .disabled(model.loading || model.busy)
            .help("Ler os itens de início de novo")
        }
    }
}

struct StartupStat: View {
    let value: Int
    let label: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.caption.bold()).foregroundStyle(color)
            Text("\(value)").font(.headline.monospacedDigit())
            Text(label).font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Theme.panel, in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.35)))
    }
}

struct StartupOutcomeBanner: View {
    let outcome: StartupOutcome
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: outcome.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(outcome.ok ? Theme.green : .orange)
            Text(outcome.text).font(.callout).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
        }
        .padding(12)
        .background((outcome.ok ? Theme.green : Color.orange).opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Avisos

struct StartupSettingsTip: View {
    @ObservedObject var model: StartupModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lightbulb.max")
                .font(.title3).foregroundStyle(Theme.teal)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nem tudo aparece aqui").font(.callout.weight(.semibold))
                Text("Apps mais novos registram itens de início direto no macOS, e esses só podem ser ligados "
                     + "ou desligados em Ajustes do Sistema › Geral › Itens de início.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Abrir Ajustes") { model.openLoginItemsSettings() }
        }
        .padding(12)
        .background(Theme.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.teal.opacity(0.25)))
    }
}

struct StartupBrokenNotice: View {
    let count: Int

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "bandage").foregroundStyle(.orange)
            Text(count == 1
                 ? "1 item aponta para um programa que não existe mais. Ele está marcado abaixo e pode ser removido com segurança."
                 : "\(count) itens apontam para programas que não existem mais. Eles estão marcados abaixo e podem ser removidos com segurança.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Seções

struct StartupSectionHeader: View {
    let title: String
    let subtitle: String
    let symbol: String
    let count: Int?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.gradient)
                .frame(width: 30, height: 30)
                .background(Theme.green.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(title).font(.headline)
                    if let count {
                        Text("\(count)").font(.caption.bold().monospacedDigit())
                            .padding(.horizontal, 7).padding(.vertical, 1)
                            .background(Theme.slate.opacity(0.5), in: Capsule())
                    }
                }
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

/// Cartão de seção com o trilho colorido à esquerda.
struct StartupCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Theme.gradient).frame(width: 3)
            VStack(spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct StartupEmptyRow: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal").foregroundStyle(Theme.green)
            Text(text).font(.callout).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(14)
    }
}

struct StartupLoginSection: View {
    @ObservedObject var model: StartupModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StartupSectionHeader(title: "Itens de início de sessão",
                                 subtitle: "Apps que abrem quando você entra na sua conta.",
                                 symbol: "person.badge.key",
                                 count: model.loginItems.count)
            StartupCard {
                switch model.loginResult {
                case .notAsked:
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "person.badge.key").font(.title3).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Ver os apps que abrem ao entrar").font(.callout.bold())
                            Text("O macOS guarda essa lista com o System Events. Ao tocar, ele pergunta uma vez se o FileDiet pode consultá-lo; nada é alterado.")
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button("Ver lista") { Task { await model.allowLoginItems() } }
                            .disabled(model.loading)
                    }
                    .padding(14)
                case .denied:
                    denied
                case .failed(let msg):
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                        Text("Não foi possível ler a lista: \(msg)").font(.callout).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Spacer()
                    }
                    .padding(14)
                case .ok:
                    if model.loginItems.isEmpty {
                        StartupEmptyRow(text: "Nenhum app abre sozinho ao entrar.")
                    } else {
                        StartupRows(model: model, items: model.loginItems)
                    }
                }
            }
        }
    }

    private var denied: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock.shield").font(.title3).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Sem permissão para ler esta lista").font(.callout.weight(.semibold))
                Text("A lista de itens de sessão vem do System Events, e o macOS não deixou o FileDiet acessá-lo. "
                     + "Para liberar, abra Ajustes do Sistema › Privacidade e Segurança › Automação, ative "
                     + "“System Events” embaixo do FileDiet e toque em Atualizar.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Abrir Automação") { model.openAutomationSettings() }
        }
        .padding(14)
    }
}

struct StartupSection: View {
    @ObservedObject var model: StartupModel
    let title: String
    let subtitle: String
    let symbol: String
    let items: [StartupItem]
    let empty: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StartupSectionHeader(title: title, subtitle: subtitle, symbol: symbol, count: items.count)
            StartupCard {
                if items.isEmpty {
                    StartupEmptyRow(text: empty)
                } else {
                    StartupRows(model: model, items: items)
                }
            }
        }
    }
}

struct StartupRows: View {
    @ObservedObject var model: StartupModel
    let items: [StartupItem]

    var body: some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            if index > 0 { Divider().opacity(0.35).padding(.leading, 62) }
            StartupRow(model: model, item: item)
        }
    }
}

// MARK: - Linha

struct StartupRow: View {
    @ObservedObject var model: StartupModel
    let item: StartupItem

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            iconView
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.name).font(.body.weight(.medium)).lineLimit(1)
                    tags
                }
                if item.kind != .loginItem {
                    Text(item.label).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        .textSelection(.enabled)
                }
                pathLine
            }
            Spacer(minLength: 8)
            actions
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(item.broken ? Color.orange.opacity(0.06) : .clear)
        .opacity(model.busyID == item.id ? 0.55 : 1)
    }

    private var iconView: some View {
        Group {
            if let img = model.icon(for: item) {
                Image(nsImage: img).resizable().interpolation(.high)
            } else {
                Image(systemName: item.broken ? "questionmark.app.dashed" : fallbackSymbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(item.broken ? AnyShapeStyle(Color.orange) : AnyShapeStyle(Theme.teal))
                    .frame(width: 36, height: 36)
                    .background(Theme.slate.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .frame(width: 36, height: 36)
    }

    private var fallbackSymbol: String {
        switch item.kind {
        case .loginItem: "app"
        case .userAgent, .systemAgent: "gearshape"
        case .systemDaemon: "server.rack"
        }
    }

    @ViewBuilder private var tags: some View {
        if item.broken {
            StartupTag(text: item.kind == .loginItem ? "App não encontrado" : "Quebrado", color: .orange)
        }
        if item.unreadable {
            StartupTag(text: "Ilegível", color: .orange)
        }
        if item.empty {
            StartupTag(text: "Vazio", color: Theme.slate)
                .help("Não executa nada. Às vezes um arquivo assim é deixado de propósito para impedir que o app recrie o agente.")
        }
        if item.disabled {
            StartupTag(text: "Desativado", color: Theme.slate)
        } else {
            switch item.state {
            case .running(let pid):
                StartupTag(text: pid.map { "Rodando · \($0)" } ?? "Rodando", color: Theme.green)
            case .loaded:
                StartupTag(text: "Carregado", color: Theme.teal)
            case .notLoaded:
                if item.kind != .loginItem { StartupTag(text: "Parado", color: Theme.slate) }
            case .unknown:
                EmptyView()
            }
        }
        if item.kind != .loginItem {
            if item.runAtLoad { StartupTag(text: "Abre ao iniciar", color: Theme.slate) }
            if item.keepAlive { StartupTag(text: "Sempre ativo", color: Theme.slate) }
            if item.scheduled { StartupTag(text: "Periódico", color: Theme.slate) }
        }
    }

    @ViewBuilder private var pathLine: some View {
        if let exe = item.executable {
            HStack(spacing: 4) {
                Image(systemName: item.executableExists ? "terminal" : "xmark.octagon")
                    .font(.caption2)
                Text(CleanupScanner.tilde(exe)).lineLimit(1).truncationMode(.middle)
                if !item.executableExists { Text("· não existe mais").bold() }
            }
            .font(.caption)
            .foregroundStyle(item.executableExists ? AnyShapeStyle(.tertiary) : AnyShapeStyle(Color.orange))
            .help(exe)
        } else if item.unreadable {
            Text("Não foi possível ler o arquivo de configuração.").font(.caption).foregroundStyle(.orange)
        } else {
            Text("Sem programa definido: este item não abre nada.").font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 8) {
            if model.busyID == item.id {
                ProgressView().controlSize(.small)
            }
            if let reveal = revealPath {
                FinderButton(paths: [reveal])
            }
            if item.kind != .loginItem && !item.broken {
                Button(item.disabled ? "Ativar" : "Desativar") { model.toggle(item) }
                    .help(toggleHelp)
            }
            Button {
                model.remove(item)
            } label: {
                Label(item.kind == .loginItem ? "Remover da lista" : "Remover", systemImage: "trash")
            }
            .tint(item.broken ? Color.orange : Theme.slate)
            .buttonStyle(.borderedProminent)
            .help(item.broken ? "Sugerido: o programa deste item não existe mais" : "Remover este item de início")
        }
        .controlSize(.small)
        .disabled(model.busy || model.loading)
    }

    private var revealPath: String? {
        if let p = item.plistPath { return p }
        if item.executableExists { return item.executable }
        return nil
    }

    private var toggleHelp: String {
        switch item.kind {
        case .systemDaemon: "Pede a senha de administrador"
        default: item.disabled ? "Voltar a abrir sozinho" : "Parar e impedir que abra sozinho"
        }
    }
}

struct StartupTag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.2), in: Capsule())
            .foregroundStyle(color == Theme.slate ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
            .lineLimit(1)
            .fixedSize()
    }
}
