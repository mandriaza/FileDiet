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
        VStack(alignment: .leading, spacing: 12) {
            if let d = model.disk {
                let frac = Double(d.total - d.free) / Double(max(d.total, 1))
                let low = Double(d.free) / Double(max(d.total, 1)) < 0.1
                VStack(alignment: .leading, spacing: 8) {
                    Label("Disco", systemImage: "internaldrive.fill").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(formatBytes(d.free)).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                        Text("livres").font(.callout).foregroundStyle(.secondary)
                    }
                    bar(frac, low ? [.orange, .red] : [Theme.teal, Theme.green])
                    Text("\(formatBytes(d.total - d.free)) usados de \(formatBytes(d.total))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .block()
            }
            HStack(spacing: 12) {
                if let m = model.memory {
                    ring("Memória", "memorychip.fill", m.fraction,
                         m.pressure.isHigh ? [.orange, .red] : [Theme.teal, Theme.green],
                         "pressão \(m.pressure.label.lowercased())")
                }
                if let c = model.cpu {
                    ring("Processador", "cpu.fill", c, [Color(red: 0.35, green: 0.70, blue: 1.0), Theme.teal], "todos os núcleos")
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                item("Abrir o FileDiet", "macwindow", openApp)
                item("Escaneamento rápido", "sparkles", quickScan)
                item("Ajustes…", "gearshape", openSettings)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func bar(_ v: Double, _ colors: [Color]) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.1))
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(8, g.size.width * min(1, max(0, v))))
            }
        }
        .frame(height: 10)
    }

    private func ring(_ title: String, _ symbol: String, _ v: Double, _ colors: [Color], _ detail: String) -> some View {
        VStack(spacing: 8) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            ZStack {
                Circle().stroke(.primary.opacity(0.1), lineWidth: 9)
                Circle().trim(from: 0, to: min(1, max(0.01, v)))
                    .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int((v * 100).rounded()))%")
                    .font(Design.Typo.metricSmall).monospacedDigit()
            }
            .frame(width: 78, height: 78)
            Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .block()
    }

    private func item(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 20).foregroundStyle(Theme.green)
                Text(title)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 7).padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    func block() -> some View {
        self.padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
    }
}

/// Cartões de Ajustes ligados ao monitor.
struct MonitorSettingsSections: View {
    @ObservedObject var model: MonitorModel

    var body: some View {
        SettingsCard(symbol: "menubar.rectangle", tint: Theme.teal, title: "Barra de menus") {
            SettingsToggleRow(title: "Mostrar espaço livre", detail: "Ícone com o espaço livre na barra.",
                              isOn: $model.showInMenuBar)
        }
        SettingsCard(symbol: "bell.badge.fill", tint: Color(red: 0.96, green: 0.62, blue: 0.27), title: "Avisos") {
            SettingsToggleRow(title: "Avisar sobre disco, Lixeira, Downloads e memória",
                              detail: "No máximo uma vez por dia. Nunca apaga nada.", isOn: $model.alertsEnabled)
            Stepper(value: $model.lowSpaceGB, in: 1...200, step: 1) {
                Text("Pouco espaço: abaixo de \(Int(model.lowSpaceGB)) GB (ou 10%)")
            }
            .disabled(!model.alertsEnabled)
            Stepper(value: $model.trashGB, in: 0.5...50, step: 0.5) {
                Text("Lixeira grande: acima de \(String(format: "%.1f", model.trashGB).replacingOccurrences(of: ".", with: ",")) GB")
            }
            .disabled(!model.alertsEnabled)
            Stepper(value: $model.downloadsGB, in: 1...200, step: 1) {
                Text("Downloads grande: acima de \(Int(model.downloadsGB)) GB")
            }
            .disabled(!model.alertsEnabled)
        }
        SettingsCard(symbol: "power", tint: Theme.green, title: "Início") {
            SettingsToggleRow(title: "Abrir ao iniciar a sessão", detail: model.loginStatusText,
                              isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
            if let e = model.loginError {
                Text("Erro: \(e)").font(.caption).foregroundStyle(.red)
            }
        }
    }
}
