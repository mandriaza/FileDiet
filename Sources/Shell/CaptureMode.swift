import AppKit
import SwiftUI

/// Capturas do README feitas pelo próprio app (método padrão, pedido do dono em 2026-12-18):
///
///     filediet --capture <pasta> [pasta-demo]      (use Tools/capturas.sh, que cria a pasta-demo)
///
/// Abre a janela de verdade atrás das outras, sem ativar o app nem mexer em mouse e teclado, com dados de
/// demonstração (pastas de /Applications e pastas fictícias no lugar das pessoais). Passa por cada módulo
/// e grava a janela com `screencapture -l`, em 2x nas telas Retina. Encerra no fim.
@MainActor
enum CaptureMode {
    static let size = NSSize(width: 1288, height: 820)

    /// Módulo e nome do arquivo em docs/screenshots.
    static let shots: [(Module, String)] = [
        (.smartScan, "escaneamento-rapido"), (.cleanup, "limpeza"), (.uninstaller, "desinstalador"),
        (.largeFiles, "grandes-e-antigos"), (.duplicates, "duplicados"), (.diskMap, "mapa-do-disco"),
        (.startup, "itens-de-inicio"), (.maintenance, "manutencao"), (.privacy, "privacidade"),
        (.security, "seguranca"), (.appUpdates, "atualizacoes-de-apps"),
    ]

    /// Mede a CPU do próprio app parado num módulo: `filediet --cpu <módulo> [segundos]`.
    /// Janela real atrás das outras, sem escaneamento; imprime "CPU <módulo> <média>%".
    /// FD_SETTLE=<s> espera antes de medir (padrão 3); FD_SHOT=<arquivo.png> grava a janela no fim;
    /// FD_CELEBRATE=<bytes> abre a comemoração 1 s depois de abrir (sem som).
    static func measureIfRequested() {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--cpu"), a.count > i + 1, let module = Module(rawValue: a[i + 1]) else { return }
        let seconds = a.count > i + 2 ? Double(a[i + 2]) ?? 10 : 10
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let nav = Navigation()
        nav.selection = module
        let models = AppModels()
        let root = RootView(models: models, nav: nav)
            .frame(width: size.width, height: size.height)
            .preferredColorScheme(SelfTest.renderScheme)
            .environment(\.controlActiveState, .key)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "FileDiet"
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: SelfTest.renderScheme == .light ? .aqua : .darkAqua)
        window.contentViewController = NSHostingController(rootView: root)
        window.setContentSize(size)
        window.center()
        window.orderBack(nil)
        if let b = ProcessInfo.processInfo.environment["FD_CELEBRATE"].flatMap(Int64.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { models.cleanup.celebrate(b, sound: false) }
        }
        let settle = Double(ProcessInfo.processInfo.environment["FD_SETTLE"] ?? "3") ?? 3
        func cpu() -> Double {
            var r = rusage(); getrusage(RUSAGE_SELF, &r)
            return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6
        }
        // Timers e app.run(): um laço de espera próprio gastaria a CPU que se quer medir.
        Timer.scheduledTimer(withTimeInterval: settle, repeats: false) { _ in
            let c0 = cpu(), t0 = Date()
            Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
                let pct = (cpu() - c0) / Date().timeIntervalSince(t0) * 100
                if let shot = ProcessInfo.processInfo.environment["FD_SHOT"] {
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                    p.arguments = ["-l", String(window.windowNumber), "-o", "-x", shot]
                    try? p.run(); p.waitUntilExit()
                }
                let visible = window.occlusionState.contains(.visible)
                print(String(format: "CPU %@ %.1f%% (janela %@)", module.rawValue, pct, visible ? "visível" : "coberta"))
                exit(0)
            }
        }
        app.run()
    }

    static func runIfRequested() {
        measureIfRequested()
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--capture"), a.count > i + 1 else { return }
        let out = URL(fileURLWithPath: a[i + 1])
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()

        let demo = a.count > i + 2 ? URL(fileURLWithPath: a[i + 2]) : nil
        let models = demoModels(demo)
        let nav = Navigation()
        let root = RootView(models: models, nav: nav)
            .frame(width: size.width, height: size.height)
            .preferredColorScheme(SelfTest.renderScheme)
            // A janela fica atrás das outras (inativa); desenha os controles como numa janela ativa.
            .environment(\.controlActiveState, .key)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "FileDiet"
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: SelfTest.renderScheme == .light ? .aqua : .darkAqua)
        window.contentViewController = NSHostingController(rootView: root)
        window.setContentSize(size)
        window.center()
        window.orderBack(nil)

        wait(14) // escaneamentos de demonstração
        if let file = ProcessInfo.processInfo.environment["FD_REPORT"] {
            try? Report.markdown(models).write(toFile: file, atomically: true, encoding: .utf8)
        }
        var failed = 0
        for (module, name) in shots {
            nav.selection = module
            wait(module == .largeFiles || module == .duplicates || module == .diskMap ? 3 : 1.5)
            let file = out.appendingPathComponent(name + ".png").path
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-l", String(window.windowNumber), "-o", "-x", file]
            try? p.run()
            p.waitUntilExit()
            if p.terminationStatus == 0, FileManager.default.fileExists(atPath: file) {
                print("OK \(name)")
            } else {
                print("ERRO \(name)"); failed += 1
            }
        }
        exit(failed == 0 ? 0 : 1)
    }

    private static func demoModels(_ demo: URL?) -> AppModels {
        let m = AppModels()
        let apps = URL(fileURLWithPath: "/Applications")
        let home = CleanupCatalog.home
        m.cleanup.demoHotspots = [
            .init(path: home + "/Movies/Projetos de vídeo", bytes: 16_200_000_000),
            .init(path: home + "/Library/Developer/Xcode/DerivedData", bytes: 8_300_000_000),
            .init(path: home + "/Downloads", bytes: 2_270_000_000),
            .init(path: home + "/Documents/Fotos antigas", bytes: 1_130_000_000),
        ]
        m.cleanup.scan()
        m.appUpdates.loadDemo()
        m.largeFiles.root = demo?.appendingPathComponent("Grandes") ?? apps
        m.largeFiles.startScan()
        m.duplicates.roots = [demo?.appendingPathComponent("Duplicados") ?? apps]
        m.duplicates.minSize = 1_000_000
        m.duplicates.startScan()
        m.diskMap.useFolder(apps.path)
        m.diskMap.startScan()
        return m
    }

    private static func wait(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }
}
