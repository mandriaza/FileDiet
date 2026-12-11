import Foundation
import UserNotifications

/// Notificações do sistema. Só funciona com o app empacotado (.app); fora dele (testes em linha de
/// comando) não faz nada. Nunca é usada para limpar nada: só para avisar.
@MainActor
enum Notifier {
    private static var available: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    /// Pede permissão (uma vez; o macOS lembra a resposta). Devolve se pode notificar.
    static func requestAuthorization() async -> Bool {
        guard available else { return false }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
    }

    /// Mostra uma notificação. `id` repetido substitui a anterior (não empilha avisos iguais).
    static func post(id: String, title: String, body: String) async {
        guard available, await requestAuthorization() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
