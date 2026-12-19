import AppKit
import SwiftUI

@main
struct FileDietApp: App {
    /// Modelos dos módulos: criados uma vez e NÃO observados aqui. Cada view de módulo observa o seu;
    /// se o App observasse, qualquer progresso refaria cena, menus e janela inteiros.
    private let models: AppModels
    private let nav: Navigation
    @StateObject private var menuBar: MenuBarSetting
    /// Não observado aqui: as medições mudam a cada poucos segundos e refariam o App inteiro.
    /// Quem mostra as medições (rótulo e janela da barra, Ajustes) observa o monitor por conta própria.
    private let monitor: MonitorModel

    init() {
        SelfTest.runIfRequested()
        models = AppModels()
        nav = Navigation()
        let setting = MenuBarSetting()
        _menuBar = StateObject(wrappedValue: setting)
        monitor = MonitorModel(menuBar: setting)
        // Janela única: sem abas (e sem os itens de abas nos menus Visualizar e Janela).
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        Window("FileDiet", id: "main") {
            RootView(models: models, nav: nav, monitor: monitor)
                .frame(minWidth: 900, minHeight: 600)
                .task { models.updater.checkOnLaunch() }
        }
        .windowResizability(.contentMinSize)
        .commands {
            AppCommands(nav: nav, models: models)
            UpdaterCommands(model: models.updater)
        }

        MenuBarExtra(isInserted: $menuBar.isShown) {
            MenuBarContent(model: monitor, nav: nav, cleanup: models.cleanup)
        } label: {
            MenuBarLabel(model: monitor)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView(model: models.updater, monitor: monitor) }
    }
}

struct RootView: View {
    let models: AppModels
    /// Só a seleção da barra lateral: muda pouco. O disco do rodapé fica em `DiskFooter`.
    @ObservedObject var nav: Navigation
    var monitor: MonitorModel? = nil
    @ObservedObject private var fda = FullDiskAccessGuide.shared

