import AppKit
import SwiftUI

// MARK: - Dados do plano

/// Para onde vai o que for limpo.
enum CleanupDestination: Int, Sendable, Comparable {
    case trash, deleteForever, admin

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .trash: "Lixeira"
        case .deleteForever: "Apagado de vez (da Lixeira)"
        case .admin: "Apagado de vez, como administrador"
        }
    }

    var symbol: String {
        switch self {
        case .trash: "trash"
        case .deleteForever: "flame"
        case .admin: "lock.fill"
        }
    }

    var isPermanent: Bool { self != .trash }
}

/// Um item de primeiro nível que o plano vai limpar.
struct CleanupPlanEntry: Sendable, Identifiable, Hashable {
    let path: String
    let name: String
    let categoryID: String
    let categoryName: String
    let symbol: String
    let bytes: Int64
    let files: Int
    let destination: CleanupDestination
    var id: String { path }
}

// MARK: - Lógica pura: resumo, grupos, maiores arquivos

struct CleanupPreviewSummary: Sendable, Equatable {
    var items = 0
    var files = 0
    var bytes: Int64 = 0
    /// Itens e bytes por destino, na ordem Lixeira, apagar de vez, administrador.
    var byDestination: [(destination: CleanupDestination, items: Int, bytes: Int64)] = []
    var runsSimctl = false

    static func == (a: Self, b: Self) -> Bool {
        a.items == b.items && a.files == b.files && a.bytes == b.bytes && a.runsSimctl == b.runsSimctl
            && a.byDestination.map { [$0.destination.rawValue, $0.items, Int($0.bytes)] }
            == b.byDestination.map { [$0.destination.rawValue, $0.items, Int($0.bytes)] }
    }

    /// "Lixeira" ou "Lixeira + administrador", conforme o que o plano contém.
    var destinationText: String {
        byDestination.map { d in
            switch d.destination {
            case .trash: "Lixeira"
            case .deleteForever: "apagar de vez"
            case .admin: "administrador"
            }
        }.joined(separator: " + ")
    }
}

struct CleanupPreviewGroup: Sendable, Identifiable {
    let id: String
    let name: String
    let symbol: String
    let destination: CleanupDestination
    /// Do maior para o menor.
    let entries: [CleanupPlanEntry]
    var bytes: Int64 { entries.reduce(0) { $0 + $1.bytes } }
    var files: Int { entries.reduce(0) { $0 + $1.files } }
}

/// Um arquivo dentro de um item, para a lista da prévia.
struct PreviewFile: Sendable, Hashable, Identifiable {
    let path: String
    let bytes: Int64
    var id: String { path }
}

/// Resultado da enumeração de um item: os maiores arquivos e os totais.
struct PreviewListing: Sendable {
    var files: [PreviewFile] = []
    var totalFiles = 0
    var totalBytes: Int64 = 0
    /// Pastas que não puderam ser lidas (sem permissão).
    var unreadable = 0
    var canceled = false

    /// Arquivos que existem mas não aparecem na lista (o "… e mais N arquivos").
    var hiddenCount: Int { max(0, totalFiles - files.count) }
}

/// Guarda só os `limit` maiores arquivos, sem acumular milhões de entradas.
struct TopFilesCollector: Sendable {
    let limit: Int
    private var buffer: [PreviewFile] = []
    private(set) var total = 0
    private(set) var totalBytes: Int64 = 0

    init(limit: Int) { self.limit = max(1, limit) }

    static func ordered(_ a: PreviewFile, _ b: PreviewFile) -> Bool {
        a.bytes != b.bytes ? a.bytes > b.bytes : a.path < b.path
    }

    mutating func add(path: String, bytes: Int64) {
        total += 1
        totalBytes += bytes
        buffer.append(PreviewFile(path: path, bytes: bytes))
        // Quem sai agora já perdeu para `limit` outros arquivos: nunca volta ao topo.
        if buffer.count >= limit * 4 + 64 {
            buffer.sort(by: Self.ordered)
            buffer.removeLast(buffer.count - limit)
        }
    }

    func result() -> [PreviewFile] {
        Array(buffer.sorted(by: Self.ordered).prefix(limit))
    }
}

enum CleanupPreviewLogic {
    static let fileLimit = 200

