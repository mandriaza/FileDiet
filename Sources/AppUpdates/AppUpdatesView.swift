import AppKit
import SwiftUI

struct AppUpdatesView: View {
    @ObservedObject var model: AppUpdatesModel

    var body: some View {
        VStack(spacing: 18) {
            if model.items.isEmpty && !model.isChecking {
                hero
            } else {
                header
                if model.isChecking { progress }
                content
            }
        }
        .padding(28)
        .frame(maxWidth: 980)
        .frame(minWidth: 0, idealWidth: 680, maxWidth: .infinity,
               minHeight: 0, idealHeight: 600, maxHeight: .infinity, alignment: .top)
    }

    private var tint: Color { Module.appUpdates.tint }

    /// Estado inicial: herói com ilustração e um botão grande.
    private var hero: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            MxHero(module: .appUpdates, satellites: ["app.badge.fill", "arrow.down.circle.fill", "sparkles"])
            VStack(spacing: 8) {
                Text(model.lastChecked == nil ? "Seus apps em dia" : "Nenhum app para verificar")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                Text("Veja quais apps têm versão nova. O FileDiet só avisa e abre o link: nada é instalado sozinho.")
                    .font(.title3).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 520)
            }
            Button { model.check() } label: {
                Label("Verificar atualizações", systemImage: "arrow.clockwise").font(.title3.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 4)
            }
            .heroPrimary()
            Label("Consulta apps com Sparkle, Homebrew ou App Store. Só o identificador do app é enviado.",
                  systemImage: "lock.shield")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        HStack(spacing: 16) {
            ModuleIcon(module: .appUpdates, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                if model.items.isEmpty {
                    Text("Verificando…").font(.system(size: 26, weight: .bold, design: .rounded))
                } else {
                    Text("\(model.updates.count)")
                        .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(model.updates.isEmpty ? Color.secondary : Theme.green)
                    + Text(model.updates.count == 1 ? "  atualização disponível" : "  atualizações disponíveis")
                        .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                }
                if !model.items.isEmpty { Text(model.summary).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer()
            if !model.items.isEmpty {
                Toggle("Só com atualização", isOn: $model.onlyUpdates).toggleStyle(.checkbox).font(.callout)
            }
            if model.isChecking {
                Button("Cancelar") { model.cancel() }.keyboardShortcut(.cancelAction)
            } else {
                Button { model.check() } label: { Label("Verificar de novo", systemImage: "arrow.clockwise") }
                    .heroPrimary()
            }
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Consultando \(model.checked) de \(model.total) apps…")
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                Spacer()
            }
            ProgressView(value: Double(model.checked), total: Double(max(model.total, 1))).tint(tint)
        }
        .padding(16)
        .mxCard(tint: tint)
    }

    @ViewBuilder
    private var content: some View {
        if model.items.isEmpty {
            Spacer()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if model.visible.isEmpty {
                    VStack(spacing: 8) {
                        MxTile(symbol: "checkmark", tint: Theme.green, size: 64)
                        Text("Tudo em dia").font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("Nenhum app consultado tem versão nova.").font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(model.visible) { AppUpdateRow(model: model, item: $0) }
                        }
                    }
                }
                footer
            }
        }
    }

    private var footer: some View {
        var parts: [String] = []
        if let f = model.failureNote { parts.append(f) }
        if model.uncheckedCount > 0 {
            parts.append("\(model.uncheckedCount) sem fonte de consulta (sem Sparkle, App Store ou Homebrew)")
        }
        if !model.brewAvailable { parts.append("Homebrew não encontrado") }
        if let d = model.lastChecked {
            parts.append("verificado às " + d.formatted(date: .omitted, time: .shortened))
        }
        return Text(parts.joined(separator: " · "))
            .font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AppUpdateRow: View {
    @ObservedObject var model: AppUpdatesModel
    let item: AppUpdateItem

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.app.path))
                .resizable().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.app.name).font(.body.weight(.medium)).lineLimit(1)
                versionLine
            }
            Spacer(minLength: 8)
            if let u = item.updateInfo { action(u) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .mxCard(tint: item.updateInfo != nil ? Theme.green : Module.appUpdates.tint,
                radius: 18, emphasized: item.updateInfo != nil)
    }

    @ViewBuilder
    private var versionLine: some View {
        switch item.status {
        case .update(let u):
            HStack(spacing: 6) {
                Text(item.app.version).foregroundStyle(.secondary)
                Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.secondary)
                Text(u.newVersion).foregroundStyle(Theme.green).fontWeight(.semibold)
                Label(u.source.label, systemImage: u.source.symbol)
                    .font(.caption2.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Theme.teal.opacity(0.18), in: Capsule())
                    .foregroundStyle(Theme.teal)
            }
            .font(.caption).monospacedDigit()
        case .upToDate:
            Text("\(item.app.version) · em dia").font(.caption).foregroundStyle(.secondary)
        case .unchecked:
            Text("\(item.app.version) · sem fonte de consulta").font(.caption).foregroundStyle(.secondary)
        case .failed(let why):
            Text("\(item.app.version) · não foi possível consultar (\(why))")
                .font(.caption).foregroundStyle(.orange).lineLimit(1)
        }
    }

    @ViewBuilder
    private func action(_ u: UpdateInfo) -> some View {
        switch u.source {
        case .homebrew:
            HStack(spacing: 8) {
                Text(u.command ?? "").font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                    .textSelection(.enabled)
                Button(model.copiedID == item.id ? "Copiado" : "Copiar comando") { model.copyCommand(item) }
            }
        case .sparkle:
            Button("Abrir página") { model.openLink(item) }.disabled(u.url == nil)
        case .appStore:
            Button("Abrir na App Store") { model.openLink(item) }.disabled(u.url == nil)
        }
    }
}
