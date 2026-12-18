import SwiftUI

/// Tela inicial: um escaneamento rápido com resumo e atalhos para os outros módulos.
struct SmartScanView: View {
    @ObservedObject var model: CleanupModel
    var navigate: (Module) -> Void
    /// Abre o Mapa do disco já numa pasta.
    var openInMap: (String) -> Void = { _ in }

    var body: some View {
        GeometryReader { geo in
        ScrollView {
            VStack(spacing: 28) {
                CleanupHero(model: model, compact: model.hasResults && !model.isScanning)
                if model.hasResults && !model.isScanning {
                    if let r = model.report { CleanupReportBanner(report: r, dismiss: model.dismissReport) }
                    CleanupResultCards(model: model, navigate: navigate)
                    HotspotsCard(model: model, openInMap: openInMap)
                    GrowthCard(report: model.growth, snapshotCount: model.snapshotCount)
                    CleanupExploreCard(navigate: navigate)
                }
            }
            .padding(28)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
            // Com pouco conteúdo, centraliza na vertical em vez de colar no topo.
            .frame(minHeight: geo.size.height, alignment: .center)
        }
        }
        .background(alignment: .top) {
            RadialGradient(colors: [Theme.teal.opacity(0.22), .clear], center: .top, startRadius: 10, endRadius: 520)
                .frame(height: 520)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Hero

struct CleanupHero: View {
    @ObservedObject var model: CleanupModel
    let compact: Bool

    var body: some View {
        if compact {
            HStack(spacing: 18) {
                CleanupHeroIcon(size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Escaneamento concluído").font(.title.bold())
                    Text(headline).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.scan() } label: { Label("Escanear de novo", systemImage: "arrow.clockwise") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.isBusy)
            }
            .padding(.top, 8)
        } else {
            VStack(spacing: 18) {
                CleanupHeroIcon(size: 96)
                    .padding(.top, 24)
                Text(model.isScanning ? "Procurando espaço perdido…" : "Deixe seu Mac mais leve")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text(model.isScanning
                     ? model.status
                     : "Um escaneamento rápido encontra caches, logs e restos que podem sair sem medo.")
                    .font(.title3).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 520, minHeight: 50, alignment: .top)
                    .lineLimit(2)
                CleanupScanButton(model: model)
                    .padding(.top, 8)
                if model.isScanning {
                    Button("Cancelar") { model.cancelScan() }
                        .buttonStyle(.borderless).foregroundStyle(.secondary)
                } else {
                    Label("Nada é apagado sem a sua confirmação.", systemImage: "lock.shield")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var headline: String {
        let junk = model.junkBytes
        if junk == 0 { return "Nada de lixo encontrado. Seu Mac está em dia." }
        return "\(formatBytes(junk)) podem ser limpos; \(formatBytes(model.safeBytes)) são seguros de apagar."
    }
}

struct CleanupHeroIcon: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(Theme.gradient)
                .shadow(color: Theme.green.opacity(0.35), radius: size * 0.25, y: size * 0.08)
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center))
            Image(systemName: "sparkles")
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
        }
        .frame(width: size, height: size)
    }
}

/// Botão circular grande; enquanto escaneia vira um anel de progresso animado.
struct CleanupScanButton: View {
    @ObservedObject var model: CleanupModel