    static func summary(of plan: CleanupPlan) -> CleanupPreviewSummary {
        var s = CleanupPreviewSummary()
        s.runsSimctl = plan.runSimctl
        for e in plan.entries {
            s.items += 1
            s.files += e.files
            s.bytes += e.bytes
        }
        for d in [CleanupDestination.trash, .deleteForever, .admin] {
            let es = plan.entries.filter { $0.destination == d }
            if !es.isEmpty { s.byDestination.append((d, es.count, es.reduce(0) { $0 + $1.bytes })) }
        }
        return s
    }

    /// Categorias na ordem do plano; dentro de cada uma, do maior item para o menor.
    static func groups(of plan: CleanupPlan) -> [CleanupPreviewGroup] {
        var order: [String] = []
        var byCat: [String: [CleanupPlanEntry]] = [:]
        for e in plan.entries {
            if byCat[e.categoryID] == nil { order.append(e.categoryID) }
            byCat[e.categoryID, default: []].append(e)
        }
        return order.compactMap { id in
            guard let es = byCat[id], let first = es.first else { return nil }
            let sorted = es.sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.path < $1.path }
            return CleanupPreviewGroup(id: id, name: first.categoryName, symbol: first.symbol,
                                       destination: first.destination, entries: sorted)
        }
    }

    /// "… e mais 1.234 arquivos", ou nil se a lista está completa.
    static func moreText(_ l: PreviewListing) -> String? {
        let n = l.hiddenCount
        guard n > 0 else { return nil }
        return n == 1 ? "… e mais 1 arquivo" : "… e mais \(n.formatted()) arquivos"
    }

    static func unreadableText(_ l: PreviewListing) -> String? {
        guard l.unreadable > 0 else { return nil }
        return l.unreadable == 1 ? "1 pasta sem permissão de leitura ficou de fora."
            : "\(l.unreadable) pastas sem permissão de leitura ficaram de fora."
    }

    /// Enumeração só de leitura. Não segue links simbólicos, tolera pastas sem permissão e para
    /// quando `isCancelled` devolve true. Bloqueia: chame fora da main actor.
    static func listFiles(in path: String, limit: Int = fileLimit,
                          isCancelled: () -> Bool = { Task.isCancelled }) -> PreviewListing {
        final class Counter: @unchecked Sendable { var n = 0 }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        let keySet = Set(keys)
        var top = TopFilesCollector(limit: limit)
        var listing = PreviewListing()
        let root = URL(fileURLWithPath: path)

        func size(_ v: URLResourceValues) -> Int64 { Int64(v.totalFileAllocatedSize ?? v.fileSize ?? 0) }

        guard let rv = try? root.resourceValues(forKeys: keySet) else { return listing }
        if rv.isSymbolicLink == true { return listing }
        if rv.isRegularFile == true {
            top.add(path: path, bytes: size(rv))
        } else {
            let denied = Counter()
            if let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [],
                                                       errorHandler: { _, _ in denied.n += 1; return true }) {
                while let url = e.nextObject() as? URL {
                    if isCancelled() { listing.canceled = true; break }
                    guard let v = try? url.resourceValues(forKeys: keySet),
                          v.isSymbolicLink != true, v.isRegularFile == true else { continue }
                    top.add(path: url.path, bytes: size(v))
                }
            } else {
                denied.n += 1
            }
            listing.unreadable = denied.n
        }
        listing.files = top.result()
        listing.totalFiles = top.total
        listing.totalBytes = top.totalBytes
        return listing
    }
}

// MARK: - Modelo da folha

