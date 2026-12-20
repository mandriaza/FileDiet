import SwiftUI

struct MaintenanceView: View {
    @ObservedObject var model: MaintenanceModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    MxHero(module: .maintenance, satellites: ["memorychip", "internaldrive", "clock.arrow.circlepath"])
                        .frame(maxWidth: .infinity)
                    VStack(spacing: 6) {
                        Text("Manutenção").font(.system(size: 32, weight: .bold, design: .rounded))
                        Text("Rotinas do macOS para quando algo não vai bem. Rode só o que fizer sentido.")
                            .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            .frame(maxWidth: 520)
                    }
                    .frame(maxWidth: .infinity).padding(.bottom, 6)
                    MaintenanceSummaryStrip(model: model)
                    HeavyAppsCard()
                    Text("Rotinas").font(Design.Typo.metricSmall).padding(.top, 10)
                    ForEach(model.tasks) { t in
                        MaintenanceTaskCard(model: model, task: t)
                    }
                }
                .padding(28)
                .frame(maxWidth: 980).frame(maxWidth: .infinity)
            }
            MaintenanceFooter(model: model)
        }
        .onAppear { model.onAppear() }
    }
}

// MARK: - Resumo

struct MaintenanceSummaryStrip: View {
    @ObservedObject var model: MaintenanceModel

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], spacing: 14) {
            MaintenanceStat(title: "Memória livre", symbol: "memorychip",
                            value: model.memory.map { formatBytes($0.free) } ?? "—",
                            detail: model.memory.map { "de \(formatBytes($0.total))" }, tint: Theme.green)
            MaintenanceStat(title: "Memória usada", symbol: "chart.bar.fill",
                            value: model.memory.map { formatBytes($0.used) } ?? "—",
                            detail: model.memory.map { "\(formatBytes($0.compressed)) comprimida" }, tint: Theme.teal)
            MaintenanceStat(title: "Espaço livre", symbol: "internaldrive",
                            value: model.diskFree.map(formatBytes) ?? "—",
                            detail: model.diskTotal.map { "de \(formatBytes($0))" }, tint: Module.maintenance.tint)
            MaintenanceStat(title: "Ligado há", symbol: "clock",
                            value: model.bootDate.map(Self.uptime) ?? "—",
                            detail: model.bootDate.map { "desde \($0.formatted(.dateTime.day().month(.abbreviated).hour().minute()))" },
                            tint: Module.maintenance.tint)
            MaintenanceStat(title: "Snapshots", symbol: "clock.arrow.circlepath",
                            value: model.snapshots.map { "\($0)" } ?? "—",
                            detail: "do Time Machine", tint: Module.maintenance.tint)
                .help("Cópias locais do Time Machine no disco de inicialização.")
            }
            .frame(maxWidth: .infinity) // sem isto o HStack dava à grade só metade da largura
            Button { model.refreshSummary() } label: {
                if model.isLoadingSummary {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .frame(width: 24)
            .help("Atualizar")
            .disabled(model.isLoadingSummary)
        }
    }

    static func uptime(since boot: Date) -> String {
        let s = max(0, Int(Date().timeIntervalSince(boot)))
        let d = s / 86_400, h = (s % 86_400) / 3600, m = (s % 3600) / 60
        if d > 0 { return "\(d) d \(h) h" }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }
}

struct MaintenanceStat: View {
    let title: String
    let symbol: String
    let value: String
    let detail: String?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                MxTile(symbol: symbol, tint: tint, size: 28)
                Text(title).font(.callout.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(value)
                .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(detail ?? " ").font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .mxCard(tint: tint)
    }
}

// MARK: - Cards

struct MaintenanceTaskCard: View {
    @ObservedObject var model: MaintenanceModel
    let task: MaintenanceTask

    private var isOn: Bool { model.selected.contains(task.id) }

