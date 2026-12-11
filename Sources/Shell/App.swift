import AppKit
import SwiftUI

@main
struct FileDietApp: App {
    @StateObject private var cleanup = CleanupModel()
    @StateObject private var uninstaller = UninstallerModel()
    @StateObject private var largeFiles = LargeFilesModel()
    @StateObject private var duplicates = DuplicatesModel()
    @StateObject private var diskMap = DiskMapModel()
    @StateObject private var startup = StartupModel()
    @StateObject private var maintenance = MaintenanceModel()
    @StateObject private var privacy = PrivacyModel()
    @StateObject private var security = SecurityModel()
    @StateObject private var appUpdates = AppUpdatesModel()
    @StateObject private var updater = UpdaterModel()
    @StateObject private var nav = Navigation()
    @StateObject private var menuBar: MenuBarSetting
    /// Não observado aqui: as medições mudam a cada poucos segundos e refariam o App inteiro.
    /// Quem mostra as medições (rótulo e janela da barra, Ajustes) observa o monitor por conta própria.
    private let monitor: MonitorModel

    init() {
        SelfTest.runIfRequested()
        let setting = MenuBarSetting()
        _menuBar = StateObject(wrappedValue: setting)
        monitor = MonitorModel(menuBar: setting)
        // Janela única: sem abas (e sem os itens de abas nos menus Visualizar e Janela).
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        Window("FileDiet", id: "main") {
            RootView(cleanup: cleanup, uninstaller: uninstaller, largeFiles: largeFiles, duplicates: duplicates, diskMap: diskMap,
                     startup: startup, maintenance: maintenance, privacy: privacy, security: security,
                     appUpdates: appUpdates, nav: nav)
                .frame(minWidth: 900, minHeight: 600)
                .preferredColorScheme(.dark)
                .task { updater.checkOnLaunch() }
        }
        .windowResizability(.contentMinSize)
        .commands {
            AppCommands(nav: nav, cleanup: cleanup, largeFiles: largeFiles, duplicates: duplicates, diskMap: diskMap, privacy: privacy,
                        uninstaller: uninstaller, startup: startup, security: security, appUpdates: appUpdates)
            UpdaterCommands(model: updater)
        }

        MenuBarExtra(isInserted: $menuBar.isShown) {
            MenuBarContent(model: monitor, nav: nav, cleanup: cleanup)
        } label: {
            MenuBarLabel(model: monitor)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView(model: updater, monitor: monitor) }
    }
}

struct RootView: View {
    @ObservedObject var cleanup: CleanupModel
    @ObservedObject var uninstaller: UninstallerModel
    @ObservedObject var largeFiles: LargeFilesModel
    @ObservedObject var duplicates: DuplicatesModel
    @ObservedObject var diskMap: DiskMapModel
    @ObservedObject var startup: StartupModel
    @ObservedObject var maintenance: MaintenanceModel
    @ObservedObject var privacy: PrivacyModel
    @ObservedObject var security: SecurityModel
    @ObservedObject var appUpdates: AppUpdatesModel
    @ObservedObject var nav: Navigation

