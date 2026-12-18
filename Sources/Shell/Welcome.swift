import SwiftUI
import Carbon
import UserNotifications

/// Primeira abertura: todas as permissões de uma vez, cada uma com o porquê (HIG › Privacy: explicar antes
/// do pedido do sistema). O Acesso Total ao Disco é obrigatório: sem ele a folha não fecha (decisão do dono).
@MainActor
final class WelcomeState: ObservableObject {
    static let shared = WelcomeState()
    private static let key = "welcome.perms.v1"

    enum Status: Equatable { case pending, granted, denied }

    @Published var isShowing: Bool
    @Published var disk: Status = .pending
    @Published var notifications: Status = .pending
    @Published var automation: Status = .pending
    @Published var askingAutomation = false
    private var poll: Timer?

    var allGranted: Bool { disk == .granted && notifications == .granted && automation == .granted }

    private init() {
        isShowing = !UserDefaults.standard.bool(forKey: Self.key) || !FullDiskAccess.isGranted()
        if isShowing { startPolling() }
    }

    func startPolling() {
        refresh()
        poll?.invalidate()
        poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            Task { @MainActor in WelcomeState.shared.refresh() }
        }
    }

    func refresh() {
        disk = FullDiskAccess.isGranted() ? .granted : .pending
        if automation != .granted { automation = Self.automationStatus() ?? automation }
        Task {
            let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            notifications = switch s {
            case .authorized, .provisional, .ephemeral: .granted
            case .denied: .denied
            default: .pending
            }
        }
    }

    /// Consulta sem perguntar. nil: o System Events não está aberto (não dá para saber sem pedir).
    nonisolated static func automationStatus() -> Status? {
        var target = AEAddressDesc()
        let id = "com.apple.systemevents"
        let made = id.withCString { AECreateDesc(typeApplicationBundleID, $0, id.utf8.count, &target) }
        guard made == noErr else { return nil }
        defer { AEDisposeDesc(&target) }
        switch AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false) {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        case OSStatus(errAEEventWouldRequireUserConsent): return .pending
        default: return nil
        }
    }

    func askDisk() { FullDiskAccessGuide.shared.show() }

    func askNotifications() {
        Task {
            _ = await Notifier.requestAuthorization()
            refresh()
            if notifications == .denied, let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    func askAutomation() {
        if automation == .denied,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url); return
        }
        askingAutomation = true
        Task.detached {
            let r = StartupScanner.loginItems() // abre o pedido do macOS uma vez
            await MainActor.run {
                let s = WelcomeState.shared
                s.askingAutomation = false
                if case .ok = r { s.automation = .granted } else if r == .denied { s.automation = .denied }
                s.refresh()
            }
        }
    }

    func finish() {
        UserDefaults.standard.set(true, forKey: Self.key)
        poll?.invalidate(); poll = nil
        isShowing = false
    }
}

struct WelcomeSheet: View {
    @ObservedObject var state = WelcomeState.shared

    var body: some View {
        VStack(spacing: 22) {
            CleanupHeroIcon(size: 72)
            VStack(spacing: 6) {
                Text("Bem-vindo ao FileDiet").font(.system(size: 26, weight: .bold, design: .rounded))
                Text("Libere tudo agora, uma vez só. O macOS lembra, e o FileDiet não pede de novo.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            VStack(spacing: 10) {
                PermissionRow(symbol: "lock.shield.fill", tint: Theme.green, title: "Acesso Total ao Disco",
                              detail: "Mede Downloads, Documentos, caches de outros apps e anexos do Mail. Um guia mostra os 5 cliques.",
                              status: state.disk, busy: false, action: state.askDisk)
                PermissionRow(symbol: "bell.badge.fill", tint: .orange, title: "Notificações",
                              detail: "Avisa quando o disco ou a Lixeira enchem. No máximo uma vez por dia.",
                              status: state.notifications, busy: false, action: state.askNotifications)
                PermissionRow(symbol: "gearshape.2.fill", tint: .blue, title: "Itens de início",
                              detail: "Deixa ver e desligar os apps que abrem sozinhos ao entrar (pelo System Events).",
                              status: state.automation, busy: state.askingAutomation, action: state.askAutomation)
            }
            HStack {
                Button("Sair") { NSApp.terminate(nil) }
                    .controlSize(.large)
                Spacer()
                if state.disk != .granted {
                    Text("O Acesso Total ao Disco é obrigatório.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Começar") { state.finish() }
                    .primaryActionStyle()
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(state.disk != .granted)
            }
        }
        .padding(28)
        .frame(width: 520)
        .onAppear { state.startPolling() }
    }
}

private struct PermissionRow: View {
    let symbol: String, tint: Color, title: String, detail: String
    let status: WelcomeState.Status
    let busy: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.bold())
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 10)
            Group {
                if status == .granted {
                    Label("Liberado", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.green)
                        .font(.callout.weight(.semibold)).transition(.scale.combined(with: .opacity))
                } else if busy {
                    ProgressView().controlSize(.small)
                } else {
                    Button(status == .denied ? "Abrir Ajustes" : "Permitir", action: action)
                }
            }
            .frame(minWidth: 96, alignment: .trailing)
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(status == .granted ? Theme.green.opacity(0.45) : .white.opacity(0.06)))
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: status)
    }
}
