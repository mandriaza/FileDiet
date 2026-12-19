import SwiftUI

struct SecurityView: View {
    @ObservedObject var model: SecurityModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ModuleHeader(module: .security,
                             subtitle: "Só leitura: mostra como o Mac está protegido e o que cada app pode acessar. Nada é alterado aqui.")
                SecuritySummary(model: model)
                SecurityStateSection(model: model)
                SecurityPermissionsSection(model: model)
                SecurityLaunchSection(model: model)
            }
            .padding(.horizontal, 24).padding(.vertical, 22)
            .frame(maxWidth: 980).frame(maxWidth: .infinity)
        }
        .onAppear { if model.lastChecked == nil { model.refresh() } }
    }
}

private func levelColor(_ l: Level) -> Color {
    switch l {
    case .ok: Theme.green
    case .warn: .orange
    case .bad: .red
    case .unknown: .gray
    }
}

private func levelSymbol(_ l: Level) -> String {
    switch l {
    case .ok: "checkmark.circle.fill"
    case .warn: "exclamationmark.triangle.fill"
    case .bad: "xmark.octagon.fill"
    case .unknown: "questionmark.circle.fill"
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View { Text(text).font(Design.Typo.metricSmall) }
}

struct SecuritySummary: View {
    @ObservedObject var model: SecurityModel

    var body: some View {
        let n = model.attentionCount
        let loading = model.isLoading && model.items.isEmpty
        let tint: Color = loading ? Module.security.tint : (n == 0 ? Theme.green : .orange)
        HStack(spacing: 22) {
            ZStack {
                Circle().fill(tint.opacity(0.18)).frame(width: 96, height: 96).blur(radius: 14)
                Image(systemName: loading ? "shield.lefthalf.filled" : (n == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill"))
                    .font(.system(size: 60, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .top, endPoint: .bottom))
                    .symbolEffect(.pulse, isActive: loading)
            }
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 4) {
                if loading {
                    Text("Verificando…").font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("Lendo as proteções do Mac.").font(.callout).foregroundStyle(.secondary)
                } else if n == 0 {
                    Text("Tudo certo").font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("A proteção do Mac está em ordem.").font(.callout).foregroundStyle(.secondary)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(n)").font(.system(size: 48, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.orange)
                        Text(n == 1 ? "ponto pede atenção" : "pontos pedem atenção")
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                    }
                }
                if let d = model.lastChecked {
                    Text("Verificado às \(d.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { model.refresh() } label: {
                if model.isLoading { ProgressView().controlSize(.small) } else { Label("Verificar de novo", systemImage: "arrow.clockwise") }
            }
            .heroPrimary()
            .disabled(model.isLoading)
        }
        .padding(22)
        .widgetCard(tint)
    }
}

// MARK: - Estado

struct SecurityStateSection: View {
    @ObservedObject var model: SecurityModel
    private let cols = [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), spacing: 10, alignment: .top)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Estado da proteção")
            if model.items.isEmpty {
                ProgressView().controlSize(.small).padding(.vertical, 20)
            } else {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 10) {
                    ForEach(model.items) { SecurityCard(model: model, item: $0) }
                }
            }
        }
    }
}

struct SecurityCard: View {
    @ObservedObject var model: SecurityModel
    let item: SecurityItem

    var body: some View {
        let c = levelColor(item.level)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                TintTile(symbol: levelSymbol(item.level), tint: c, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.system(size: 15, weight: .semibold, design: .rounded)).lineLimit(1)
                    Text(item.status).font(.callout.weight(.semibold)).foregroundStyle(c).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            Text(item.explanation).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let a = item.advice {
                Text(a).font(.caption).foregroundStyle(.primary.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let u = item.settingsURL {
                Button(item.buttonTitle) { model.open(u) }.controlSize(.small)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .widgetCard(c)
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous).stroke(item.level == .ok || item.level == .unknown ? Color.clear : c.opacity(0.45), lineWidth: 1))
    }
}

// MARK: - Permissões

struct SecurityPermissionsSection: View {
    @ObservedObject var model: SecurityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Permissões dos apps")
            switch model.tccState {
            case .idle, .loading:
                ProgressView().controlSize(.small).padding(.vertical, 12)
            case .needsAccess:
                FullDiskNotice(model: model)
            case .loaded:
                Text("Serviços sensíveis aparecem com destaque. O macOS não permite revogar por aqui: use \"Abrir ajuste\" para desligar um acesso.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(model.services) { ServiceBlock(model: model, access: $0) }
            }
        }
    }
}

