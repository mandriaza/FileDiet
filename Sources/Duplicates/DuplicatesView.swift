import AppKit
import ImageIO
import SwiftUI

struct DuplicatesView: View {
    @ObservedObject var model: DuplicatesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ModuleHeader(module: .duplicates,
                         subtitle: "Ache cópias exatas e fotos parecidas e libere espaço sem perder nenhuma.")

            Picker("Modo", selection: $model.mode) {
                ForEach(DuplicatesMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 360, alignment: .leading)
            .disabled(model.isScanning)

            DuplicatesOptionsCard(model: model)

            if model.isScanning && model.scanningMode == model.mode {
                DuplicatesProgressCard(model: model)
            }

            if model.groups.isEmpty {
                if !model.isScanning { DuplicatesEmptyState(model: model) } else { Spacer(minLength: 0) }
            } else {
                DuplicatesResults(model: model)
            }
        }
        .padding(24)
        .frame(minWidth: 0, idealWidth: 680, maxWidth: .infinity,
               minHeight: 0, idealHeight: 600, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Opções

private struct DuplicatesOptionsCard: View {
    @ObservedObject var model: DuplicatesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                folders
                Spacer(minLength: 8)
                action
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { modeOption; Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 8) { modeOption }
            }
            .disabled(model.isScanning)
            .font(.callout)

            if model.mode == .photos && model.truncated {
                Label("Só as primeiras 6.000 fotos foram comparadas. Escolha menos pastas para conferir o restante.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Label("O que fica de fora", systemImage: "info.circle")
                .font(.caption).foregroundStyle(.secondary)
                .help(skipExplanation)
        }
        .padding(16)
        .heroCard(tint: Module.duplicates.tint, radius: 20)
    }

    private var folders: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Os caminhos quebram em várias linhas de chips e cada um se trunca no meio se não couber.
            DuplicatesFlowLayout(spacing: 6) {
                    ForEach(model.roots, id: \.self) { url in
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill").foregroundStyle(Theme.teal)
                            Text(DuplicatesModel.abbreviate(url.path))
                                .font(.callout.monospaced())
                                .lineLimit(1).truncationMode(.middle)
                            Button { model.removeFolder(url) } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .disabled(model.isScanning)
                            .help("Remover esta pasta da busca")
                        }
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Design.Radius.s, style: .continuous))
                        .help(url.path)
                    }
                    if model.roots.isEmpty {
                        Text("Nenhuma pasta escolhida").font(.callout).foregroundStyle(.secondary)
                    }
            }
            HStack(spacing: 8) {
                Button("Adicionar pasta…") { model.addFolder() }
                Button("Restaurar padrão") { model.resetFolders() }
            }
            .disabled(model.isScanning)
        }
    }

    @ViewBuilder
    private var action: some View {
        if model.isScanning {
            Button("Cancelar") { model.cancelScan() }
                .keyboardShortcut(.cancelAction)
        } else if !model.groups.isEmpty {
            Button { model.startScan() } label: {
                Label("Procurar de novo",
                      systemImage: "magnifyingglass")
            }
            .finderPrimaryAction()
            .disabled(model.roots.isEmpty || model.trashing)
        }
    }

    @ViewBuilder
    private var modeOption: some View {
        if model.mode != .photos {
            HStack(spacing: 8) {
                Text("Maiores que").foregroundStyle(.secondary).fixedSize()
                Picker("Tamanho mínimo", selection: model.mode == .versions ? $model.versionMinSize : $model.minSize) {
                    ForEach(DuplicatesModel.sizeOptions, id: \.bytes) { Text($0.label).tag($0.bytes) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 250)
            }
        } else {
            HStack(spacing: 8) {
                Text("Semelhança").foregroundStyle(.secondary).fixedSize()
                Picker("Semelhança", selection: $model.similarity) {
                    ForEach(PhotoSimilarity.allCases) { level in
                        Text(level.title).tag(level).help(level.help)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }
            Text(model.similarity.help)
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var skipExplanation: String {
        var s = "Ficam de fora: arquivos ocultos, ~/Library, a Lixeira, pastas de desenvolvimento (node_modules, .git) "
            + "e pacotes (.app). A biblioteca do app Fotos também não entra, porque mexer nela corrompe a biblioteca. "
            + "Arquivos que estão só na nuvem não são lidos. Nada é movido sem sua confirmação."
        if model.mode == .photos {
            s += " Em fotos, só as primeiras 6.000 são comparadas."
        }
        return s
    }
}

// MARK: - Progresso

private struct DuplicatesProgressCard: View {
    @ObservedObject var model: DuplicatesModel

    var body: some View {
        FinderProgressCard(module: .duplicates, title: model.stage.isEmpty ? "Procurando cópias…" : model.stage,
                           bytes: 0, bytesCaption: "",
                           fraction: model.total > 0 ? Double(min(model.done, model.total)) / Double(model.total) : nil,
                           detail: model.total > 0
                               ? "\(model.stage) · \(DuplicatesModel.count(model.done)) de \(DuplicatesModel.count(model.total))"
                               : model.stage,
                           path: model.current.isEmpty ? "" : DuplicatesModel.abbreviate(model.current)) { EmptyView() }
    }
}

// MARK: - Vazio

private struct DuplicatesEmptyState: View {
    @ObservedObject var model: DuplicatesModel

    private enum Situation { case idle, scanning, done, cancelled }

    private var situation: Situation {
        if model.scanningMode == model.mode {
            switch model.phase {
            case .scanning: return .scanning
            case .done: return .done
            case .cancelled: return .cancelled
            case .idle: return .idle
            }
        }
        return model.hasScannedCurrentMode ? .done : .idle
    }

    var body: some View {
        FinderHero(module: .duplicates, chips: chips, title: title, message: message,
                   buttonTitle: situation == .idle ? idleButton : "Procurar de novo",
                   buttonDisabled: model.roots.isEmpty || model.trashing,
                   action: { model.startScan() })
    }

    private var idleButton: String {
        switch model.mode {
        case .files: "Procurar duplicados"
        case .versions: "Procurar versões"
        case .photos: "Procurar fotos parecidas"
        }
    }

    private var chips: [(symbol: String, tint: Color)] {
        switch model.mode {
        case .photos: [("photo.fill", Color(red: 1.0, green: 0.62, blue: 0.2)),
                       ("camera.fill", Color(red: 0.35, green: 0.55, blue: 1.0)), ("sparkles", Theme.green)]
        case .versions: [("doc.fill", Color(red: 0.35, green: 0.55, blue: 1.0)),
                         ("clock.arrow.circlepath", Color(red: 1.0, green: 0.62, blue: 0.2)), ("film.fill", Theme.green)]
        case .files: [("doc.fill", Color(red: 0.35, green: 0.55, blue: 1.0)),
                      ("music.note", Color(red: 1.0, green: 0.62, blue: 0.2)), ("film.fill", Theme.green)]
        }
    }

    private var icon: String {
        switch situation {
        case .done: "checkmark.seal"
        case .scanning: "hourglass"
        default: switch model.mode {
            case .files: "doc.on.doc"
            case .versions: "square.stack.3d.down.right"
            case .photos: "photo.on.rectangle.angled"
            }
        }
    }

    private var title: String {
        switch (situation, model.mode) {
        case (.idle, .files): "Arquivos idênticos"
        case (.idle, .photos): "Fotos semelhantes"
        case (.idle, .versions): "Versões repetidas"
        case (.done, .versions): "Nenhuma versão repetida"
        case (.scanning, _): "Procurando…"
        case (.done, .files): "Nenhuma cópia encontrada"
        case (.done, .photos): "Nenhuma foto parecida"
        case (.cancelled, _): "Busca cancelada"
        }
    }

    private var message: String {
        switch (situation, model.mode) {
        case (.idle, .files):
            "Acha arquivos com exatamente o mesmo conteúdo, mesmo com nomes diferentes. "
                + "Tudo menos a cópia mais antiga de cada grupo já vem marcado; você confere e move para a Lixeira."
        case (.idle, .versions):
            "Acha o mesmo arquivo salvo ou exportado várias vezes na mesma pasta, como \"Video(1).mov\", "
                + "\"Video(2).mov\" e \"Video copy.mov\". O conteúdo é diferente, então nada vem marcado: "
                + "a versão mais recente é sugerida para ficar."
        case (.scanning, .versions):
            "Os grupos aparecem aqui quando a listagem terminar."
        case (.done, .versions):
            "Nenhum arquivo com várias versões nessas pastas com o tamanho mínimo escolhido."
        case (.idle, .photos):
            "Acha fotos iguais ou muito parecidas, como rajadas e versões redimensionadas. "
                + "Nada vem marcado: você escolhe o que sai, e a de maior resolução é sugerida para ficar."
        case (.scanning, .files):
            "Os grupos aparecem aqui conforme forem encontrados."
        case (.scanning, .photos):
            "Os grupos aparecem aqui quando a comparação terminar."
        case (.done, .files):
            "Não há arquivos repetidos nessas pastas com o tamanho mínimo escolhido. "
                + "Tente um limite menor ou outras pastas."
        case (.done, .photos):
            "Nenhuma foto parecida com esse nível de semelhança. Tente um nível mais solto ou outras pastas."
        case (.cancelled, _):
            "Nenhum grupo tinha sido encontrado até o cancelamento."
        }
    }
}

// MARK: - Resultados

private struct DuplicatesResults: View {
    @ObservedObject var model: DuplicatesModel

    var body: some View {
        VStack(spacing: 14) {
            FinderStatCard(module: .duplicates, bytes: model.totalReclaimable,
                           caption: "liberáveis · \(DuplicatesModel.count(model.groups.count)) grupos, "
                               + "\(DuplicatesModel.count(model.totalCopies)) cópias") { EmptyView() }
            list(groups: model.groups)
        }
    }

    private func list(groups: [DupGroup]) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                summaryBar
                if let note = model.sharedNote {
                    Label(note, systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding(12)
            Divider().opacity(0.4)

            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.files) { file in
                                DuplicatesRow(model: model, group: group, file: file,
                                              selected: model.isSelected(file),
                                              isKeeper: file.path == group.keeper.path)
                            }
                        } header: {
                            DuplicatesGroupHeader(group: group, photos: model.mode == .photos,
                                                  versions: model.mode == .versions)
                        }
                    }
                }
            }

            Divider().opacity(0.4)
            DuplicatesFooter(model: model)
        }
        .heroCard(tint: Module.duplicates.tint, radius: 20)
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous))
    }

    private var summaryBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { summaryText; Spacer(minLength: 8); buttons }
            VStack(alignment: .leading, spacing: 8) {
                summaryText
                HStack(spacing: 10) { buttons; Spacer(minLength: 0) }
            }
        }
    }

    private var summaryText: some View {
        let g = model.groups.count
        let c = model.totalCopies
        return Text("\(DuplicatesModel.count(g)) \(g == 1 ? "grupo" : "grupos") · "
            + "\(DuplicatesModel.count(c)) \(c == 1 ? "cópia" : "cópias")")
            .font(.callout.weight(.semibold)).monospacedDigit()
            .lineLimit(1)
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Marcar todas menos a sugerida") { model.selectAllButKeepers() }
            .fixedSize()
        Button("Limpar seleção") { model.clearSelection() }
            .disabled(model.selection.isEmpty)
            .fixedSize()
    }
}