    var body: some View {
        NavigationSplitView {
            List(selection: $nav.selection) {
                ForEach(SidebarGroup.allCases) { g in
                    Section {
                        ForEach(g.modules) { m in
                            Label { Text(m.title).font(.system(size: 13, weight: .medium)) }
                                icon: { ModuleIcon(module: m, size: 26) }
                                .padding(.vertical, 3)
                                .tag(m)
                        }
                    } header: {
                        Text(g.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    if monitor != nil {
                        SidebarSettingsButton(updater: models.updater, selected: nav.showSettings) {
                            nav.selection = nil
                            nav.showSettings = true
                        }
                        Divider()
                    }
                    DiskFooter()
                }
            }
        } detail: {
            Group {
                if nav.showSettings, let monitor {
                    InlineSettings(model: models.updater, monitor: monitor)
                } else {
                switch nav.selection ?? .smartScan {
                case .smartScan: SmartScanView(model: models.cleanup, navigate: { nav.selection = $0 },
                                                openInMap: { path in
                                                    models.diskMap.useFolder(path)
                                                    models.diskMap.startScan()
                                                    nav.selection = .diskMap
                                                })
                case .cleanup: CleanupView(model: models.cleanup)
                case .uninstaller: UninstallerView(model: models.uninstaller)
                case .largeFiles: LargeFilesView(model: models.largeFiles)
                    .onAppear {
                        // Abre Duplicados na mesma pasta, só com arquivos do tamanho deste: conferência rápida.
                        let (large, dup) = (models.largeFiles, models.duplicates)
                        large.showInDuplicates = { item in
                            dup.mode = .files
                            dup.roots = [large.root]
                            dup.minSize = DuplicatesModel.sizeOptions.map(\.bytes).filter { $0 <= item.size }.max() ?? dup.minSize
                            dup.startScan()
                            nav.selection = .duplicates
                        }
                    }
                case .duplicates: DuplicatesView(model: models.duplicates)
                case .diskMap: DiskMapView(model: models.diskMap)
                case .startup: StartupView(model: models.startup)
                case .maintenance: MaintenanceView(model: models.maintenance)
                case .privacy: PrivacyView(model: models.privacy)
                case .security: SecurityView(model: models.security)
                case .appUpdates: AppUpdatesView(model: models.appUpdates)
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { CleanupCelebrationOverlay(model: models.cleanup) }
            .safeAreaInset(edge: .top, spacing: 0) { UpdateBanner(model: models.updater) }
            .background(ModuleBackground(module: nav.selection ?? .smartScan))
        }
        .sheet(isPresented: $fda.isShowing) { FullDiskAccessSheet(guide: fda) }
        .onChange(of: fda.grantedCount) {
            // Acesso recém-liberado: mede de novo o que já tinha sido medido sem ele.
            if models.cleanup.hasResults { models.cleanup.scan() }
            if models.privacy.hasResults { models.privacy.scan() }
            if models.largeFiles.phase == .done && models.largeFiles.denied > 0 { models.largeFiles.startScan() }
            if models.duplicates.phase == .done && models.duplicates.denied > 0 { models.duplicates.startScan() }
            models.security.refresh()
        }
    }
}

/// Rodapé da barra lateral com o espaço em disco. Tem modelo próprio para que a leitura periódica
/// refaça só este trecho, não a janela inteira.
private struct DiskFooter: View {
    @StateObject private var status = DiskStatus()

    var body: some View {
        content.onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in status.refresh() }
    }

    @ViewBuilder
    private var content: some View {
        if let d = status.disk {
            let used = Double(d.total - d.free) / Double(max(d.total, 1))
            let tint: Color = used > 0.9 ? .red : used > 0.75 ? .orange : Theme.green
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(tint.opacity(0.18), lineWidth: 6)
                    Circle().trim(from: 0, to: used)
                        .stroke(AngularGradient(colors: [tint.opacity(0.7), tint], center: .center),
                                style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: tint.opacity(0.5), radius: 4)
                    Image(systemName: "internaldrive.fill").font(.system(size: 13)).foregroundStyle(tint)
                }
                .frame(width: 42, height: 42)
                .animation(.easeOut(duration: 0.8), value: used)
                VStack(alignment: .leading, spacing: 1) {
                    Text(formatBytes(d.free)).font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit().contentTransition(.numericText())
                    Text("livres de \(formatBytes(d.total))").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
            .padding(.horizontal, 10).padding(.bottom, 10)
        }
    }
}

/// Ajustes ao alcance na própria janela, no pé da barra lateral (não só no menu da barra de cima).
/// Ponto verde quando há versão nova.
private struct SidebarSettingsButton: View {
    @ObservedObject var updater: UpdaterModel
    let selected: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Color.gray.gradient, in: RoundedRectangle(cornerRadius: Design.Radius.xs, style: .continuous))
                Text("Ajustes")
                Spacer()
                if updater.newRelease != nil {
                    Circle().fill(Theme.green).frame(width: 7, height: 7).help("Nova versão disponível")
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(selected ? Color.accentColor.opacity(0.25) : .clear,
                        in: RoundedRectangle(cornerRadius: Design.Radius.s, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .help("Ajustes do FileDiet (⌘,)")
    }
}

/// Ajustes dentro da janela, com o mesmo cabeçalho dos módulos.
private struct InlineSettings: View {
    let model: UpdaterModel
    let monitor: MonitorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 26, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.40)], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ajustes").font(Design.Typo.metric)
                    Text("Atualizações, barra de menus e efeitos. Tudo vale na hora.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 8)
            SettingsView(model: model, monitor: monitor)
        }
    }
}

/// Faixa no topo da janela quando há versão nova: "Atualizar" abre a janela da atualização.
struct UpdateBanner: View {
    @ObservedObject var model: UpdaterModel

    var body: some View {
        Group {
            if let r = model.bannerRelease {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.gradient)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Nova versão disponível: FileDiet \(r.version.description)").font(.callout.bold())
                        Text("Você usa a \(model.currentVersionText).").font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    Button("Atualizar") { model.showUpdate() }
                        .primaryActionStyle()
                    Button { withAnimation(.easeOut(duration: 0.2)) { model.hideBanner() } } label: {
                        Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Fechar (a atualização segue no menu FileDiet)")
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .floatingGlass(cornerRadius: Design.Radius.l)
                .overlay(RoundedRectangle(cornerRadius: Design.Radius.l).strokeBorder(Theme.green.opacity(0.35)))
                .padding(.horizontal, 16).padding(.top, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.bannerRelease?.version.description)
    }
}

@MainActor
final class DiskStatus: ObservableObject {
    @Published private(set) var disk = DiskUsage.disk()

    /// Só publica quando o valor muda, para não refazer a view à toa.
    func refresh() {
        let new = DiskUsage.disk()
        if new?.total != disk?.total || new?.free != disk?.free { disk = new }
    }
}

/// Contêiner dos modelos dos módulos, criado uma vez no `init` do App. Não é observável de propósito.
@MainActor
final class AppModels {
    let cleanup = CleanupModel()
    let uninstaller = UninstallerModel()
    let largeFiles = LargeFilesModel()
    let duplicates = DuplicatesModel()
    let diskMap = DiskMapModel()
    let startup = StartupModel()
    let maintenance = MaintenanceModel()
    let privacy = PrivacyModel()
    let security = SecurityModel()
    let appUpdates = AppUpdatesModel()
    let updater = UpdaterModel()
}

/// Estado da janela. (Sem Xcode, o @State do SwiftUI não compila: o estado fica em ObservableObject.)
@MainActor
final class Navigation: ObservableObject {
    @Published var selection: Module? = .smartScan {
        didSet { if selection != nil { showSettings = false } }
    }
    /// Ajustes abertos dentro da janela (item da barra lateral, acima do disco).
    @Published var showSettings = false
}

/// Menus do app: Módulos (⌘1…⌘8), Ações, Editar enxuto, Ajuda com links do projeto.
struct AppCommands: Commands {
    let nav: Navigation
    let models: AppModels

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
        CommandGroup(replacing: .importExport) {
            Button("Exportar Relatório…") { Report.export(models) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
        }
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
            CleanSelectedButton(nav: nav) { cleanSelected() }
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
        case .smartScan, .cleanup: models.cleanup.scan()
        case .uninstaller: Task { await models.uninstaller.reload() }
        case .largeFiles: models.largeFiles.startScan()
        case .duplicates: models.duplicates.startScan()
        case .diskMap: models.diskMap.startScan()
        case .startup: Task { await models.startup.reload() }
        case .maintenance: break
        case .privacy: models.privacy.scan()
        case .security: models.security.refresh()
        case .appUpdates: models.appUpdates.refresh()
        }
    }

    private func cleanSelected() {
        switch nav.selection ?? .smartScan {
        case .cleanup: models.cleanup.cleanSelected()
        case .privacy: models.privacy.cleanSelected()
        default: break
        }
    }
}

/// Botão do menu Ações: observa só a navegação (muda pouco) para habilitar/desabilitar.
private struct CleanSelectedButton: View {
    @ObservedObject var nav: Navigation
    let action: () -> Void

    var body: some View {
        Button("Limpar Selecionados", action: action)
            .keyboardShortcut(.delete, modifiers: [.command, .shift])
            .disabled(![.cleanup, .privacy].contains(nav.selection ?? .smartScan))
    }
}

/// Cartão de Ajustes: ícone colorido, título e conteúdo, estilo Central de Controle.
struct SettingsCard<Content: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(LinearGradient(colors: [tint.opacity(0.9), tint], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: Design.Radius.s, style: .continuous))
                    .shadow(color: tint.opacity(0.35), radius: 4, y: 2)
                Text(title).font(.system(size: 16, weight: .semibold, design: .rounded))
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Theme.panel.opacity(0.85), in: RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous).strokeBorder(.primary.opacity(0.07)))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }
}

