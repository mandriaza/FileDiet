import SwiftUI

// MARK: - Layout

/// Uma fatia do gráfico radial. Ângulos em radianos, a partir do topo, no sentido horário.
struct DiskMapSegment: Sendable {
    /// nil para o agrupamento "Outros".
    let node: DiskMapNode?
    let depth: Int
    let start: Double
    let end: Double
    let color: Color
    let size: Int64
    let othersCount: Int

    var mid: Double { (start + end) / 2 }
    var span: Double { end - start }
}

struct DiskMapLayout: Sendable {
    static let rings = 3
    static let empty = DiskMapLayout()

    var segments: [DiskMapSegment] = []
    var indexByNode: [ObjectIdentifier: Int] = [:]
    var total: Int64 = 0

    /// Paleta harmônica (matiz, saturação, brilho), começando no verde e no azul-petróleo do app.
    private static let palette: [(h: Double, s: Double, b: Double)] = [
        (0.414, 0.72, 0.80),  // verde
        (0.565, 0.58, 0.90),  // azul-céu
        (0.105, 0.66, 0.96),  // âmbar
        (0.488, 0.64, 0.70),  // azul-petróleo
        (0.745, 0.42, 0.88),  // violeta
        (0.255, 0.58, 0.82),  // lima
        (0.955, 0.48, 0.92),  // rosa
        (0.640, 0.48, 0.90),  // índigo
        (0.040, 0.58, 0.92),  // coral
        (0.530, 0.50, 0.82),  // ciano
    ]

    static func color(depth: Int, hue: Int, sibling: Int, kind: DiskMapNode.Kind) -> Color {
        if kind == .group { return Color(red: 0.42, green: 0.45, blue: 0.53) }
        let p = palette[hue % palette.count]
        var s = min(1, p.s * 1.18)
        var b = min(1, p.b * 1.06)
        switch depth {
        case 2: s *= 0.80; b *= 0.86
        case 3: s *= 0.64; b *= 0.74
        default: break
        }
        var h = p.h
        if depth > 1 {
            if sibling % 2 == 1 { b *= 0.92 }
            h += Double(sibling % 3 - 1) * 0.018
            h -= h.rounded(.down)
        }
        if kind == .file { s *= 0.6 }
        return Color(hue: h, saturation: s, brightness: b)
    }

    static let othersColor = Color(red: 0.30, green: 0.32, blue: 0.38)

    /// Monta as fatias para até três níveis abaixo de `center`. Itens pequenos demais viram "Outros"
    /// e o total de fatias é limitado, para o desenho continuar leve mesmo em árvores enormes.
    static func build(for center: DiskMapNode?, maxSegments: Int = 1600) -> DiskMapLayout {
        var out = DiskMapLayout()
        guard let center, center.size > 0 else { return out }
        out.total = center.size

        struct Item { let node: DiskMapNode; let depth: Int; let start: Double; let span: Double; let hue: Int }
        var queue = [Item(node: center, depth: 0, start: 0, span: 2 * .pi, hue: 0)]
        var qi = 0
        while qi < queue.count {
            let it = queue[qi]
            qi += 1
            guard it.depth < rings, it.node.size > 0, it.node.kind == .folder else { continue }
            let minAngle = it.depth == 0 ? 0.012 : 0.009
            var a = it.start
            var othersSize: Int64 = 0
            var othersCount = 0
            let parentSize = Double(it.node.size)
            for (i, c) in it.node.children.enumerated() {
                let s = it.span * Double(c.size) / parentSize
                if othersCount > 0 || s < minAngle || out.segments.count >= maxSegments {
                    othersSize += c.size
                    othersCount += 1
                    continue
                }
                let hue = it.depth == 0 ? i : it.hue
                out.indexByNode[c.id] = out.segments.count
                out.segments.append(DiskMapSegment(
                    node: c, depth: it.depth + 1, start: a, end: a + s,
                    color: color(depth: it.depth + 1, hue: hue, sibling: i, kind: c.kind),
                    size: c.size, othersCount: 0))
                queue.append(Item(node: c, depth: it.depth + 1, start: a, span: s, hue: hue))
                a += s
            }
            if othersSize > 0 {
                let s = it.span * Double(othersSize) / parentSize
                if s > 0.003, out.segments.count < maxSegments + 200 {
                    out.segments.append(DiskMapSegment(
                        node: nil, depth: it.depth + 1, start: a, end: a + s,
                        color: othersColor, size: othersSize, othersCount: othersCount))
                }
            }
        }
        return out
    }