private struct DuplicatesGroupHeader: View {
    let group: DupGroup
    let photos: Bool
    var versions = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: photos ? "photo.on.rectangle" : versions ? "square.stack.3d.down.right" : "doc.on.doc")
                .foregroundStyle(Theme.teal).frame(width: 20)
            Text(title).font(.callout.weight(.semibold)).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background.opacity(0.96))
    }

    private var title: String {
        let n = group.files.count
        let reclaim = "\(formatBytes(group.reclaimable)) liberáveis"
        if photos {
            return "\(n) fotos parecidas · \(reclaim)"
        }
        if versions {
            return "\(DupGroupName.base(group.keeper.name)) · \(n) versões · \(reclaim)"
        }
        let each = formatBytes(group.files.first?.allocated ?? 0)
        return "\(n) cópias · \(each) cada · \(reclaim)"
    }
}

private struct DuplicatesCheckbox: View {
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: selected ? "checkmark.square.fill" : "square")
                .font(.system(size: 15))
                .foregroundStyle(selected ? AnyShapeStyle(Theme.green) : AnyShapeStyle(Color.secondary))
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
    }
}

private struct DuplicatesRow: View {
    @ObservedObject var model: DuplicatesModel
    let group: DupGroup
    let file: DupFile
    let selected: Bool
    let isKeeper: Bool