    private let diameter: CGFloat = 168
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if model.isScanning {
            // Só anima enquanto escaneia; com "Reduzir movimento", fica parado (sem partículas nem pulso).
            TimelineView(.animation(paused: reduceMotion)) { ctx in
                let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
                let breath = 0.5 + 0.5 * sin(t * 2.2)
                ZStack {
                    Circle()
                        .fill(Theme.green.opacity(0.10))
                        .scaleEffect(1.08 + 0.05 * sin(t * 2.6))
                    Circle().stroke(Theme.panel, lineWidth: 12)
                    // Brilho por baixo do anel de progresso: traço largo e transparente, mais barato que sombra.
                    Circle()
                        .trim(from: 0, to: max(0.02, model.progress))
                        .stroke(Theme.green.opacity(0.18 + 0.12 * breath),
                                style: StrokeStyle(lineWidth: 26, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.3), value: model.progress)
                    Circle()
                        .trim(from: 0, to: max(0.02, model.progress))
                        .stroke(Theme.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.3), value: model.progress)
                    Circle()
                        .trim(from: 0, to: 0.14)
                        .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .padding(20)
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360))
                    VStack(spacing: 2) {
                        Text("\(Int(model.progress * 100))%")
                            .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                        Text("Escaneando").font(.callout).foregroundStyle(.secondary)
                    }
                }
                .frame(width: diameter, height: diameter)
                // Brilho e partículas atrás do anel, sem mudar o tamanho dele no layout.
                .background {
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [Theme.green.opacity(0.30 + 0.12 * breath), .clear],
                                                 center: .center, startRadius: diameter * 0.35,
                                                 endRadius: diameter * (0.78 + 0.06 * breath)))
                            .frame(width: diameter * 1.7, height: diameter * 1.7)
                        ScanParticles(time: t, diameter: diameter)
                    }
                    .allowsHitTesting(false)
                }
            }
        } else {
            Button { model.scan() } label: {
                ZStack {
                    Circle().fill(Theme.green.opacity(0.12)).scaleEffect(1.12)
                    Circle()
                        .fill(Theme.gradient)
                        .shadow(color: Theme.green.opacity(0.5), radius: 26, y: 8)
                    Circle()
                        .fill(LinearGradient(colors: [.white.opacity(0.25), .clear], startPoint: .top,
                                             endPoint: .center))
                    VStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 28, weight: .semibold))
                        Text("Escanear").font(.system(size: 22, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                }
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
            }
            .buttonStyle(CleanupPressStyle())
            .keyboardShortcut(.return, modifiers: [])
            .disabled(model.isBusy)
        }
    }
}

/// Partículas que sobem do anel durante o escaneamento. Posição calculada só do tempo (sem estado):
/// cada uma nasce na borda, sobe girando de leve e some. Desenhadas num Canvas, num passo só.
struct ScanParticles: View {
    let time: Double
    let diameter: CGFloat

    private static let count = 26
    private static let life = 2.8

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<Self.count {
                let seed = Double(i)
                let age = (time / Self.life + seed * 0.618).truncatingRemainder(dividingBy: 1)
                let angle = seed * 2.399 + age * 0.9
                let dist: CGFloat = diameter * CGFloat(0.52 + 0.38 * age)
                let dx: CGFloat = CGFloat(cos(angle)) * dist
                let dy: CGFloat = CGFloat(sin(angle)) * dist - CGFloat(age * 18)
                let x: CGFloat = c.x + dx
                let y: CGFloat = c.y + dy
                let twinkle: Double = 0.5 + 0.5 * sin(seed * 1.7)
                let r = CGFloat(1.2 + 2.2 * (1 - age) * twinkle)
                let alpha: Double = sin(age * Double.pi) * 0.75
                let color = i % 3 == 0 ? Color.white : (i % 3 == 1 ? Theme.green : Theme.teal)
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(color.opacity(alpha)))
            }
        }
        .frame(width: diameter * 2, height: diameter * 2)
        .allowsHitTesting(false)
    }
}

struct CleanupPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

// MARK: - Cards de resultado

struct CleanupCard<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: symbol)
                .font(.subheadline.bold()).foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(18)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.06)))
    }
}

