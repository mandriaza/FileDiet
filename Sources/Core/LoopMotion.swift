import AppKit
import QuartzCore
import SwiftUI

// Movimento contínuo (vai e volta) feito pelo Core Animation: o conteúdo é desenhado uma vez e o sistema
// anima a camada sozinho, sem o SwiftUI refazer a tela a cada quadro. Com phaseAnimator, cinco ícones
// flutuando e um botão "respirando" gastavam ~40% de CPU parados; assim fica perto de zero.

struct LoopMotionSpec: Equatable {
    var y: ClosedRange<CGFloat> = 0...0
    var degrees: ClosedRange<Double> = 0...0
    var scale: ClosedRange<CGFloat> = 1...1
    var duration: Double
    /// Fração (0–1) do ciclo para começar, para os itens não andarem juntos.
    var phase: Double = 0
}

extension View {
    /// Vai de `lowerBound` a `upperBound` e volta, sem fim. Margem `bleed` em volta para sombras e escala.
    @ViewBuilder
    func loopMotion(_ enabled: Bool = true, y: ClosedRange<CGFloat> = 0...0, degrees: ClosedRange<Double> = 0...0,
                    scale: ClosedRange<CGFloat> = 1...1, duration: Double, phase: Double = 0,
                    bleed: CGFloat = 28) -> some View {
        if enabled {
            LoopMotionHost(content: AnyView(self), bleed: bleed,
                           spec: LoopMotionSpec(y: y, degrees: degrees, scale: scale, duration: duration, phase: phase))
        } else {
            self
        }
    }
}

private struct LoopMotionHost: NSViewRepresentable {
    let content: AnyView
    let bleed: CGFloat
    let spec: LoopMotionSpec

    func makeNSView(context: Context) -> LoopMotionView {
        LoopMotionView(root: root(context), bleed: bleed, spec: spec)
    }

    func updateNSView(_ view: LoopMotionView, context: Context) {
        view.hosting.rootView = root(context)
        view.bleed = bleed
        view.spec = spec
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LoopMotionView, context: Context) -> CGSize? {
        let s = nsView.hosting.fittingSize
        return CGSize(width: max(0, s.width - 2 * bleed), height: max(0, s.height - 2 * bleed))
    }

    private func root(_ context: Context) -> AnyView {
        AnyView(content.padding(bleed).environment(\.colorScheme, context.environment.colorScheme))
    }
}

final class LoopMotionView: NSView {
    let hosting: NSHostingView<AnyView>
    var bleed: CGFloat { didSet { if bleed != oldValue { needsLayout = true } } }
    var spec: LoopMotionSpec { didSet { if spec != oldValue { restart() } } }
    private var animatedSize: CGSize = .zero

    init(root: AnyView, bleed: CGFloat, spec: LoopMotionSpec) {
        hosting = NSHostingView(rootView: root)
        self.bleed = bleed
        self.spec = spec
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = false
        hosting.wantsLayer = true
        hosting.clipsToBounds = false
        addSubview(hosting)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// Decoração: o clique passa para a vista de trás (por exemplo, o botão que contém isto).
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        hosting.frame = bounds.insetBy(dx: -bleed, dy: -bleed)
        if hosting.bounds.size != animatedSize { restart() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        restart()
    }

    private func restart() {
        guard let layer = hosting.layer else { return }
        layer.removeAnimation(forKey: "loop")
        animatedSize = hosting.bounds.size
        guard window != nil, animatedSize.width > 0, spec.duration > 0 else { return }
        let c = CGPoint(x: hosting.bounds.midX, y: hosting.bounds.midY)
        // A camada gira e escala em torno da origem: leva o centro até ela, transforma e devolve.
        func transform(y: CGFloat, degrees: Double, scale: CGFloat) -> NSValue {
            var m = CATransform3DMakeTranslation(-c.x, -c.y, 0)
            m = CATransform3DConcat(m, CATransform3DMakeScale(scale, scale, 1))
            m = CATransform3DConcat(m, CATransform3DMakeRotation(CGFloat(degrees * .pi / 180), 0, 0, 1))
            m = CATransform3DConcat(m, CATransform3DMakeTranslation(c.x, c.y + y, 0))
            return NSValue(caTransform3D: m)
        }
        let a = CABasicAnimation(keyPath: "transform")
        a.fromValue = transform(y: spec.y.lowerBound, degrees: spec.degrees.lowerBound, scale: spec.scale.lowerBound)
        a.toValue = transform(y: spec.y.upperBound, degrees: spec.degrees.upperBound, scale: spec.scale.upperBound)
        a.duration = spec.duration
        a.autoreverses = true
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        a.timeOffset = spec.phase * spec.duration * 2
        a.isRemovedOnCompletion = false
        layer.add(a, forKey: "loop")
    }
}