    private var photos: Bool { model.mode == .photos }

    var body: some View {
        HStack(spacing: 10) {
            DuplicatesCheckbox(selected: selected) { model.toggle(file, in: group) }

            if photos {
                ThumbnailView(path: file.path, side: 52)
            } else {
                FileIconTile(image: model.icon(for: file), tint: Module.duplicates.tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(file.name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    if isKeeper {
                        keeperBadge
                    } else if file.sharesStorage {
                        cloneBadge
                    }
                }
                Text(DuplicatesModel.abbreviate(file.folder))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(DuplicatesModel.dateLabel(file.modified))
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 130, alignment: .leading)

            VStack(alignment: .trailing, spacing: 2) {
                Text(formatBytes(file.allocated))
                    .font(.callout.weight(.semibold)).monospacedDigit()
                if photos && file.width > 0 && file.height > 0 {
                    Text("\(file.width) × \(file.height) px")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .frame(width: 92, alignment: .trailing)

            HStack(spacing: 8) {
                Button { model.quickLook(file) } label: { Image(systemName: "eye") }
                    .buttonStyle(.borderless)
                    .help("Pré-visualizar (Quick Look)")
                FinderButton(paths: [file.path])
            }
            .frame(width: 52)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(selected ? Theme.green.opacity(0.10) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.quickLook(file) }
        .onTapGesture { model.toggle(file, in: group) }
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: selected ? "Desmarcar" : "Marcar") { model.toggle(file, in: group) }
        .accessibilityAction(named: "Pré-visualizar") { model.quickLook(file) }
        .contextMenu {
            Button(selected ? "Desmarcar" : "Marcar") { model.toggle(file, in: group) }
            Button("Pré-visualizar") { model.quickLook(file) }
            Button("Mostrar no Finder") { FileOps.revealInFinder([file.path]) }
            Button("Copiar caminho") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.path, forType: .string)
            }
        }
        .overlay(alignment: .bottom) { Divider().opacity(0.25).padding(.leading, 40) }
    }

    private var cloneBadge: some View {
        Text("Clone")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.secondary.opacity(0.18), in: Capsule())
            .foregroundStyle(.secondary)
            .fixedSize()
            .help("Clone APFS da cópia sugerida: divide o mesmo espaço em disco. Apagá-lo não libera espaço.")
    }