struct FullDiskNotice: View {
    @ObservedObject var model: SecurityModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TintTile(symbol: "lock.trianglebadge.exclamationmark.fill", tint: .orange, size: 40)
            VStack(alignment: .leading, spacing: 6) {
                Text("Para listar as permissões, o FileDiet precisa de Acesso Total ao Disco").font(.subheadline.bold())
                Text("O macOS guarda as permissões dos apps num banco protegido. Sem esse acesso, esta parte fica oculta; o resto do painel continua funcionando. O FileDiet só lê, nunca altera esse banco.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Liberar acesso") { FullDiskAccessGuide.shared.show() }
                    Button("Verificar de novo") { model.refresh() }.disabled(model.isLoading)
                }.controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous).stroke(Color.orange.opacity(0.4), lineWidth: 1))
    }
}

struct ServiceBlock: View {
    @ObservedObject var model: SecurityModel
    let access: ServiceAccess

    var body: some View {
        let s = access.service
        let tint: Color = s.sensitive ? .orange : Theme.teal
        let isOpen = model.expanded.contains(s.id)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { model.toggle(s.id) } label: {
                    HStack(spacing: 10) {
                        TintTile(symbol: s.symbol, tint: tint, size: 34)
                        Text(s.title).font(.system(size: 16, weight: .semibold, design: .rounded))
                        if s.sensitive {
                            Text("Sensível").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Color.orange.opacity(0.2), in: Capsule()).foregroundStyle(.orange)
                        }
                        if s.inTCC {
                            Text(access.apps.isEmpty ? "nenhum app" : "\(access.apps.count) app(s)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if !access.apps.isEmpty {
                            Image(systemName: isOpen ? "chevron.down" : "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(access.apps.isEmpty)
                Button("Abrir ajuste") { model.open(PrivacyService.settingsURL(pane: s.pane)) }.controlSize(.small)
            }
            .padding(12)
            if let n = s.note {
                Text(n).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.bottom, 10)
            }
            if isOpen, !access.apps.isEmpty {
                Divider().opacity(0.4)
                VStack(spacing: 0) {
                    ForEach(access.apps) { AppRow(model: model, app: $0) }
                }
                .padding(.vertical, 4)
            }
        }
        .widgetCard(tint)
    }
}

struct AppRow: View {
    @ObservedObject var model: SecurityModel
    let app: GrantedApp

    var body: some View {
        let info = model.appInfo(for: app)
        HStack(spacing: 10) {
            Image(nsImage: info.icon).resizable().frame(width: 22, height: 22)
            Text(info.name).font(.callout).lineLimit(1)
            if let t = app.detail {
                Text("controla \(model.targetName(t))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if app.limited { Text("acesso limitado").font(.caption).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
            if info.path == nil {
                Text(app.client).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 3)
    }
}

// MARK: - Itens em segundo plano

struct SecurityLaunchSection: View {
    @ObservedObject var model: SecurityModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Itens em segundo plano sem programa")
            Text("Agentes e serviços de terceiros que apontam para um programa que não existe mais. Só informativo: nada é removido.")
                .font(.caption).foregroundStyle(.secondary)
            if model.lastChecked == nil {
                ProgressView().controlSize(.small)
            } else if model.launchItems.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                    Text("Nenhum item suspeito encontrado.").font(.callout)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .widgetCard(Theme.green)
            } else {
                VStack(spacing: 0) {
                    ForEach(model.launchItems) { it in
                        HStack(spacing: 10) {
                            TintTile(symbol: "exclamationmark.triangle.fill", tint: .orange, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(it.label).font(.callout).lineLimit(1)
                                Text("\(it.scope) · programa ausente: \(it.missingProgram)")
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer(minLength: 0)
                            FinderButton(paths: [it.plistPath])
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                    }
                }
                .widgetCard(.orange)
            }
        }
    }
}

/// Só para o teste de tela: mostra apenas as seções de baixo (a tela de teste tem altura fixa).
struct SecurityLowerPreview: View {
    @ObservedObject var model: SecurityModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SecurityPermissionsSection(model: model)
                SecurityLaunchSection(model: model)
            }
            .padding(24)
        }
        .onAppear { if model.lastChecked == nil { model.refresh() } }
    }
}
