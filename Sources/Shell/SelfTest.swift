import AppKit
import SwiftUI

/// Modo de teste sem janela, para conferir telas sem abrir nem mexer no app do usuário:
///
///     FileDiet.app/Contents/MacOS/FileDiet --render <tela> <saida.png> [pasta]
///
/// Monta a tela fora da tela (SwiftUI `ImageRenderer`), com dados reais (as varreduras rodam de verdade
/// sobre a pasta indicada), grava o PNG e encerra. Nenhuma janela aparece.
@MainActor
enum SelfTest {
    /// Telas disponíveis. Cada funcionalidade nova registra a sua aqui.
    static let screens: [String: (_ folder: String?) -> AnyView] = [
        "settings": { _ in AnyView(SettingsView(model: UpdaterModel(), monitor: MonitorModel(live: false))) },
        "menubar": { _ in
            let m = MonitorModel(live: false); m.loadDemo()
            return AnyView(MonitorMenuView(model: m, openApp: {}, quickScan: {}, openSettings: {}).fixedSize().padding(40)
                .background(Theme.panel))
        },
        "uninstaller-extensions": { _ in AnyView(UninstallerView(model: UninstallerModel.demo(.extensions))) },
        "uninstaller-history": { _ in AnyView(UninstallerView(model: UninstallerModel.demo(.history))) },
        "duplicates-files": { folder in AnyView(DuplicatesView(model: duplicatesDemo(.files, folder))) },
        "duplicates-photos": { folder in AnyView(DuplicatesView(model: duplicatesDemo(.photos, folder))) },
        "cleanup-preview": { folder in AnyView(CleanupPreviewSheet(model: CleanupPreviewModel.demo(folder: folder),
                                                                    confirm: {}, cancel: {})) },
        "duplicates-empty": { _ in AnyView(DuplicatesView(model: DuplicatesModel())) },
        "security": { _ in AnyView(SecurityView(model: SecurityModel())) },
        "security-demo": { folder in AnyView(SecurityView(model: { let m = SecurityModel(); m.tccPathOverride = folder; return m }())) },
        "security-lower": { folder in AnyView(SecurityLowerPreview(model: { let m = SecurityModel(); m.tccPathOverride = folder; return m }())) },
        "security-lower-noaccess": { _ in AnyView(SecurityLowerPreview(model: { let m = SecurityModel(); m.simulateNoFullDiskAccess = true; return m }())) },
        "security-noaccess": { _ in AnyView(SecurityView(model: { let m = SecurityModel(); m.simulateNoFullDiskAccess = true; return m }())) },
        "growth": { _ in GrowthDemo.view(withData: true) },
        "growth-empty": { _ in GrowthDemo.view(withData: false) },
        "heavy-apps": { _ in AnyView(HeavyAppsCard().padding(24).frame(maxHeight: .infinity, alignment: .top)) },
        "maintenance": { _ in AnyView(MaintenanceView(model: MaintenanceModel())) },
        "maintenance-tasks": { _ in
            let m = MaintenanceModel()
            let ids: [MaintenanceTaskID] = [.reindexMail, .clearQuickLook, .resetLaunchpad, .restartDock, .restartFinder, .purgeableSpace]
            return AnyView(ScrollView { VStack(spacing: 10) {
                ForEach(m.tasks.filter { ids.contains($0.id) }) { MaintenanceTaskCard(model: m, task: $0) }
            }.padding(24) })
        },
        "app-updates": { _ in
            let m = AppUpdatesModel(); m.loadDemo(); return AnyView(AppUpdatesView(model: m))
        },
        "smartscan-idle": { _ in AnyView(SmartScanView(model: CleanupModel(), navigate: { _ in })) },
        "smartscan": { _ in
            let m = CleanupModel(); m.scan()
            return AnyView(SmartScanView(model: m, navigate: { _ in }))
        },
        "cleanup": { _ in let m = CleanupModel(); m.scan(); return AnyView(CleanupView(model: m)) },
        "largefiles": { _ in AnyView(LargeFilesView(model: LargeFilesModel())) },
        "diskmap": { _ in AnyView(DiskMapView(model: DiskMapModel())) },
        "startup": { _ in AnyView(StartupView(model: StartupModel())) },
        "privacy": { _ in AnyView(PrivacyView(model: PrivacyModel())) },
        "duplicates-versions": { _ in let m = DuplicatesModel(); m.mode = .versions; return AnyView(DuplicatesView(model: m)) },
        "fda-guide": { _ in AnyView(FullDiskAccessSheet(guide: FullDiskAccessGuide.shared).background(Theme.panel)) },
        "update-banner": { _ in
            let u = UpdaterModel(); u.loadDemo()
            return AnyView(VStack(spacing: 0) {
                UpdateBanner(model: u)
                SmartScanView(model: CleanupModel(), navigate: { _ in })
            }.background(Theme.background))
        },
        "celebration": { _ in
            AnyView(ZStack {
                SmartScanView(model: CleanupModel(), navigate: { _ in })
                CleanupCelebration(bytes: 7_540_000_000, frozenElapsed: 1.9)
            })
        },
        "sidebar-icons": { _ in
            AnyView(List(Module.allCases) { m in
                Label { Text(m.title) } icon: { ModuleIcon(module: m, size: 22) }.padding(.vertical, 2)
            }.frame(width: 240))
        },
        "app-updates-empty": { _ in AnyView(AppUpdatesView(model: AppUpdatesModel())) },
    ]

