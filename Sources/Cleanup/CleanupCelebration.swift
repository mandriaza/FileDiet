import SwiftUI

/// Por cima da área de conteúdo quando uma limpeza termina: confete que estoura do centro e cai,
/// e um selo com o total liberado contando. Some sozinho (o modelo tira `celebration` depois de ≈3 s).
/// Não bloqueia cliques. Com "Reduzir movimento", só o selo, sem confete.
struct CleanupCelebrationOverlay: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        ZStack {
            if let bytes = model.celebration {
                CleanupCelebration(bytes: bytes)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.spring(duration: 0.45), value: model.celebration)
        .allowsHitTesting(false)
    }
}

struct CleanupCelebration: View {
    let bytes: Int64
    /// Fixo para o modo de teste mostrar o confete no ar; nil = começa agora.
    var frozenElapsed: Double?
    @StateObject private var clock = CelebrationClock()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if !reduceMotion {
                TimelineView(.animation(paused: frozenElapsed != nil)) { ctx in
                    ConfettiBurst(elapsed: frozenElapsed ?? ctx.date.timeIntervalSince(clock.start))
                }
            }
            VStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.gradient)
                CountingBytes(bytes: bytes)
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                Text("liberados").font(.title3).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 40).padding(.vertical, 26)
            .background(Theme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.green.opacity(0.4)))
            .shadow(color: Theme.green.opacity(0.35), radius: 30)
        }
    }
}

@MainActor
final class CelebrationClock: ObservableObject {
    let start = Date()
}

/// Confete calculado só do tempo: cada pedaço sai do centro com velocidade e ângulo próprios, cai com
/// gravidade, gira e some no fim. Desenhado num Canvas.
private struct ConfettiBurst: View {
    let elapsed: Double

    private static let count = 90
    private static let duration = 3.0
    private static let colors: [Color] = [Theme.green, Theme.teal, .white, Color(red: 0.98, green: 0.80, blue: 0.30),
                                          Color(red: 0.62, green: 0.45, blue: 0.95)]

    var body: some View {
        Canvas { ctx, size in
            let t = elapsed
            guard t < Self.duration else { return }
            let c = CGPoint(x: size.width / 2, y: size.height * 0.45)
            let fade = max(0, 1 - max(0, t - 2.0))
            for i in 0..<Self.count {
                let seed = Double(i)
                // Leque para cima (±75° da vertical), cada pedaço com velocidade sorteada.
                let angle: Double = -Double.pi / 2 + (rand(seed, 1) - 0.5) * 2.6
                let speed: Double = 220 + 480 * rand(seed, 2)
                let vx: Double = cos(angle) * speed
                let vy: Double = sin(angle) * speed
                let drag: Double = 1 - min(0.6, t * 0.25)
                let x: Double = Double(c.x) + vx * t * drag
                let y: Double = Double(c.y) + vy * t * drag + 0.5 * 700 * t * t
                let spin: Double = t * (4 + 6 * rand(seed, 3)) + seed
                let w: Double = 5 + 5 * rand(seed, 4)
                var piece = ctx
                piece.translateBy(x: x, y: y)
                piece.rotate(by: .radians(spin))
                piece.scaleBy(x: 1, y: abs(cos(spin * 0.7)) * 0.8 + 0.2)
                let rect = CGRect(x: -w / 2, y: -w / 4, width: w, height: w / 2)
                piece.fill(Path(roundedRect: rect, cornerRadius: 1),
                           with: .color(Self.colors[i % Self.colors.count].opacity(fade)))
            }
        }
    }

    /// Sorteio fixo por pedaço (o mesmo a cada quadro), entre 0 e 1.
    private func rand(_ seed: Double, _ k: Double) -> Double {
        let v = sin(seed * 12.9898 + k * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
}