struct CleanupResultCards: View {
    @ObservedObject var model: CleanupModel
    var navigate: (Module) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16, alignment: .top)], spacing: 16) {
            junkCard
            largestCard
            diskCard
        }
    }

    private var junkCard: some View {
        CleanupCard(title: "Lixo encontrado", symbol: "trash.circle") {
            CountingBytes(bytes: model.junkBytes)
                .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.gradient)
            HStack(spacing: 6) {
                Circle().fill(Theme.green).frame(width: 8, height: 8)
                Text("\(formatBytes(model.safeBytes)) seguros de apagar").font(.callout)
            }
            Spacer(minLength: 4)
            HStack(spacing: 10) {
                let none = model.safeBytes == 0 || model.isBusy
                Button { model.cleanSafe() } label: { Text("Limpar agora").lineLimit(1).fixedSize() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(none).opacity(none ? 0.4 : 1)
                    .help("Move para a Lixeira só os itens do usuário marcados como Seguro; arquivos de sistema ficam de fora.")
                Button("Ver detalhes") { navigate(.cleanup) }
            }
        }
    }

    private var largestCard: some View {
        CleanupCard(title: "Maior categoria", symbol: "chart.bar.fill") {
            if let c = model.largestCategory, c.cleanableBytes > 0 {
                HStack(spacing: 10) {
                    Image(systemName: c.target.symbol)
                        .font(.title2).foregroundStyle(Theme.gradient)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.target.name).font(.headline).lineLimit(1)
                        SafetyBadge(safety: c.target.safety)
                    }
                }
                CountingBytes(bytes: c.cleanableBytes)
                    .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                if model.junkBytes > 0 {
                    ProgressView(value: Double(c.cleanableBytes),
                                 total: Double(max(model.junkBytes, c.cleanableBytes)))
                        .tint(Theme.teal)
                    Text("\(Int((Double(c.cleanableBytes) / Double(model.junkBytes) * 100).rounded()))% do lixo encontrado")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Nada relevante.").font(.headline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Ver detalhes") { navigate(.cleanup) }
        }
    }

    private var diskCard: some View {
        CleanupCard(title: "Espaço livre", symbol: "internaldrive") {
            if let d = model.disk {
                CountingBytes(bytes: d.free)
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                ProgressView(value: Double(d.total - d.free), total: Double(max(d.total, 1)))
                    .tint(Theme.green)
                Text("\(formatBytes(d.total - d.free)) usados de \(formatBytes(d.total))")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("—").font(.title.bold())
            }
            if let n = model.snapshots?.count, n > 0 {
                Label("\(n) \(n == 1 ? "snapshot local" : "snapshots locais") do Time Machine",
                      systemImage: "clock.arrow.circlepath")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if model.needsFullDiskAccess {
                Button("Liberar Acesso Total ao Disco") { model.openFullDiskAccessSettings() }
                    .help("Algumas pastas não puderam ser lidas.")
            }
        }
    }
}

// MARK: - Onde está o espaço

struct HotspotsCard: View {
    @ObservedObject var model: CleanupModel
    var openInMap: (String) -> Void

    var body: some View {
        CleanupCard(title: "Onde está o espaço", symbol: "scope") {
            if model.measuringHotspots && model.hotspots.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Medindo as maiores pastas…").font(.callout).foregroundStyle(.secondary)
                }
            } else if model.hotspots.isEmpty {
                Text("Nenhuma pasta com mais de 1 GB.").font(.callout).foregroundStyle(.secondary)
            } else {
                let top = model.hotspots.first?.bytes ?? 1
                VStack(spacing: 8) {
                    ForEach(model.hotspots) { f in
                        Button { openInMap(f.path) } label: { row(f, top: top) }
                            .buttonStyle(CleanupPressStyle())
                            .help("Abrir no Mapa do disco")
                    }
                }
                Text("Pastas da sua pasta pessoal que mais ocupam. Clique para ver por dentro no Mapa do disco.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func row(_ f: SpaceHotspots.Folder, top: Int64) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill").foregroundStyle(Theme.teal)
                Text(f.label).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(formatBytes(f.bytes)).font(.callout.weight(.semibold)).monospacedDigit().fixedSize()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(f.bytes), total: Double(max(top, 1))).tint(Theme.teal)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Outros módulos

struct CleanupExploreCard: View {
    var navigate: (Module) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Quer ir além?").font(.title3.bold())
            Text("Há mais espaço escondido em apps esquecidos, arquivos enormes e pastas que cresceram demais.")
                .font(.callout).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                tile(.uninstaller, "Remova apps e tudo o que deixam para trás.")
                tile(.largeFiles, "Encontre arquivos grandes que você não abre há tempos.")
                tile(.diskMap, "Veja o que ocupa o disco, pasta por pasta.")
            }
        }
        .padding(20)
        .background(
            LinearGradient(colors: [Theme.panel, Theme.panel.opacity(0.7)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.06)))
    }

    private func tile(_ m: Module, _ text: String) -> some View {
        Button { navigate(m) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: m.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.gradient)
                    .frame(width: 38, height: 38)
                    .background(Theme.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                Text(m.title).font(.headline)
                Text(text).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label("Abrir", systemImage: "arrow.right").font(.caption.bold()).foregroundStyle(Theme.green)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .padding(14)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(CleanupPressStyle())
    }
}