@MainActor
final class CleanupPreviewModel: ObservableObject, Identifiable {
    let plan: CleanupPlan
    let summary: CleanupPreviewSummary
    let groups: [CleanupPreviewGroup]
    @Published var expanded: Set<String> = []
    @Published private(set) var listings: [String: PreviewListing] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]

    init(plan: CleanupPlan) {
        self.plan = plan
        summary = CleanupPreviewLogic.summary(of: plan)
        groups = CleanupPreviewLogic.groups(of: plan)
    }

    func isLoading(_ e: CleanupPlanEntry) -> Bool { tasks[e.path] != nil && listings[e.path] == nil }

    func toggle(_ e: CleanupPlanEntry) {
        if expanded.contains(e.path) {
            expanded.remove(e.path)
            // Fecha o item: para a leitura que ainda estiver em andamento.
            if listings[e.path] == nil { tasks[e.path]?.cancel(); tasks[e.path] = nil }
        } else {
            expanded.insert(e.path)
            load(e)
        }
    }

    func load(_ e: CleanupPlanEntry) {
        guard listings[e.path] == nil, tasks[e.path] == nil else { return }
        let path = e.path
        tasks[path] = Task { [weak self] in
            let l = await Task.detached(priority: .utility) { CleanupPreviewLogic.listFiles(in: path) }.value
            guard let self, !l.canceled else { return }
            self.listings[path] = l
            self.tasks[path] = nil
        }
    }

    func cancelAll() {
        for t in tasks.values { t.cancel() }
        tasks = [:]
    }

    deinit { for t in tasks.values { t.cancel() } }
}

/// Guarda a prévia aberta na tela de Limpeza.
@MainActor
final class CleanupPreviewPresenter: ObservableObject {
    @Published var current: CleanupPreviewModel?

    func show(plan: CleanupPlan) {
        guard !plan.isEmpty else { return }
        current = CleanupPreviewModel(plan: plan)
    }

    func close() {
        current?.cancelAll()
        current = nil
    }
}

// MARK: - Folha "Prévia da limpeza"

struct CleanupPreviewSheet: View {
    @ObservedObject var model: CleanupPreviewModel
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.gradient)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Prévia da limpeza").font(.title2.bold())
                        Text("Nada foi apagado ainda. Confira o que vai sair antes de confirmar.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                summaryStrip
                destinationNotes
            }
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(model.groups) { g in
                        CleanupPreviewGroupCard(model: model, group: g)
                    }
                    if model.summary.runsSimctl {
                        Label("Também remove os simuladores indisponíveis (xcrun simctl).", systemImage: "iphone")
                            .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 14)
            }

            Divider()
            HStack(spacing: 12) {
                Text(footerNote).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancelar", action: cancel).keyboardShortcut(.cancelAction)
                Button(action: confirm) { Label("Confirmar e limpar", systemImage: "sparkles") }
                    .primaryActionStyle()
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(Theme.panel.opacity(0.6))
        }
        .background(Theme.background)
        .frame(minWidth: 680, idealWidth: 760, minHeight: 480, idealHeight: 600)
    }

    private var summaryStrip: some View {
        let s = model.summary
        return HStack(spacing: 10) {
            CleanupStat(title: "Itens", value: s.items.formatted(), symbol: "square.stack.3d.up.fill", tint: Theme.teal)
            CleanupStat(title: "Arquivos", value: s.files.formatted(), symbol: "doc.fill", tint: Theme.slate)
            CleanupStat(title: "Tamanho", value: formatBytes(s.bytes), symbol: "internaldrive.fill", tint: Theme.green)
            CleanupStat(title: "Destino", value: s.destinationText.isEmpty ? "—" : s.destinationText,
                        symbol: "trash.fill", tint: s.byDestination.contains { $0.destination.isPermanent } ? .orange : Theme.slate)
        }
    }

    @ViewBuilder
    private var destinationNotes: some View {
        let ds = model.summary.byDestination
        if ds.contains(where: { $0.destination.isPermanent }) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(ds, id: \.destination) { d in
                    Label("\(d.destination.label): \(d.items == 1 ? "1 item" : "\(d.items) itens"), "
                          + formatBytes(d.bytes),
                          systemImage: d.destination.symbol)
                        .font(.caption)
                        .foregroundStyle(d.destination.isPermanent ? Color.orange : Color.secondary)
                }
            }
        }
    }

    private var footerNote: String {
        let ds = model.summary.byDestination.map(\.destination)
        if ds.contains(.admin) { return "Itens de sistema não voltam: serão apagados de vez e pedem a senha." }
        if ds.contains(.deleteForever) { return "O que sai da Lixeira não pode ser recuperado." }
        return "Os itens vão para a Lixeira; você ainda pode recuperá-los."
    }
}