    func hit(depth: Int, angle: Double) -> Int? {
        segments.indices.first { i in
            let s = segments[i]
            return s.depth == depth && angle >= s.start && angle < s.end
        }
    }
}

// MARK: - Geometria

struct DiskMapRingGeometry {
    let center: CGPoint
    let radius: CGFloat
    let hole: CGFloat
    let ring: CGFloat

    init(size: CGSize) {
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        radius = max(40, min(size.width, size.height) / 2 - 14)
        hole = radius * 0.31
        ring = (radius - hole) / CGFloat(DiskMapLayout.rings)
    }

    func inner(_ depth: Int) -> CGFloat { hole + CGFloat(depth - 1) * ring + 2 }
    func outer(_ depth: Int) -> CGFloat { hole + CGFloat(depth) * ring }

    func point(angle: Double, radius r: CGFloat) -> CGPoint {
        CGPoint(x: center.x + r * CGFloat(sin(angle)), y: center.y - r * CGFloat(cos(angle)))
    }

    /// Profundidade (0 = centro) e ângulo de um ponto; nil fora do gráfico.
    func locate(_ p: CGPoint) -> (depth: Int, angle: Double)? {
        let dx = Double(p.x - center.x)
        let dy = Double(p.y - center.y)
        let r = CGFloat((dx * dx + dy * dy).squareRoot())
        if r < hole { return (0, 0) }
        guard r <= radius else { return nil }
        let depth = min(DiskMapLayout.rings, Int((r - hole) / ring) + 1)
        var a = atan2(dx, -dy)
        if a < 0 { a += 2 * .pi }
        return (depth, a)
    }

    func sector(start: Double, end: Double, inner r0: CGFloat, outer r1: CGFloat) -> Path {
        var p = Path()
        let a0 = Angle(radians: start - .pi / 2)
        let a1 = Angle(radians: end - .pi / 2)
        p.addArc(center: center, radius: r1, startAngle: a0, endAngle: a1, clockwise: false)
        p.addArc(center: center, radius: r0, startAngle: a1, endAngle: a0, clockwise: true)
        p.closeSubpath()
        return p
    }
}

// MARK: - Gráfico

@MainActor
final class DiskMapReveal: ObservableObject {
    @Published var on = false
}

