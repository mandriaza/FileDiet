import AppKit
import SwiftUI

struct AppUpdatesView: View {
    @ObservedObject var model: AppUpdatesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ModuleHeader(module: .appUpdates,
                         subtitle: "Veja quais apps têm versão nova. O FileDiet só avisa e abre o link: nada é instalado sozinho.")
            controls
            if model.isChecking { progress }
            content
        }
        .padding(24)
        .frame(minWidth: 0, idealWidth: 680, maxWidth: .infinity,
               minHeight: 0, idealHeight: 600, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            if model.isChecking {
                Button("Cancelar") { model.cancel() }.keyboardShortcut(.cancelAction)
            } else {
                Button { model.check() } label: {
                    Label(model.items.isEmpty ? "Verificar" : "Verificar de novo", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            if !model.items.isEmpty {
                Text(model.summary).font(.callout.weight(.semibold))
                    .foregroundStyle(model.updates.isEmpty ? Color.secondary : Theme.green)
            }
            Spacer()
            if !model.items.isEmpty {
                Toggle("Só com atualização", isOn: $model.onlyUpdates).toggleStyle(.checkbox).font(.callout)
            }
        }
    }

    private var progress: some View {
        HStack(spacing: 12) {
            ProgressView().controlSize(.small)
            Text("Consultando \(model.checked) de \(model.total) apps…")
                .font(.callout).monospacedDigit()
            Spacer()
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private var content: some View {
        if model.items.isEmpty {
            if !model.isChecking {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.seal").font(.system(size: 40)).foregroundStyle(Theme.teal)
                    Text(model.lastChecked == nil ? "Nenhuma verificação feita ainda" : "Nenhum app para verificar")
                        .font(.headline)
                    Text("Toque em Verificar para consultar os apps de Aplicativos e ~/Aplicativos que têm Sparkle, Homebrew ou App Store. Nada é enviado além do identificador do app.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if model.visible.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 36)).foregroundStyle(Theme.green)
                        Text("Tudo em dia").font(.headline)
                        Text("Nenhum app consultado tem versão nova.").font(.callout).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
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
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.app.path))
                .resizable().frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.app.name).font(.body.weight(.medium)).lineLimit(1)
                versionLine
            }
            Spacer(minLength: 8)
            if let u = item.updateInfo { action(u) }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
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
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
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