    var body: some View {
        NavigationSplitView {
            List(Module.allCases, selection: $nav.selection) { m in
                Label(m.title, systemImage: m.symbol).tag(m)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .safeAreaInset(edge: .bottom) { diskFooter }
        } detail: {
            Group {
                switch nav.selection ?? .smartScan {
                case .smartScan: SmartScanView(model: cleanup, navigate: { nav.selection = $0 })
                case .cleanup: CleanupView(model: cleanup)
                case .uninstaller: UninstallerView(model: uninstaller)
                case .largeFiles: LargeFilesView(model: largeFiles)
                case .duplicates: DuplicatesView(model: duplicates)
                case .diskMap: DiskMapView(model: diskMap)
                case .startup: StartupView(model: startup)
                case .maintenance: MaintenanceView(model: maintenance)
                case .privacy: PrivacyView(model: privacy)
                case .security: SecurityView(model: security)
                case .appUpdates: AppUpdatesView(model: appUpdates)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
        }
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            nav.disk = DiskUsage.disk()
        }
    }

    @ViewBuilder
    private var diskFooter: some View {
        if let d = nav.disk {
            VStack(alignment: .leading, spacing: 6) {
                Text("Macintosh HD").font(.caption.bold())
                ProgressView(value: Double(d.total - d.free), total: Double(d.total))
                    .tint(Theme.green)
                Text("\(formatBytes(d.free)) livres de \(formatBytes(d.total))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(12)
        }
    }
}

/// Estado da janela. (Sem Xcode, o @State do SwiftUI não compila: o estado fica em ObservableObject.)
@MainActor
final class Navigation: ObservableObject {
    @Published var selection: Module? = .smartScan
    @Published var disk = DiskUsage.disk()
}

/// Menus do app: Módulos (⌘1…⌘8), Ações, Editar enxuto, Ajuda com links do projeto.
struct AppCommands: Commands {
    let nav: Navigation
    let cleanup: CleanupModel
    let largeFiles: LargeFilesModel
    let duplicates: DuplicatesModel
    let diskMap: DiskMapModel
    let privacy: PrivacyModel
    let uninstaller: UninstallerModel
    let startup: StartupModel
    let security: SecurityModel
    let appUpdates: AppUpdatesModel

    private static let keys: [Character] = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
    static let repo = URL(string: "https://github.com/mandriaza/FileDiet")!

    var body: some Commands {
        // Nada para desfazer: a limpeza vai para a Lixeira e não há texto a editar.
        CommandGroup(replacing: .undoRedo) {}
        CommandGroup(replacing: .pasteboard) {
            Button("Copiar") { NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil) }
                .keyboardShortcut("c")
            Button("Selecionar Tudo") { NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: nil) }
                .keyboardShortcut("a")
        }
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .appInfo) {
            Button("Sobre o FileDiet") {
                let credits = NSMutableAttributedString(string: "Libere espaço e entenda o que ocupa o seu Mac.\n")
                credits.append(NSAttributedString(string: "github.com/mandriaza/FileDiet",
                                                  attributes: [.link: Self.repo]))
                credits.addAttribute(.font, value: NSFont.systemFont(ofSize: 11),
                                     range: NSRange(location: 0, length: credits.length))
                NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
                NSApp.activate(ignoringOtherApps: true)
            }
        }

        CommandMenu("Módulos") {
            ForEach(Array(Module.allCases.enumerated()), id: \.element) { i, m in
                if i < Self.keys.count {
                    Button(m.title) { nav.selection = m }
                        .keyboardShortcut(KeyEquivalent(Self.keys[i]), modifiers: .command)
                } else {
                    Button(m.title) { nav.selection = m }
                }
            }
        }

        CommandMenu("Ações") {
            Button("Analisar") { analyze() }
                .keyboardShortcut("r")
            Button("Limpar Selecionados") { cleanSelected() }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(![.cleanup, .privacy].contains(nav.selection ?? .smartScan))
        }

        CommandGroup(replacing: .help) {
            Button("Página do FileDiet no GitHub") { NSWorkspace.shared.open(Self.repo) }
            Button("Relatar um problema…") {
                NSWorkspace.shared.open(Self.repo.appendingPathComponent("issues/new"))
            }
            Button("Notas das versões") {
                NSWorkspace.shared.open(Self.repo.appendingPathComponent("releases"))
            }
            Divider()
            Button("Mostrar o registro do atualizador no Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([UpdaterLog.url])
            }
        }
    }

    private func analyze() {
        switch nav.selection ?? .smartScan {
        case .smartScan, .cleanup: cleanup.scan()
        case .uninstaller: Task { await uninstaller.reload() }
        case .largeFiles: largeFiles.startScan()
        case .duplicates: duplicates.startScan()
        case .diskMap: diskMap.startScan()
        case .startup: Task { await startup.reload() }
        case .maintenance: break
        case .privacy: privacy.scan()
        case .security: security.refresh()
        case .appUpdates: appUpdates.refresh()
        }
    }

    private func cleanSelected() {
        switch nav.selection ?? .smartScan {
        case .cleanup: cleanup.cleanSelected()
        case .privacy: privacy.cleanSelected()
        default: break
        }
    }
}

/// Janela de Ajustes (⌘,).
struct SettingsView: View {
    @ObservedObject var model: UpdaterModel
    @ObservedObject var monitor: MonitorModel

    var body: some View {
        Form {
            Section("Atualizações") {
                Toggle("Verificar atualizações automaticamente", isOn: $model.autoCheck)
                Text("O FileDiet consulta o GitHub ao abrir e a cada 24 horas. Quando houver versão nova, você escolhe se quer atualizar.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Verificar agora") { model.checkManually() }
                    .disabled(model.isBusy)
            }
            MonitorSettingsSections(model: monitor)
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { monitor.refreshLoginStatus() }
    }
}
