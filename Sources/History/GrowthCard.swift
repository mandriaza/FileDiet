import SwiftUI

/// "O que cresceu desde a última vez", com alerta quando o total passa de 5 GB.
struct GrowthCard: View {
    let report: GrowthReport?
    /// Quantos retratos existem (para distinguir "primeira medição" de "aguarde 1 hora").
    let snapshotCount: Int

    private static let orange = Color.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("O que mudou desde a última vez", systemImage: "chart.line.uptrend.xyaxis")
                .font(.subheadline.bold()).foregroundStyle(.secondary)
            if let r = report {
                if r.isAlert { alertBanner(r) }
                content(r)
            } else {
                Text(snapshotCount <= 1 ? "Primeira medição. Volte depois." : "Medição recente. Volte daqui a algumas horas.")
                    .font(.headline)
                Text("Guardamos um retrato de cada escaneamento para mostrar o que cresceu no seu Mac.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(18)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.xl, style: .continuous)
            .strokeBorder((report?.isAlert ?? false) ? Self.orange.opacity(0.5) : .white.opacity(0.06)))
    }

    private func alertBanner(_ r: GrowthReport) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Self.orange)
            Text("Seu Mac ganhou \(formatBytes(r.totalDelta)) desde a medição de \(relative(r.since)). Vale dar uma olhada.")
                .font(.callout.bold())
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Self.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: Design.Radius.m, style: .continuous))
    }

    @ViewBuilder
    private func content(_ r: GrowthReport) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: r.totalDelta >= 0 ? "arrow.up.right" : "arrow.down.right")
                .foregroundStyle(color(r.totalDelta))
            Text(signed(r.totalDelta))
                .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(color(r.totalDelta))
            Text("desde a medição de \(relative(r.since))").font(.callout).foregroundStyle(.secondary)
        }
        HStack(spacing: 14) {
            if let f = r.freeDelta {
                Label("Espaço livre \(signed(f))", systemImage: "internaldrive")
                    .foregroundStyle(f >= 0 ? Theme.green : Self.orange)
            }
            if let w = r.weekDelta {
                Label("Há uma semana: \(signed(w))", systemImage: "calendar")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        if r.grew.isEmpty && r.shrank.isEmpty {
            Text("Nenhuma categoria mudou mais de 50 MB.").font(.callout).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(r.grew + r.shrank, id: \.id) { c in
                    HStack(spacing: 8) {
                        Image(systemName: c.delta > 0 ? "arrow.up" : "arrow.down")
                            .font(.caption.bold()).foregroundStyle(color(c.delta)).frame(width: 14)
                        Text(c.name).font(.callout).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(signed(c.delta)).font(.callout.monospacedDigit()).foregroundStyle(color(c.delta))
                    }
                }
            }
        }
    }

    private func color(_ d: Int64) -> Color { d > 0 ? Self.orange : Theme.green }

    private func signed(_ d: Int64) -> String { (d >= 0 ? "+" : "−") + formatBytes(abs(d)) }

    private func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }
}

/// Telas de teste (SelfTest): retratos sintéticos gravados numa pasta temporária.
enum GrowthDemo {
    @MainActor
    static func view(withData: Bool) -> AnyView {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("filediet-growth-\(UUID().uuidString)")
        let store = HistoryStore(directory: dir)
        let gb: Int64 = 1_073_741_824, mb: Int64 = 1_048_576
        if withData {
            let now = Date()
            store.append(ScanSnapshot(date: now.addingTimeInterval(-7 * 86_400), total: 20 * gb, free: 80 * gb,
                                      categories: ["caches": 8 * gb, "logs": 500 * mb, "derived": 6 * gb]))
            store.append(ScanSnapshot(date: now.addingTimeInterval(-3 * 86_400), total: 22 * gb, free: 78 * gb,
                                      categories: ["caches": 9 * gb, "logs": 600 * mb, "derived": 6 * gb]))
            store.append(ScanSnapshot(date: now, total: 30 * gb, free: 70 * gb,
                                      categories: ["caches": 12 * gb + 200 * mb, "logs": 100 * mb, "derived": 3 * gb,
                                                   "trash": 6 * gb]))
        }
        let list = store.load()
        let names = Dictionary(CleanupCatalog.all.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let report = GrowthReport.make(from: list) { names[$0] ?? $0 }
        return AnyView(GrowthCard(report: report, snapshotCount: list.count).padding(28).frame(maxHeight: .infinity, alignment: .top))
    }
}