/// Linha com interruptor grande e texto curto.
struct SettingsToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        // Interruptor sempre na borda direita do cartão, como na Central de Controle.
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.large)
        }
    }
}

/// Janela de Ajustes (⌘,).
struct SettingsView: View {
    @ObservedObject var model: UpdaterModel
    @ObservedObject var monitor: MonitorModel
    @ObservedObject private var sounds = EffectSounds.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SettingsCard(symbol: "arrow.triangle.2.circlepath", tint: Color(red: 0.35, green: 0.70, blue: 1.0),
                             title: "Atualizações") {
                    SettingsToggleRow(title: "Verificar automaticamente",
                                      detail: "Consulta o GitHub ao abrir e a cada 15 minutos. Você decide se atualiza.",
                                      isOn: $model.autoCheck)
                    Button("Verificar agora") { model.checkManually() }
                        .disabled(model.isBusy)
                }
                MonitorSettingsSections(model: monitor)
                SettingsCard(symbol: "speaker.wave.2.fill", tint: Color(red: 0.93, green: 0.36, blue: 0.45),
                             title: "Efeitos") {
                    SettingsToggleRow(title: "Sons ao terminar",
                                      detail: "Sons curtos, em volume baixo. Animações seguem \"Reduzir movimento\".",
                                      isOn: $sounds.enabled)
                }
            }
            .padding(.horizontal, 28).padding(.vertical, 16)
        }
        .scrollContentBackground(.hidden)
        .frame(minWidth: 480, maxWidth: 640, idealHeight: 720)
        .onAppear { monitor.refreshLoginStatus() }
    }
}

/// Seções da barra lateral.
enum SidebarGroup: String, CaseIterable, Identifiable {
    case clean, space, protect
    var id: String { rawValue }
    var title: String {
        switch self { case .clean: "Limpeza"; case .space: "Espaço"; case .protect: "Proteção e cuidado" }
    }
    var modules: [Module] {
        switch self {
        case .clean: [.smartScan, .cleanup, .uninstaller]
        case .space: [.largeFiles, .duplicates, .diskMap]
        case .protect: [.startup, .maintenance, .privacy, .security, .appUpdates]
        }
    }
}