    /// `FileDiet --scan <alvo|all>`: mede alvos da Limpeza de verdade, imprime o total e os maiores itens
    /// e encerra. Só lê; nada é apagado.
    static func runScan(_ id: String) -> Never {
        if id == "hotspots" {
            let fmt = ByteCountFormatter()
            for f in SpaceHotspots.find() { print("\(fmt.string(fromByteCount: f.bytes))\t\(f.label)") }
            exit(0)
        }
        if id == "diskmap" {
            // `--scan diskmap [pasta]`: varre a pasta como o Mapa de disco (padrão: pasta pessoal) e imprime o resumo.
            let a = CommandLine.arguments
            let i = a.firstIndex(of: "diskmap") ?? 0
            let root = a.count > i + 1 ? a[i + 1] : FileManager.default.homeDirectoryForCurrentUser.path
            let t0 = Date()
            let tree = DiskMapScanner.scan(rootPath: root, progress: DiskMapScanProgress())
            let fmt = ByteCountFormatter()
            print("diskmap\t\(fmt.string(fromByteCount: tree?.size ?? 0))\t\(tree?.fileCount ?? 0) arquivos\t\(String(format: "%.1f", Date().timeIntervalSince(t0))) s")
            exit(0)
        }
        if id == "versions" {
            // `--scan versions [pasta] [MB mínimos]`: grupos de versões repetidas (padrão: pasta pessoal, 100 MB).
            let a = CommandLine.arguments
            let i = a.firstIndex(of: "versions") ?? 0
            let root = a.count > i + 1 ? URL(fileURLWithPath: a[i + 1]) : FileManager.default.homeDirectoryForCurrentUser
            let mb = a.count > i + 2 ? Int64(a[i + 2]) ?? 100 : 100
            let box = VersionsBox()
            DuplicatesScanner.runVersions(roots: [root], minSize: mb * 1_000_000, flag: DupCancelFlag()) { e in
                if case let .group(files) = e { box.add(files) }
            }
            let fmt = ByteCountFormatter()
            for files in box.groups {
                let g = DupGroup(id: 0, files: files, photos: false, newest: true)
                print("\(DupGroupName.base(g.keeper.name))\t\(files.count) versões\t\(fmt.string(fromByteCount: g.reclaimable)) liberáveis\tfica: \(g.keeper.name)")
            }
            exit(0)
        }
        let targets = CleanupCatalog.all.filter { id == "all" || $0.id == id }
        guard !targets.isEmpty else {
            fputs("alvo desconhecido: \(id). Opções: all, \(CleanupCatalog.all.map(\.id).joined(separator: ", "))\n", stderr)
            exit(2)
        }
        let fmt = ByteCountFormatter()
        for t in targets where !t.needsAdmin {
            let c = CleanupScanner.measure(t)
            guard !c.existing.isEmpty else { continue }
            print("\(t.id)\t\(fmt.string(fromByteCount: c.bytes))\t\(c.items.count) itens\(c.partial ? " (parcial)" : "")")
            for item in c.items.prefix(8) {
                print("  \(fmt.string(fromByteCount: item.bytes))\t\(item.name)\(item.blockedReason.map { "  [\($0)]" } ?? "")")
            }
        }
        exit(0)
    }