struct DiskMapSunburstView: View {
    @ObservedObject var model: DiskMapModel
    @ObservedObject var chart: DiskMapChartState
    @StateObject private var reveal = DiskMapReveal()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let g = DiskMapRingGeometry(size: geo.size)
            let layout = model.layout
            let hovered = chart.hovered
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Module.diskMap.tint.opacity(0.28), .clear],
                                         center: .center, startRadius: g.hole, endRadius: g.radius * 1.12))
                    .frame(width: g.radius * 2.3, height: g.radius * 2.3)
                    .position(g.center)
                Canvas { ctx, _ in
                    Self.draw(&ctx, layout: layout, geometry: g, hovered: hovered)
                }
                .rotationEffect(.degrees(reveal.on || reduceMotion ? 0 : -50))
                .scaleEffect(reveal.on || reduceMotion ? 1 : 0.82)
                .opacity(reveal.on || reduceMotion ? 1 : 0)
                centerLabel(g: g, layout: layout, hovered: hovered)
            }
            .id(model.current?.id)
            .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.78)) { reveal.on = true } }
            .transition(model.zoomingIn
                ? .asymmetric(insertion: .scale(scale: 0.55).combined(with: .opacity),
                              removal: .scale(scale: 1.35).combined(with: .opacity))
                : .asymmetric(insertion: .scale(scale: 1.35).combined(with: .opacity),
                              removal: .scale(scale: 0.55).combined(with: .opacity)))
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let p):
                    chart.setHovered(hit(p, g: g, layout: layout))
                    if let loc = g.locate(p), loc.depth == 0, model.current?.parent != nil {
                        NSCursor.pointingHand.set()
                    } else if let i = hit(p, g: g, layout: layout), layout.segments[i].node?.isFolder == true {
                        NSCursor.pointingHand.set()
                    } else {
                        NSCursor.arrow.set()
                    }
                case .ended:
                    chart.setHovered(nil)
                    NSCursor.arrow.set()
                }
            }
            .onTapGesture { p in
                guard let loc = g.locate(p) else { return }
                if loc.depth == 0 {
                    model.goUp()
                } else if let i = layout.hit(depth: loc.depth, angle: loc.angle),
                          let n = layout.segments[i].node, n.isFolder {
                    model.open(n)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Mapa de disco em anéis")
        .accessibilityHint("Os anéis mostram o tamanho das pastas. Use a lista ao lado para abrir uma pasta.")
        .accessibilityAddTraits(.isImage)
    }

    private func hit(_ p: CGPoint, g: DiskMapRingGeometry, layout: DiskMapLayout) -> Int? {
        guard let loc = g.locate(p), loc.depth > 0 else { return nil }
        return layout.hit(depth: loc.depth, angle: loc.angle)
    }

    private static func draw(_ ctx: inout GraphicsContext, layout: DiskMapLayout,
                             geometry g: DiskMapRingGeometry, hovered: Int?) {
        // Trilhas de fundo de cada anel.
        for d in 1...DiskMapLayout.rings {
            let track = g.sector(start: 0, end: 2 * .pi, inner: g.inner(d), outer: g.outer(d))
            ctx.fill(track, with: .color(Color.primary.opacity(0.04)))
        }

        let edge = GraphicsContext.Shading.color(Theme.background)
        for (i, s) in layout.segments.enumerated() where i != hovered {
            let path = g.sector(start: s.start, end: s.end, inner: g.inner(s.depth), outer: g.outer(s.depth))
            ctx.fill(path, with: .color(s.color.opacity(hovered == nil ? 1 : 0.55)))
            if s.span * Double(g.outer(s.depth)) > 2.5 {
                ctx.stroke(path, with: edge, lineWidth: 1.2)
            }
        }

        // Fatia em destaque: um pouco maior, com brilho e contorno claro.
        if let h = hovered, h < layout.segments.count {
            let s = layout.segments[h]
            let path = g.sector(start: s.start, end: s.end, inner: g.inner(s.depth) - 1, outer: g.outer(s.depth) + 7)
            var glow = ctx
            glow.addFilter(.shadow(color: s.color.opacity(0.8), radius: 10))
            glow.fill(path, with: .color(s.color))
            ctx.stroke(path, with: .color(.white.opacity(0.9)), lineWidth: 1.5)
        }

        // Nomes nas fatias grandes do primeiro anel.
        for s in layout.segments where s.depth == 1 {
            let r = (g.inner(1) + g.outer(1)) / 2
            let arc = s.span * Double(r)
            guard arc > 70, g.ring > 26 else { continue }
            let name = s.node?.name ?? "Outros"
            let maxChars = max(4, Int(min(arc, Double(g.ring) * 2.2) / 7.5))
            let label = name.count > maxChars ? String(name.prefix(maxChars - 1)) + "…" : name
            ctx.draw(Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black.opacity(0.75)),
                     at: g.point(angle: s.mid, radius: r))
        }
    }

    @ViewBuilder
    private func centerLabel(g: DiskMapRingGeometry, layout: DiskMapLayout, hovered: Int?) -> some View {
        let d = g.hole * 2 - 8
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Theme.panel.opacity(0.95), Theme.background],
                                     center: .center, startRadius: 0, endRadius: g.hole))
                .overlay(Circle().strokeBorder(Theme.gradient.opacity(0.55), lineWidth: 1.5))
            VStack(spacing: 3) {
                if let h = hovered, h < layout.segments.count {
                    let s = layout.segments[h]
                    Image(systemName: symbol(for: s))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(s.color)
                    Text(s.node?.name ?? "Outros (\(s.othersCount) itens)")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(2).multilineTextAlignment(.center)
                    Text(formatBytes(s.size))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(percent(s.size, layout.total))
                        .font(.caption).foregroundStyle(.secondary)
                } else if let cur = model.current {
                    if cur.parent != nil {
                        Image(systemName: "arrow.up.circle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.green)
                    }
                    Text(model.displayName(cur))
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(2).multilineTextAlignment(.center)
                    Text(formatBytes(cur.size))
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.gradient)
                    Text("\(cur.fileCount.formatted()) arquivos")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .frame(width: d * 0.92, height: d * 0.92)
        }
        .frame(width: d, height: d)
        .position(g.center)
        .allowsHitTesting(false)
    }

    private func symbol(for s: DiskMapSegment) -> String {
        guard let n = s.node else { return "square.grid.2x2" }
        switch n.kind {
        case .folder: return "folder.fill"
        case .package: return "app.fill"
        case .file: return "doc.fill"
        case .group: return "doc.on.doc.fill"
        }
    }
}

func diskMapPercent(_ part: Int64, _ total: Int64) -> String {
    guard total > 0 else { return "0%" }
    let v = Double(part) / Double(total)
    if v > 0, v < 0.001 { return "< 0,1%" }
    return v.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "pt_BR")))
}

private func percent(_ part: Int64, _ total: Int64) -> String { diskMapPercent(part, total) }
