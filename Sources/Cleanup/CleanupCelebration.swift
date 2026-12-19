import SwiftUI

/// Tela de sucesso que cobre a área de detalhe quando uma limpeza termina: fundo desfocado, anel que se
/// completa, check com mola, valor liberado contando e botão "Pronto". Fica aberta até "Pronto" ou Esc.
struct CleanupCelebrationOverlay: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        ZStack {
            if let bytes = model.celebration {
                CleanupCelebration(bytes: bytes, onDismiss: { model.dismissCelebration() })
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: model.celebration)
    }
}

@MainActor
final class CelebrationStage: ObservableObject {
    let start = Date()
    @Published var ring: CGFloat = 0
    @Published var check = false
    @Published var texts = false
    /// As partículas já terminaram: o TimelineView para e sai da tela (não redesenha a cada quadro à toa).
    @Published var burstDone = false
    /// Espaço livre atual (depois da limpeza); o de antes é este menos o liberado.
    let freeNow: Int64? = DiskUsage.disk()?.free
}

struct CleanupCelebration: View {
    let bytes: Int64
    /// Fixo para o modo de teste mostrar as partículas no ar; nil = começa agora.
    var frozenElapsed: Double?
    var onDismiss: () -> Void = {}
    @StateObject private var stage = CelebrationStage()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let ringDelay = 0.25
    private static let ringTime = 1.0
    private static let ringSize: CGFloat = 200

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Rectangle().fill(Theme.background.opacity(0.72))
            Rectangle().fill(RadialGradient(colors: [Theme.green.opacity(0.22), .clear],
                                            center: .center, startRadius: 20, endRadius: 520))
            content
            // Esc fecha, mesmo sem foco em nenhum controle.
            Button("", action: onDismiss).keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        }
        .contentShape(Rectangle())
        .onAppear(perform: run)
    }

    private var content: some View {
        VStack(spacing: 0) {
            ringView.padding(.bottom, 30)
            VStack(spacing: 4) {
                CountingBytes(bytes: bytes)
                    .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text("liberados").font(.title2.weight(.medium)).foregroundStyle(.secondary)
            }
            .opacity(stage.texts ? 1 : 0)
            .offset(y: stage.texts ? 0 : 12)
            if let free = stage.freeNow {
                HStack(spacing: 8) {
                    Text("Espaço livre:").foregroundStyle(.secondary)
                    Text(Self.fmt(max(0, free - bytes))).foregroundStyle(.secondary)
                    Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundStyle(Theme.green)
                    Text(Self.fmt(free)).fontWeight(.semibold).foregroundStyle(Theme.green)
                }
                .font(.system(.body, design: .rounded).monospacedDigit())
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
                .padding(.top, 18)
                .opacity(stage.texts ? 1 : 0)
            }
            Button(action: onDismiss) { Text("Pronto").frame(minWidth: 90) }
                .primaryActionStyle()
                .keyboardShortcut(.defaultAction)
                .padding(.top, 30)
                .opacity(stage.texts ? 1 : 0)
        }
        .padding(40)
    }

    private var ringView: some View {
        let s = Self.ringSize
        let gradient = AngularGradient(colors: [Theme.teal, Theme.green, Theme.teal], center: .center)
        return ZStack {
            Circle().fill(Theme.green.opacity(0.25)).blur(radius: 50)
                .frame(width: s * 0.8, height: s * 0.8).opacity(Double(stage.ring))
            Circle().stroke(Color.primary.opacity(0.10), lineWidth: 18)
            Circle().trim(from: 0, to: stage.ring)
                .stroke(gradient, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.green.opacity(0.55), radius: 14)
            Image(systemName: "checkmark")
                .font(.system(size: 84, weight: .bold, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [Theme.green, Theme.teal], startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.green.opacity(0.5), radius: 10)
                .scaleEffect(stage.check ? 1 : 0.3)
                .opacity(stage.check ? 1 : 0)
        }
        .frame(width: s, height: s)
        .overlay {
            if !reduceMotion && !stage.burstDone {
                TimelineView(.animation(paused: frozenElapsed != nil)) { ctx in
                    ParticleBurst(elapsed: (frozenElapsed ?? ctx.date.timeIntervalSince(stage.start))
                                  - (Self.ringDelay + Self.ringTime - 0.1))
                }
                .frame(width: 900, height: 900)
                .allowsHitTesting(false)
            }
        }
    }

    private static func fmt(_ b: Int64) -> String {
        let f = ByteCountFormatter(); f.countStyle = .file
        return f.string(fromByteCount: b)
    }

    private func run() {
        if reduceMotion {
            stage.ring = 1; stage.check = true; stage.texts = true
            return
        }
        withAnimation(.easeInOut(duration: Self.ringTime).delay(Self.ringDelay)) { stage.ring = 1 }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.55).delay(Self.ringDelay + Self.ringTime - 0.1)) { stage.check = true }
        withAnimation(.easeOut(duration: 0.6).delay(0.2)) { stage.texts = true }
        guard frozenElapsed == nil else { return }
        let end = Self.ringDelay + Self.ringTime - 0.1 + ParticleBurst.duration + 0.2
        DispatchQueue.main.asyncAfter(deadline: .now() + end) { [stage] in stage.burstDone = true }
    }
}

/// Partículas discretas que saem do anel uma vez só, em todas as direções: calculadas só do tempo.
private struct ParticleBurst: View {
    let elapsed: Double
    @Environment(\.colorScheme) private var scheme

    private static let count = 44
    static let duration = 2.0
    /// Branco some no fundo claro: lá vira um verde mais escuro.
    private var colors: [Color] {
        [Theme.green, Theme.teal, scheme == .light ? Color(red: 0.10, green: 0.55, blue: 0.40) : .white,
         Color(red: 0.62, green: 0.90, blue: 0.75)]
    }

    var body: some View {
        Canvas { ctx, size in
            let t = elapsed
            guard t > 0, t < Self.duration else { return }
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let fade = max(0, 1 - t / Self.duration)
            for i in 0..<Self.count {
                let seed = Double(i)
                let angle: Double = (seed / Double(Self.count)) * 2 * Double.pi + (rand(seed, 1) - 0.5) * 0.5
                let speed: Double = 160 + 200 * rand(seed, 2)
                let ease: Double = 1 - exp(-3.2 * t)
                let r: Double = 100 + speed * ease * 0.9
                let x: Double = Double(c.x) + cos(angle) * r
                let y: Double = Double(c.y) + sin(angle) * r + 30 * t * t
                let d: Double = 3 + 4 * rand(seed, 3)
                let rect = CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)
                ctx.fill(Path(ellipseIn: rect), with: .color(colors[i % colors.count].opacity(fade * 0.9)))
            }
        }
    }

    private func rand(_ seed: Double, _ k: Double) -> Double {
        let v = sin(seed * 12.9898 + k * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
}
