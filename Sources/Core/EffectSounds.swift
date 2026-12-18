import AppKit

/// Sons curtos e discretos ao terminar escaneamento e limpeza. Desligados por padrão (Ajustes › Efeitos).
/// Usa sons do próprio macOS, em volume baixo.
@MainActor
final class EffectSounds: ObservableObject {
    static let shared = EffectSounds()
    private static let key = "effects.sounds"

    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: Self.key) }
    }

    private init() {
        enabled = UserDefaults.standard.bool(forKey: Self.key)
    }

    enum Event {
        case scanDone, cleanupDone
        var soundName: String { self == .scanDone ? "Tink" : "Glass" }
    }

    func play(_ event: Event) {
        guard enabled, let s = NSSound(named: event.soundName) else { return }
        s.volume = 0.35
        s.play()
    }
}
