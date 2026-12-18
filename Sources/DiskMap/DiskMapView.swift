import AppKit
import SwiftUI

struct DiskMapView: View {
    @ObservedObject var model: DiskMapModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ModuleHeader(module: .diskMap, subtitle: "Veja o que ocupa espaço e navegue pelas pastas")
            switch model.phase {
            case .idle: DiskMapStartView(model: model)
            case .scanning: DiskMapScanningView(model: model)
            case .ready: DiskMapResultView(model: model)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Tela inicial

private struct DiskMapStartView: View {
    @ObservedObject var model: DiskMapModel

    var body: some View {
        VStack(spacing: 26) {
            Spacer(minLength: 0)
            DiskMapDecorRings().frame(width: 150, height: 150)
            VStack(spacing: 8) {
                Text("Descubra para onde foi o seu espaço")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text("O FileDiet lê as pastas, soma o tamanho de tudo e desenha um mapa que você pode explorar.")
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 14) {
                card(.home, symbol: "house.fill", detail: model.homePath)
                card(.disk, symbol: "internaldrive.fill", detail: "Tudo o que puder ser lido")
                card(.custom, symbol: "folder.fill.badge.plus",
                     detail: model.customPath.map(abbreviate) ?? "Escolher uma pasta")
            }
            .frame(maxWidth: 680)
            Button {
                model.startScan()
            } label: {
                Label("Mapear", systemImage: "chart.pie.fill")
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 18).padding(.vertical, 4)
            }
            .controlSize(.large)
            .primaryActionStyle()
            .keyboardShortcut(.defaultAction)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func card(_ c: DiskMapModel.RootChoice, symbol: String, detail: String) -> some View {
        let on = model.choice == c
        return Button {
            if c == .custom { model.chooseFolder() } else { model.choice = c }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(on ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.secondary))
                    .frame(width: 40, height: 40)
                    .background(on ? AnyShapeStyle(Module.diskMap.tint.gradient) : AnyShapeStyle(Color.primary.opacity(0.08)),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(model.title(for: c)).font(.headline)
                Text(detail)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .diskMapCard(20, tint: on ? Module.diskMap.tint : .clear)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(on ? AnyShapeStyle(Module.diskMap.tint) : AnyShapeStyle(Color.clear), lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

/// Anéis decorativos da tela inicial (só enfeite, não é dado real).
private struct DiskMapDecorRings: View {
    var body: some View {
        Canvas { ctx, size in
            let g = DiskMapRingGeometry(size: size)
            let spans: [[Double]] = [[0.34, 0.22, 0.18, 0.14, 0.12], [0.2, 0.14, 0.12, 0.1, 0.09, 0.08, 0.07],
                                     [0.12, 0.1, 0.08, 0.07, 0.06, 0.05]]
            for (d, ring) in spans.enumerated() {
                var a = 0.0
                for (i, s) in ring.enumerated() {
                    let end = a + s * 2 * .pi
                    let path = g.sector(start: a, end: end, inner: g.inner(d + 1), outer: g.outer(d + 1))
                    let c = DiskMapLayout.color(depth: d + 1, hue: i, sibling: i, kind: .folder)
                    ctx.fill(path, with: .color(c.opacity(0.85 - Double(d) * 0.2)))
                    ctx.stroke(path, with: .color(Theme.background), lineWidth: 1.5)
                    a = end
                }
            }
        }
    }
}

// MARK: - Varredura em andamento

private struct DiskMapScanningView: View {
    @ObservedObject var model: DiskMapModel

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            DiskMapHero(spinning: true)
            VStack(spacing: 6) {
                Text("Mapeando…").font(.title3.bold())
                CountingBytes(bytes: model.scannedBytes)
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(Module.diskMap.tint.gradient)
                Text("\(model.scannedFiles.formatted()) arquivos lidos")
                    .font(.callout).foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Text(model.currentFolder)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 560)
            ProgressView().progressViewStyle(.linear).tint(Module.diskMap.tint).frame(maxWidth: 320)
            Button("Cancelar") { model.cancelScan() }
                .controlSize(.large)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Resultado

private struct DiskMapResultView: View {
    @ObservedObject var model: DiskMapModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            toolbar
            if let msg = model.message {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                    Text(msg).font(.callout)
                    Spacer()
                    Button { model.message = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Theme.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            // Lado a lado quando cabe; senão a lista fica embaixo do mapa. Decide pela largura medida:
            // o ViewThatFits usa o tamanho ideal do gráfico e escolhia empilhar mesmo com espaço sobrando.
            GeometryReader { geo in
                if geo.size.width >= 640 {
                    HStack(alignment: .top, spacing: 18) {
                        mapColumn.frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                        DiskMapListView(model: model, chart: model.chart)
                            .frame(width: min(max(geo.size.width * 0.42, 300), 520))
                            .frame(maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 12) {
                        mapColumn.frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                        DiskMapListView(model: model, chart: model.chart)
                            .frame(maxWidth: .infinity, minHeight: 160, maxHeight: .infinity)
                    }
                }
            }
            actionBar
        }
    }

    private var mapColumn: some View {
        VStack(spacing: 10) {
            DiskMapSunburstView(model: model, chart: model.chart)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footnote
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            DiskMapBreadcrumb(model: model)
            Spacer(minLength: 8)
            Button {
                model.newMap()
            } label: {
                Label("Trocar pasta", systemImage: "folder")
            }
            Button {
                model.startScan()
            } label: {
                Label("Mapear de novo", systemImage: "arrow.clockwise")
            }
        }
    }

    private var footnote: some View {
        HStack(spacing: 6) {
            if model.root?.partial == true {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("Algumas pastas não puderam ser lidas e os tamanhos podem estar menores que o real.")
                    .help("Para um mapa completo, dê Acesso Total ao Disco ao FileDiet em Ajustes do Sistema › Privacidade e Segurança.")
            } else {
                Image(systemName: "clock").foregroundStyle(.secondary)
                Text("Mapeado em \(Self.duration(model.scanDuration)) · \(model.scannedFiles.formatted()) arquivos")
            }
        }
        .font(.caption).foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private static func duration(_ t: TimeInterval) -> String {
        t < 60 ? String(format: "%.0f s", max(1, t)) : String(format: "%d min %02d s", Int(t) / 60, Int(t) % 60)
    }

    private var actionBar: some View {
        HStack(spacing: 14) {
            if model.selectedCount > 0 {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                Text("\(model.selectedCount) \(model.selectedCount == 1 ? "item selecionado" : "itens selecionados") · \(formatBytes(model.selectedBytes))")
                    .font(.callout)
                Button("Limpar seleção") { model.clearSelection() }
                    .buttonStyle(.borderless)
            } else {
                Text("Marque itens na lista para movê-los para a Lixeira.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if model.isTrashing { ProgressView().controlSize(.small) }
            Button {
                model.trashSelected()
            } label: {
                Label("Mover para a Lixeira", systemImage: "trash")
            }
            .primaryActionStyle()
            .disabled(model.selectedCount == 0 || model.isTrashing)
            .opacity(model.selectedCount == 0 ? 0.45 : 1)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .diskMapCard(20, tint: Module.diskMap.tint)
    }
}

// MARK: - Trilha de navegação

private struct DiskMapBreadcrumb: View {
    @ObservedObject var model: DiskMapModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Button {
                        model.goUp()
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.borderless)
                    .disabled(model.current?.parent == nil)
                    .help("Voltar para a pasta de cima")
                    .padding(.trailing, 4)
                    let trail = model.current?.trail ?? []
                    ForEach(Array(trail.enumerated()), id: \.element.id) { i, n in
                        if i > 0 {
                            Image(systemName: "chevron.right")
                                .font(.caption2.bold()).foregroundStyle(.tertiary)
                        }
                        let last = i == trail.count - 1
                        Button {
                            model.open(n)
                        } label: {
                            HStack(spacing: 5) {
                                if i == 0 {
                                    Image(systemName: n.name == "/" ? "internaldrive" : "house")
                                }
                                Text(model.displayName(n)).lineLimit(1)
                            }
                            .font(.callout.weight(last ? .semibold : .regular))
                            .foregroundStyle(last ? Color.primary : Color.secondary)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(last ? Theme.green.opacity(0.14) : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(n.id)
                    }
                }
            }
            .onChange(of: model.current?.id) { _, id in
                if let id { withAnimation { proxy.scrollTo(id, anchor: .trailing) } }
            }
        }
    }
}

// MARK: - Lista

private struct DiskMapListView: View {
    @ObservedObject var model: DiskMapModel
    @ObservedObject var chart: DiskMapChartState

    private static let maxRows = 400

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let cur = model.current {
                HStack {
                    Text("\(cur.children.count.formatted()) \(cur.children.count == 1 ? "item" : "itens")")
                        .font(.headline)
                    Spacer()
                    Text(formatBytes(cur.size)).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(Module.diskMap.tint)
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                Divider().opacity(0.4)
                if cur.children.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "tray").font(.title).foregroundStyle(.tertiary)
                        Text(cur.partial ? "Sem permissão para ler esta pasta." : "Pasta vazia.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            let largest = cur.children.first?.size ?? 1
                            ForEach(cur.children.prefix(Self.maxRows)) { n in
                                DiskMapRow(model: model, node: n, total: cur.size, largest: largest,
                                           hovered: hoveredNode === n)
                            }
                            if cur.children.count > Self.maxRows {
                                Text("e mais \((cur.children.count - Self.maxRows).formatted()) itens menores")
                                    .font(.caption).foregroundStyle(.secondary)
                                    .padding(10)
                            }
                        }
                        .padding(6)
                    }
                    .id(cur.id)
                }
            }
        }
        .diskMapCard(20, tint: Module.diskMap.tint)
    }

    private var hoveredNode: DiskMapNode? {
        guard let h = chart.hovered, h < model.layout.segments.count else { return nil }
        return model.layout.segments[h].node
    }
}

private struct DiskMapRow: View {
    @ObservedObject var model: DiskMapModel
    let node: DiskMapNode
    let total: Int64
    let largest: Int64
    let hovered: Bool

    var body: some View {
        let selectable = model.canSelect(node)
        let color = model.layout.indexByNode[node.id].map { model.layout.segments[$0].color } ?? Theme.slate
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { model.isSelected(node) },
                                     set: { model.setSelected(node, $0) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(!selectable)
                .opacity(selectable ? 1 : 0.3)
                .help(selectable ? "Selecionar" : (node.kind == .group ? "Grupo de arquivos pequenos" : "Item protegido"))
            Image(nsImage: model.icon(for: node))
                .resizable()
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(node.name)
                        .lineLimit(1).truncationMode(.middle)
                        .font(.system(size: 12.5, weight: node.isFolder ? .medium : .regular))
                    if node.partial {
                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.orange)
                            .help("Parte desta pasta não pôde ser lida")
                    }
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(color.gradient)
                            .frame(width: max(3, g.size.width * CGFloat(Double(node.size) / Double(max(1, largest)))))
                    }
                }
                .frame(height: 5)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatBytes(node.size)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                Text(diskMapPercent(node.size, total)).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 74, alignment: .trailing)
            FinderButton(paths: [node.path])
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(node.isFolder ? Color.secondary : Color.clear)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(hovered ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            if node.isFolder { model.open(node) }
        }
        .onHover { inside in
            if inside {
                model.chart.setHovered(model.layout.indexByNode[node.id])
            } else if model.chart.hovered == model.layout.indexByNode[node.id] {
                model.chart.setHovered(nil)
            }
        }
        .help(node.path)
    }
}

private func abbreviate(_ path: String) -> String {
    (path as NSString).abbreviatingWithTildeInPath
}


// MARK: - Apoio visual

/// Liga uma animação declarativa contínua depois que a tela aparece.
@MainActor
private final class DiskMapFlag: ObservableObject {
    @Published var on = false
}

private extension View {
    func diskMapCard(_ radius: CGFloat = 20, tint: Color = Theme.green) -> some View {
        background(
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.panel)
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.10), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            })
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// Anéis decorativos com brilho atrás e respiração suave.
private struct DiskMapHero: View {
    var spinning = false
    @StateObject private var flag = DiskMapFlag()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Module.diskMap.tint.opacity(0.35), .clear],
                                     center: .center, startRadius: 10, endRadius: 150))
                .frame(width: 300, height: 300)
                .scaleEffect(flag.on && !reduceMotion ? 1.08 : 0.94)
                .animation(reduceMotion ? nil : .easeInOut(duration: 2.6).repeatForever(autoreverses: true), value: flag.on)
            DiskMapDecorRings()
                .frame(width: 180, height: 180)
                .rotationEffect(.degrees(spinning && flag.on && !reduceMotion ? 360 : 0))
                .animation(spinning && !reduceMotion ? .linear(duration: 9).repeatForever(autoreverses: false) : nil, value: flag.on)
            ModuleIcon(module: .diskMap, size: 54)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        }
        .frame(height: 220)
        .onAppear { flag.on = true }
    }
}
