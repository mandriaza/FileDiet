import AppKit
import SwiftUI

struct HeavyAppsCard: View {
    @StateObject private var model = HeavyAppsModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.gradient)
                    .frame(width: 38, height: 38)
                    .background(Theme.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Apps pesados").font(.headline)
                    Text("Quem mais usa o processador e a memória agora. Atualiza sozinho a cada 3 segundos.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Picker("", selection: $model.sortByMemory) {
                    Text("CPU").tag(false)
                    Text("Memória").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 130)
                Button { model.refresh() } label: {
                    if model.isLoading { ProgressView().controlSize(.small) }
                    else { Label("Atualizar", systemImage: "arrow.clockwise") }
                }
                .disabled(model.isLoading)
            }

            if model.rows.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Medindo…").font(.callout).foregroundStyle(.secondary)
                }.padding(.vertical, 8)
            } else {
                let maxCPU = max(model.rows.map { $0.group.cpu }.max() ?? 1, 100)
                VStack(spacing: 0) {
                    ForEach(model.rows) { row in
                        HeavyAppRowView(model: model, row: row, maxCPU: maxCPU)
                        if row.id != model.rows.last?.id { Divider().opacity(0.3) }
                    }
                }
            }
            if let m = model.message {
                Text(m).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.05)))
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

struct HeavyAppRowView: View {
    @ObservedObject var model: HeavyAppsModel
    let row: HeavyAppRow
    let maxCPU: Double

    var body: some View {
        let g = row.group
        let asked = model.terminating[row.id] != nil
        HStack(spacing: 10) {
            Group {
                if let icon = row.icon { Image(nsImage: icon).resizable() }
                else { Image(systemName: "terminal").resizable().scaledToFit().padding(4).foregroundStyle(.secondary) }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.displayName).font(.callout).lineLimit(1)
                if g.processCount > 1 {
                    Text("\(g.processCount) processos").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                Text(String(format: "%.1f %%", g.cpu)).font(.callout.monospacedDigit())
                ProgressView(value: min(g.cpu, maxCPU), total: maxCPU)
                    .tint(g.cpu > 80 ? .orange : Theme.green).frame(width: 70)
            }
            .frame(width: 80, alignment: .trailing)
            Text(formatBytes(g.memory)).font(.callout.monospacedDigit())
                .frame(width: 80, alignment: .trailing)
            actions(asked: asked)
                .frame(width: 150, alignment: .trailing)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private func actions(asked: Bool) -> some View {
        if let why = row.refusal {
            Text(why).font(.caption2).foregroundStyle(.secondary).lineLimit(1).help(why)
        } else if asked {
            if model.canForce(row) {
                Button("Forçar encerramento") { model.forceQuit(row) }
                    .controlSize(.small).foregroundStyle(.red)
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Encerrando…").font(.caption).foregroundStyle(.secondary)
                }
            }
        } else {
            Button("Encerrar") { model.quit(row) }.controlSize(.small)
        }
    }
}
