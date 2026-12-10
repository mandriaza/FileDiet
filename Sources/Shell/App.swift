import AppKit
import SwiftUI

@main
struct FileDietApp: App {
    @StateObject private var cleanup = CleanupModel()
    @StateObject private var uninstaller = UninstallerModel()
    @StateObject private var largeFiles = LargeFilesModel()
    @StateObject private var diskMap = DiskMapModel()
    @StateObject private var startup = StartupModel()
    @StateObject private var maintenance = MaintenanceModel()
    @StateObject private var privacy = PrivacyModel()
    @StateObject private var updater = UpdaterModel()

    var body: some Scene {
        WindowGroup("FileDiet") {
            RootView(cleanup: cleanup, uninstaller: uninstaller, largeFiles: largeFiles, diskMap: diskMap,
                     startup: startup, maintenance: maintenance, privacy: privacy)
                .frame(minWidth: 900, minHeight: 600)
                .preferredColorScheme(.dark)
                .task { updater.checkOnLaunch() }
        }
        .windowResizability(.contentMinSize)
        .commands { UpdaterCommands(model: updater) }
    }
}

struct RootView: View {
    @ObservedObject var cleanup: CleanupModel
    @ObservedObject var uninstaller: UninstallerModel
    @ObservedObject var largeFiles: LargeFilesModel
    @ObservedObject var diskMap: DiskMapModel
    @ObservedObject var startup: StartupModel
    @ObservedObject var maintenance: MaintenanceModel
    @ObservedObject var privacy: PrivacyModel
    @StateObject private var nav = Navigation()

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
                case .diskMap: DiskMapView(model: diskMap)
                case .startup: StartupView(model: startup)
                case .maintenance: MaintenanceView(model: maintenance)
                case .privacy: PrivacyView(model: privacy)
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