    var body: some View {
        let state = model.state(task.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                Toggle("", isOn: Binding(get: { isOn }, set: { _ in model.toggle(task.id) }))
                    .toggleStyle(.checkbox).labelsHidden()
                    .padding(.top, 10)
                    .disabled(model.isRunning)
                MxTile(symbol: task.symbol, tint: Module.maintenance.tint, size: 44, active: isOn)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(task.title).font(.headline)
                        if task.needsAdmin { MaintenanceAdminBadge() }
                    }
                    Text(task.summary).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let w = task.warning {
                        Label(w, systemImage: "exclamationmark.circle")
                            .font(.caption).foregroundStyle(.orange.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if task.id == .thinSnapshots, let n = model.snapshots {
                        Text(n == 0 ? "Nenhum snapshot local no momento." :
                                (n == 1 ? "1 snapshot local no momento." : "\(n) snapshots locais no momento."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if task.id == .purgeMemory, let a = model.memoryBeforePurge, let b = model.memoryAfterPurge {
                        Text("Memória livre: \(formatBytes(a.free)) → \(formatBytes(b.free)) · "
                             + "inativa: \(formatBytes(a.inactive)) → \(formatBytes(b.inactive))")
                            .font(.caption.monospacedDigit()).foregroundStyle(Theme.teal)
                    }
                }
                Spacer(minLength: 8)
                MaintenanceStatusView(state: state)
                    .padding(.top, 8)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.toggle(task.id) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "Marcar ou desmarcar") { model.toggle(task.id) }
            if case .done(let o) = state, !o.output.isEmpty {
                MaintenanceOutputPanel(
                    title: task.id == .verifyDisk ? "Resultado da verificação" : "Saída do comando",
                    output: o.output,
                    isExpanded: Binding(get: { model.expanded.contains(task.id) },
                                        set: { _ in model.toggleExpanded(task.id) }))
                    .padding(.leading, 90)
            }
        }
        .padding(18)
        .mxCard(tint: Module.maintenance.tint, emphasized: isOn)
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous).strokeBorder(stateBorder(state), lineWidth: 1.5))
    }

    private func stateBorder(_ s: MaintenanceModel.TaskState) -> Color {
        switch s {
        case .done(let o): (o.ok ? Theme.green : Color.red).opacity(0.5)
        case .running: Theme.teal.opacity(0.7)
        default: .clear
        }
    }
}

struct MaintenanceAdminBadge: View {
    var body: some View {
        Label("Administrador", systemImage: "lock.fill")
            .font(.caption2.bold())
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Theme.slate.opacity(0.35), in: Capsule())
            .foregroundStyle(.secondary)
            .help("Pede a senha de administrador do Mac.")
    }
}

struct MaintenanceStatusView: View {
    let state: MaintenanceModel.TaskState

    var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .waiting:
            Label("Na fila", systemImage: "hourglass").font(.caption).foregroundStyle(.secondary)
        case .running:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Rodando…").font(.caption).foregroundStyle(.secondary)
            }
        case .done(let o):
            VStack(alignment: .trailing, spacing: 2) {
                Label(o.ok ? "Concluído" : "Erro",
                      systemImage: o.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .font(.caption.bold())
                    .foregroundStyle(o.ok ? Theme.green : .red)
                Text(Self.duration(o.seconds)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                if !o.ok {
                    Text(o.message).font(.caption2).foregroundStyle(.red.opacity(0.85))
                        .multilineTextAlignment(.trailing).lineLimit(3).frame(maxWidth: 220, alignment: .trailing)
                        .textSelection(.enabled)
                }
            }
        }
    }

    static func duration(_ s: Double) -> String {
        if s < 1 { return "menos de 1 s" }
        if s < 60 { return "\(Int(s.rounded())) s" }
        let t = Int(s.rounded())
        return "\(t / 60) min \(t % 60) s"
    }
}

struct MaintenanceOutputPanel: View {
    let title: String
    let output: String
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ScrollView {
                Text(output)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(maxHeight: 220)
            .background(Theme.background, in: RoundedRectangle(cornerRadius: Design.Radius.s))
            .padding(.top, 6)
        } label: {
            Text(title).font(.callout)
        }
    }
}

// MARK: - Rodapé

struct MaintenanceFooter: View {
    @ObservedObject var model: MaintenanceModel

    var body: some View {
        HStack(spacing: 14) {
            if model.isRunning {
                ProgressView(value: Double(model.finishedCount), total: Double(max(model.totalCount, 1)))
                    .tint(Theme.green).frame(maxWidth: 200)
                Text(model.progressText).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            } else if !model.progressText.isEmpty {
                Text(model.progressText).font(.callout).foregroundStyle(.secondary)
            } else {
                let n = model.selected.count
                Text(n == 0 ? "Nenhuma tarefa marcada." : (n == 1 ? "1 tarefa marcada." : "\(n) tarefas marcadas."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button { model.runSelected() } label: {
                Label("Executar selecionadas", systemImage: "play.fill")
            }
            .heroPrimary()
            .disabled(model.isRunning || model.selected.isEmpty)
            .opacity(model.isRunning || model.selected.isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 28).padding(.vertical, 14)
        .background(.bar)
    }
}