struct CleanupPreviewGroupCard: View {
    @ObservedObject var model: CleanupPreviewModel
    let group: CleanupPreviewGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: group.symbol)
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.gradient)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: Design.Radius.s))
                Text(group.name).font(.headline)
                Label(group.destination.label, systemImage: group.destination.symbol)
                    .font(.caption.bold())
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background((group.destination.isPermanent ? Color.orange : Theme.teal).opacity(0.18), in: Capsule())
                    .foregroundStyle(group.destination.isPermanent ? Color.orange : Theme.teal)
                Spacer()
                Text(cleanupFilesText(group.files)).font(.caption).foregroundStyle(.secondary)
                Text(formatBytes(group.bytes)).font(.headline.monospacedDigit())
            }
            ForEach(group.entries) { e in
                CleanupPreviewItemRow(model: model, entry: e)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 14)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: Design.Radius.l))
    }
}

struct CleanupPreviewItemRow: View {
    @ObservedObject var model: CleanupPreviewModel
    let entry: CleanupPlanEntry

    var body: some View {
        let open = model.expanded.contains(entry.path)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { model.toggle(entry) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: open ? "chevron.down" : "chevron.right")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 12)
                        Text(entry.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 12)
                        Text(cleanupFilesText(entry.files)).font(.caption).foregroundStyle(.secondary)
                        Text(formatBytes(entry.bytes)).font(.callout.monospacedDigit())
                            .frame(minWidth: 70, alignment: .trailing)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(CleanupScanner.tilde(entry.path))
                FinderButton(paths: [entry.path])
            }
            .padding(.vertical, 5)
            if open { fileList.padding(.leading, 20).padding(.bottom, 6) }
            Divider().opacity(0.4)
        }
    }

    @ViewBuilder
    private var fileList: some View {
        if let l = model.listings[entry.path] {
            VStack(alignment: .leading, spacing: 3) {
                if l.files.isEmpty {
                    Text("Nenhum arquivo encontrado dentro deste item.").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(l.files) { f in
                    HStack(spacing: 10) {
                        Text(formatBytes(f.bytes)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .frame(width: 70, alignment: .trailing)
                        Text(CleanupScanner.tilde(f.path)).font(.caption)
                            .lineLimit(1).truncationMode(.middle)
                            .help(f.path)
                        Spacer(minLength: 0)
                    }
                }
                if let more = CleanupPreviewLogic.moreText(l) {
                    Text(more).font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                }
                if let note = CleanupPreviewLogic.unreadableText(l) {
                    Label(note, systemImage: "eye.slash").font(.caption).foregroundStyle(.orange)
                }
            }
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Lendo os arquivos…").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Dados de demonstração (SelfTest)

extension CleanupPreviewModel {
    /// Monta um plano com as pastas de primeiro nível de `folder` (só leitura) para a captura de tela.
    static func demo(folder: String?) -> CleanupPreviewModel {
        let root = folder ?? CleanupCatalog.h("Library/Caches")
        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: root)) ?? []).sorted()
        var plan = CleanupPlan()
        var measured: [CleanupPlanEntry] = []
        for (i, n) in names.prefix(9).enumerated() {
            let p = root + "/" + n
            let u = DiskUsage.size(of: p)
            let cat = i < 6 ? ("demo-cache", "Caches de apps", "internaldrive", CleanupDestination.trash)
                            : ("demo-sys", "Logs do sistema", "doc.text", CleanupDestination.admin)
            measured.append(CleanupPlanEntry(path: p, name: n, categoryID: cat.0, categoryName: cat.1, symbol: cat.2,
                                             bytes: u.bytes, files: u.files, destination: cat.3))
        }
        plan.entries = measured
        plan.bytes = measured.reduce(0) { $0 + $1.bytes }
        plan.moveToTrash = measured.filter { $0.destination == .trash }.map(\.path)
        plan.removeAsAdmin = measured.filter { $0.destination == .admin }.map(\.path)
        let m = CleanupPreviewModel(plan: plan)
        if let biggest = m.groups.first?.entries.first { m.toggle(biggest) }
        return m
    }
}

extension CleanupModel {
    /// O mesmo plano que "Limpar" usaria agora, para a prévia.
    func selectedPlan() -> CleanupPlan {
        CleanupPlanner.plan(for: categories.filter(\.selectable), only: selection)
    }
}