    private var keeperBadge: some View {
        Text("Manter")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Theme.green.opacity(0.16), in: Capsule())
            .foregroundStyle(Theme.green)
            .fixedSize()
            .help(photos ? "Cópia sugerida para ficar: a de maior resolução."
                         : "Cópia sugerida para ficar: a mais antiga.")
    }
}

// MARK: - Rodapé

private struct DuplicatesFooter: View {
    @ObservedObject var model: DuplicatesModel

    var body: some View {
        let chosen = model.selectedFiles
        let bytes = model.selectedBytes
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if chosen.isEmpty {
                    Text("Nada selecionado").font(.callout.weight(.medium))
                } else {
                    let n = chosen.count
                    Text("\(DuplicatesModel.count(n)) \(n == 1 ? "selecionada" : "selecionadas") · "
                        + "\(formatBytes(bytes)) \(n == 1 ? "será liberado" : "serão liberados")")
                        .font(.callout.weight(.semibold)).monospacedDigit()
                    let shared = model.selectedSharedCount
                    if shared > 0 {
                        Text(shared == 1 ? "1 selecionada é clone e não libera espaço"
                                         : "\(shared) selecionadas são clones e não liberam espaço")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                if let msg = model.resultMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(model.resultIsWarning ? Color.orange : Theme.green)
                        .lineLimit(2)
                }
            }
            .layoutPriority(-1)
            Spacer(minLength: 8)
            Button { model.trashSelected() } label: {
                if model.trashing {
                    HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Movendo…") }
                } else {
                    Label("Mover para a Lixeira", systemImage: "trash")
                }
            }
            .finderPrimaryAction()
            .fixedSize()
            .disabled(chosen.isEmpty || model.trashing)
            .opacity(chosen.isEmpty ? 0.45 : 1)
        }
        .padding(12)
    }
}

