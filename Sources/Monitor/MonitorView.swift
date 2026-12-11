import AppKit
import SwiftUI

/// Rótulo da barra de menus: ícone + espaço livre curto.
struct MenuBarLabel: View {
    @ObservedObject var model: MonitorModel

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "internaldrive")
            Text(model.labelText)
        }
    }
}

/// Conteúdo do menu (estilo janela) ligado ao app real.
struct MenuBarContent: View {
    @ObservedObject var model: MonitorModel
    @ObservedObject var nav: Navigation
    @ObservedObject var cleanup: CleanupModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MonitorMenuView(model: model, openApp: showApp, quickScan: quickScan, openSettings: openSettings)
            .onAppear { model.setMenuVisible(true) }
            .onDisappear { model.setMenuVisible(false) }
    }

    private func showApp() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func quickScan() {
        nav.selection = .smartScan
        showApp()
        if !cleanup.isScanning { cleanup.scan() }
    }

    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }
}

/// Visual do menu: sem dependências do app, para poder ser renderizado nos testes.
struct MonitorMenuView: View {
    @ObservedObject var model: MonitorModel
    var openApp: () -> Void
    var quickScan: () -> Void
    var openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let d = model.disk {
                meter(title: "Disco", value: Double(d.total - d.free) / Double(max(d.total, 1)),
                      detail: "\(formatBytes(d.free)) livres de \(formatBytes(d.total))",
                      tint: Double(d.free) / Double(max(d.total, 1)) < 0.1 ? .orange : Theme.green)
            }
            if let m = model.memory {
                meter(title: "Memória", value: m.fraction,
                      detail: "\(formatBytes(m.used)) de \(formatBytes(m.total)) · pressão \(m.pressure.label.lowercased())",
                      tint: m.pressure.isHigh ? .orange : Theme.teal)
            }
            if let c = model.cpu {
                meter(title: "Processador", value: c, detail: "Todos os núcleos", tint: Theme.teal)
            }
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                item("Abrir o FileDiet", "macwindow", openApp)
                item("Escaneamento rápido", "sparkles", quickScan)
                item("Ajustes…", "gearshape", openSettings)
            }
        }
        .padding(14)
        .frame(width: 290)
    }

    private func meter(title: String, value: Double, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption.bold())
                Spacer()
                Text("\(Int((value * 100).rounded()))% em uso").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: min(1, max(0, value))).tint(tint)
            Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func item(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 18)
                Text(title)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
    }
}

/// Seções de Ajustes ligadas ao monitor.
struct MonitorSettingsSections: View {
    @ObservedObject var model: MonitorModel

    var body: some View {
        Section("Barra de menus") {
            Toggle("Mostrar o ícone com o espaço livre", isOn: $model.showInMenuBar)
        }
        Section("Avisos") {
            Toggle("Avisar sobre disco cheio, Lixeira grande e memória", isOn: $model.alertsEnabled)
            Stepper(value: $model.lowSpaceGB, in: 1...200, step: 1) {
                Text("Pouco espaço: abaixo de \(Int(model.lowSpaceGB)) GB (ou 10%)")
            }
            .disabled(!model.alertsEnabled)
            Stepper(value: $model.trashGB, in: 0.5...50, step: 0.5) {
                Text("Lixeira grande: acima de \(String(format: "%.1f", model.trashGB).replacingOccurrences(of: ".", with: ",")) GB")
            }
            .disabled(!model.alertsEnabled)
            Text("Cada tipo de aviso aparece no máximo uma vez por dia. Os avisos nunca apagam nada.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section("Início") {
            Toggle("Abrir o FileDiet ao iniciar a sessão",
                   isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
            Text(model.loginStatusText).font(.caption).foregroundStyle(.secondary)
            if let e = model.loginError {
                Text("Erro: \(e)").font(.caption).foregroundStyle(.red)
            }
        }
    }
}