    /// Tamanho da imagem: `FILEDIET_RENDER_SIZE=680x548` (padrão 900x640), para conferir telas em
    /// janelas pequenas e grandes.
    /// `FILEDIET_RENDER_MODULE=<módulo>` (ex.: duplicates) desenha o fundo vivo desse módulo.
    /// `FILEDIET_RENDER_APPEARANCE=light` desenha no modo claro (padrão: escuro).
    static var renderScheme: ColorScheme {
        ProcessInfo.processInfo.environment["FILEDIET_RENDER_APPEARANCE"] == "light" ? .light : .dark
    }

    static var renderBackground: AnyView {
        let raw = ProcessInfo.processInfo.environment["FILEDIET_RENDER_MODULE"] ?? ""
        if let m = Module(rawValue: raw) { return AnyView(ModuleBackground(module: m)) }
        return AnyView(Theme.background)
    }

    static var renderSize: NSSize {
        let parts = (ProcessInfo.processInfo.environment["FILEDIET_RENDER_SIZE"] ?? "").split(separator: "x")
        guard parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]) else {
            return NSSize(width: 900, height: 640)
        }
        return NSSize(width: w, height: h)
    }

    static func runIfRequested() {
        let a = CommandLine.arguments
        CaptureMode.runIfRequested()
        if let i = a.firstIndex(of: "--access"), a.count > i + 1 { // abrir com `open`, senão vale o acesso do Terminal
            let lines = FullDiskAccess.probePaths.map { p -> String in
                let fd = open(p, O_RDONLY); if fd >= 0 { close(fd) }
                return "\(fd >= 0 ? "abre" : String(cString: strerror(errno))): \(p)"
            }
            try? (["granted=\(FullDiskAccess.isGranted())"] + lines).joined(separator: "\n").write(toFile: a[i + 1], atomically: true, encoding: .utf8)
            exit(0)
        }
        if let i = a.firstIndex(of: "--scan") { runScan(a.count > i + 1 ? a[i + 1] : "all") }
        guard let i = a.firstIndex(of: "--render"), a.count > i + 2 else { return }
        let name = a[i + 1], out = a[i + 2]
        let folder = a.count > i + 3 ? a[i + 3] : nil

        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        guard let make = screens[name] else {
            fputs("tela desconhecida: \(name). Opções: \(screens.keys.sorted().joined(separator: ", "))\n", stderr)
            exit(2)
        }
        let content = make(folder)
            .frame(width: renderSize.width, height: renderSize.height)
            .background(renderBackground)
            .preferredColorScheme(renderScheme)

        // Janela que nunca é mostrada: o AppKit monta a hierarquia de verdade (listas, controles) e
        // `cacheDisplay` desenha o conteúdo numa imagem.
        let size = renderSize
        let host = NSHostingView(rootView: content)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: renderScheme == .light ? .aqua : .darkAqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // Deixa as tarefas da tela (miniaturas, listas preguiçosas) rodarem antes da foto.
        let settle = Date().addingTimeInterval(Double(ProcessInfo.processInfo.environment["FILEDIET_RENDER_WAIT"] ?? "") ?? 1.5)
        while Date() < settle { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        host.layoutSubtreeIfNeeded()

        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds),
              (host.cacheDisplay(in: host.bounds, to: rep), true).1,
              let png = rep.representation(using: .png, properties: [:])
        else {
            fputs("não foi possível renderizar \(name)\n", stderr)
            exit(1)
        }
        do { try png.write(to: URL(fileURLWithPath: out)) } catch {
            fputs("não foi possível gravar \(out): \(error.localizedDescription)\n", stderr)
            exit(1)
        }
        print("OK \(name) → \(out)")
        exit(0)
    }

    /// Roda a varredura de verdade e espera terminar (até 90 s).
    static func waitUntilIdle(_ done: () -> Bool, timeout: TimeInterval = 90) {
        let end = Date().addingTimeInterval(timeout)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }

    private static func duplicatesDemo(_ mode: DuplicatesMode, _ folder: String?) -> DuplicatesModel {
        let m = DuplicatesModel()
        guard let folder else { return m }
        let url = URL(fileURLWithPath: folder)
        m.mode = mode
        m.minSize = 100_000
        m.roots = [url]
        m.startScan()
        waitUntilIdle { m.phase != .scanning }
        return m
    }
}

/// Junta os grupos emitidos pela varredura de versões (o `emit` é @Sendable).
final class VersionsBox: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var groups: [[DupFile]] = []
    func add(_ g: [DupFile]) { lock.lock(); groups.append(g); lock.unlock() }
}