// MARK: - Miniaturas

@MainActor
final class ThumbnailLoader: ObservableObject {
    @Published var image: NSImage?

    private struct Box: @unchecked Sendable { let image: NSImage? }

    nonisolated(unsafe) private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 600
        return c
    }()

    private var loadedPath: String?

    func load(_ path: String) async {
        if loadedPath == path, image != nil { return }
        loadedPath = path
        let key = path as NSString
        if let cached = Self.cache.object(forKey: key) {
            image = cached
            return
        }
        image = nil
        let box = await Task.detached(priority: .utility) { () -> Box in
            let url = URL(fileURLWithPath: path) as CFURL
            guard let src = CGImageSourceCreateWithURL(url, nil) else { return Box(image: nil) }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 160,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else {
                return Box(image: nil)
            }
            return Box(image: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
        }.value
        guard !Task.isCancelled, loadedPath == path, let img = box.image else { return }
        Self.cache.setObject(img, forKey: key)
        image = img
    }
}

struct ThumbnailView: View {
    let path: String
    let side: CGFloat
    @StateObject private var loader = ThumbnailLoader()

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Design.Radius.xs).fill(Color.white.opacity(0.06))
            if let img = loader.image {
                Image(nsImage: img)
                    .resizable().interpolation(.high)
                    .scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.xs))
        .task(id: path) { await loader.load(path) }
    }
}

/// Dispõe os filhos em linhas, quebrando para a próxima quando falta largura.
private struct DuplicatesFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(width: bounds.width, subviews: subviews)
        for (i, f) in r.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY),
                              proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            var sz = s.sizeThatFits(.unspecified)
            if width.isFinite { sz.width = min(sz.width, width) }
            if x > 0 && x + sz.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowH), frames)
    }
}

/// Nome do grupo de versões: o nome-base sem as marcas de cópia, com a extensão original.
enum DupGroupName {
    static func base(_ name: String) -> String {
        let key = DuplicatesScanner.versionKey(name)
        let ext = (name as NSString).pathExtension
        let stem = (key as NSString).deletingPathExtension
        let original = (name as NSString).deletingPathExtension
        // Mantém maiúsculas do nome original quando possível.
        let shown = original.lowercased().hasPrefix(stem) ? String(original.prefix(stem.count)) : stem
        return ext.isEmpty ? shown : shown + "." + ext
    }
}
