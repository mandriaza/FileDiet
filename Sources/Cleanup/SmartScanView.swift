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
                    Text("Escaneamento concluído").font(.system(size: 26, weight: .bold, design: .rounded))
                    Text(headline).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.scan() } label: { Label("Escanear de novo", systemImage: "arrow.clockwise") }
                    .primaryActionStyle()
                    .disabled(model.isBusy)
            }
            .padding(.top, 8)
        } else if model.isScanning {
            VStack(spacing: 14) {
                CleanupScanButton(model: model).padding(.top, 20)
                Text(model.status.isEmpty ? "Procurando espaço perdido…" : model.status)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .lineLimit(1).truncationMode(.middle).frame(maxWidth: 520)
                // O total só chega no fim de cada etapa: zero no meio da busca parece erro, então some.
                if model.junkBytes > 0 { VStack(spacing: 2) {
                    CountingBytes(bytes: model.junkBytes)
                        .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.gradient)
                    Text("encontrados até agora").font(.callout).foregroundStyle(.secondary)
                } }
                Button("Cancelar") { model.cancelScan() }
                    .buttonStyle(.borderless).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 20) {
                ZStack {
                    HeroIllustration()
                    CleanupScanButton(model: model)
                }
                .padding(.top, 4)
                VStack(spacing: 8) {
                    Text("Deixe seu Mac mais leve")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                    Text("Um escaneamento rápido encontra caches, logs e restos que podem sair sem medo.")
                        .font(.title3).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 520)
                }
                HStack(spacing: 14) {
                    CoverageWidget(symbol: "trash.fill", tint: Theme.green, title: "Lixo do sistema",
                                   text: "Logs, temporários e relatórios de erro.")
                    CoverageWidget(symbol: "square.stack.3d.up.fill", tint: Color(red: 0.35, green: 0.55, blue: 1.0),
                                   title: "Caches de apps", text: "Dados que os apps recriam sozinhos.")
                    CoverageWidget(symbol: "app.dashed", tint: Color(red: 1.0, green: 0.62, blue: 0.2),
                                   title: "Restos de apps", text: "Sobras de apps que você já removeu.")
                }
                .frame(maxWidth: 760)
                Label("Nada é apagado sem a sua confirmação.", systemImage: "lock.shield")
                    .font(.callout).foregroundStyle(.secondary)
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

/// Mini-widget da tela inicial: o que o escaneamento cobre.
struct CoverageWidget: View {
    let symbol: String
    let tint: Color
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .shadow(color: tint.opacity(0.35), radius: 6, y: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold, design: .rounded))
                Text(text).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(LinearGradient(colors: [tint.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .center)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }
}

/// Ilustração atrás do botão: anéis, halo e "fichas" flutuantes feitas de SF Symbols.
/// Liga a entrada dos ícones: saem de trás do botão verde ao abrir a tela.
final class HeroIntro: ObservableObject { @Published var out = false }

struct HeroIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var intro = HeroIntro()

    private struct Chip { let symbol: String; let tint: Color; let x: CGFloat; let y: CGFloat; let size: CGFloat; let phase: Double }
    private let chips: [Chip] = [
        Chip(symbol: "folder.fill", tint: Color(red: 0.35, green: 0.55, blue: 1.0), x: -170, y: -70, size: 54, phase: 0),
        Chip(symbol: "doc.fill", tint: Color(red: 1.0, green: 0.62, blue: 0.2), x: 175, y: -80, size: 48, phase: 1.7),
        Chip(symbol: "trash.fill", tint: Theme.green, x: -150, y: 85, size: 44, phase: 3.1),
        Chip(symbol: "sparkles", tint: Color(red: 0.7, green: 0.45, blue: 0.95), x: 160, y: 90, size: 50, phase: 4.4),
        Chip(symbol: "internaldrive.fill", tint: Theme.teal, x: 0, y: -125, size: 42, phase: 5.2),
    ]

    var body: some View {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Theme.green.opacity(0.30), Theme.teal.opacity(0.10), .clear],
                                         center: .center, startRadius: 20, endRadius: 210))
                    .frame(width: 420, height: 420)
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .strokeBorder(Theme.teal.opacity(0.22 - Double(i) * 0.06), lineWidth: 1.2)
                        .frame(width: 250 + CGFloat(i) * 60, height: 250 + CGFloat(i) * 60)
                }
                ForEach(0..<chips.count, id: \.self) { i in
                    let c = chips[i]
                    Image(systemName: c.symbol)
                        .font(.system(size: c.size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: c.size, height: c.size)
                        .background(LinearGradient(colors: [c.tint.opacity(0.7), c.tint], startPoint: .top, endPoint: .bottom),
                                    in: RoundedRectangle(cornerRadius: c.size * 0.3, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: c.size * 0.3, style: .continuous)
                            .strokeBorder(.white.opacity(0.3), lineWidth: 0.8))
                        .drawingGroup()
                        .shadow(color: c.tint.opacity(0.4), radius: 10, y: 5)
                        .rotationEffect(.degrees(c.x < 0 ? -8 : 8))
                        .floating(phase: c.phase, enabled: !reduceMotion)
                        .scaleEffect(intro.out ? 1 : 0.3)
                        .opacity(intro.out ? 1 : 0)
                        .offset(x: intro.out ? c.x : 0, y: intro.out ? c.y : 0)
                        .animation(reduceMotion ? nil : .spring(response: 0.75, dampingFraction: 0.62)
                            .delay(0.15 + Double(i) * 0.07), value: intro.out)
                }
            }
            .frame(width: 420, height: 340)
        .allowsHitTesting(false)
        .onAppear { intro.out = true }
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

    private let diameter: CGFloat = 172
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if model.isScanning {
            TimelineView(.animation(paused: reduceMotion)) { ctx in
                let t = reduceMotion ? 0 : ctx.date.timeIntervalSinceReferenceDate
                let breath = 0.5 + 0.5 * sin(t * 2.2)
                let p = max(0.02, model.progress)
                let angular = AngularGradient(colors: [Theme.teal, Theme.green, Color(red: 0.55, green: 0.95, blue: 0.75)],
                                              center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * p))
                ZStack {
                    Circle().fill(Theme.green.opacity(0.08)).scaleEffect(1.08 + 0.04 * sin(t * 2.6))
                    Circle().stroke(Color.primary.opacity(0.08), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: p)
                        .stroke(Theme.green.opacity(0.16 + 0.12 * breath), style: StrokeStyle(lineWidth: 28, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Circle()
                        .trim(from: 0, to: p)
                        .stroke(angular, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Circle()
                        .trim(from: 0, to: 0.12)
                        .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .padding(22)
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360))
                    Text("\(Int(model.progress * 100))%")
                        .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                }
                .animation(.easeOut(duration: 0.3), value: model.progress)
                .frame(width: diameter, height: diameter)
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
                        Circle().fill(Theme.green.opacity(0.13)).scaleEffect(1.16)
                            .breathing(enabled: !reduceMotion, amount: 0.05)
                        Circle()
                            .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.88, blue: 0.62), Theme.green, Theme.teal],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .shadow(color: Theme.green.opacity(0.5), radius: 30, y: 10)
                        Circle()
                            .fill(RadialGradient(colors: [.white.opacity(0.35), .clear], center: UnitPoint(x: 0.35, y: 0.2),
                                                 startRadius: 0, endRadius: diameter * 0.6))
                        Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05)],
                                                             startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                        VStack(spacing: 6) {
                            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 34, weight: .semibold))
                            Text("Escanear").font(.system(size: 22, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                    }
                    .frame(width: diameter, height: diameter)
                    .breathing(enabled: !reduceMotion, amount: 0.025)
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
    var tint: Color = Theme.green
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            }
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(20)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(LinearGradient(colors: [tint.opacity(0.13), .clear], startPoint: .topLeading, endPoint: .center))
            .allowsHitTesting(false))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.07), radius: 10, y: 4)
    }
}

struct CleanupResultCards: View {
    @ObservedObject var model: CleanupModel
    var navigate: (Module) -> Void

    private let blue = Color(red: 0.35, green: 0.55, blue: 1.0)

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16, alignment: .top)], spacing: 16) {
            junkCard
            largestCard
            diskCard
        }
    }

    private var junkCard: some View {
        CleanupCard(title: "Lixo encontrado", symbol: "trash.fill", tint: Theme.green) {
            CountingBytes(bytes: model.junkBytes)
                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.gradient)
                .minimumScaleFactor(0.6).lineLimit(1)
            HStack(spacing: 6) {
                Circle().fill(Theme.green).frame(width: 8, height: 8)
                Text("\(formatBytes(model.safeBytes)) seguros de apagar").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            HStack(spacing: 10) {
                let none = model.safeBytes == 0 || model.isBusy
                Button { model.cleanSafe() } label: { Text("Limpar agora").lineLimit(1).fixedSize() }
                    .primaryActionStyle()
                    .disabled(none).opacity(none ? 0.4 : 1)
                    .help("Move para a Lixeira só os itens do usuário marcados como Seguro; arquivos de sistema ficam de fora.")
                Button("Ver detalhes") { navigate(.cleanup) }
            }
        }
    }

    private var largestCard: some View {
        CleanupCard(title: "Maior categoria", symbol: "chart.bar.fill", tint: blue) {
            if let c = model.largestCategory, c.cleanableBytes > 0 {
                CountingBytes(bytes: c.cleanableBytes)
                    .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.6).lineLimit(1)
                HStack(spacing: 8) {
                    Image(systemName: c.target.symbol).foregroundStyle(blue)
                    Text(c.target.name).font(.headline).lineLimit(1)
                    SafetyBadge(safety: c.target.safety)
                }
                if model.junkBytes > 0 {
                    ProgressView(value: Double(c.cleanableBytes),
                                 total: Double(max(model.junkBytes, c.cleanableBytes)))
                        .tint(blue)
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
        CleanupCard(title: "Espaço livre", symbol: "internaldrive.fill", tint: Theme.teal) {
            if let d = model.disk {
                CountingBytes(bytes: d.free)
                    .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.6).lineLimit(1)
                ProgressView(value: Double(d.total - d.free), total: Double(max(d.total, 1)))
                    .tint(Theme.teal)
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
        CleanupCard(title: "Onde está o espaço", symbol: "scope", tint: Color(red: 1.0, green: 0.62, blue: 0.2)) {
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
            Text("Quer ir além?").font(.system(size: 20, weight: .bold, design: .rounded))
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
            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }

    private func tile(_ m: Module, _ text: String) -> some View {
        Button { navigate(m) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: m.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(m.tint)
                    .frame(width: 38, height: 38)
                    .background(m.tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(m.title).font(.headline)
                Text(text).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Label("Abrir", systemImage: "arrow.right").font(.caption.bold()).foregroundStyle(m.tint)
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .padding(14)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(CleanupPressStyle())
    }
}

/// Animações contínuas por phaseAnimator: o SwiftUI interpola sozinho, sem refazer a tela a cada quadro
/// (o TimelineView anterior travava os ícones flutuantes).
private extension View {
    @ViewBuilder
    func floating(phase: Double, enabled: Bool) -> some View {
        if enabled {
            self.phaseAnimator([false, true]) { v, up in
                v.offset(y: up ? -7 : 7).rotationEffect(.degrees(up ? 3 : -3))
            } animation: { _ in .easeInOut(duration: 2.2 + phase * 0.25) }
        } else {
            self
        }
    }

    @ViewBuilder
    func breathing(enabled: Bool, amount: CGFloat) -> some View {
        if enabled {
            self.phaseAnimator([false, true]) { v, up in
                v.scaleEffect(up ? 1 + amount : 1)
            } animation: { _ in .easeInOut(duration: 1.9) }
        } else {
            self
        }
    }
}
