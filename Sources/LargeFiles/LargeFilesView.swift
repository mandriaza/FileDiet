import AppKit
import SwiftUI

struct LargeFilesView: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ModuleHeader(module: .largeFiles,
                         subtitle: "Encontre arquivos pesados que você esqueceu e decida o que sai.")
            LargeFilesOptionsCard(model: model)

            if model.isScanning {
                LargeFilesProgressCard(model: model)
            }

            if model.items.isEmpty {
                if !model.isScanning { LargeFilesEmptyState(model: model) } else { Spacer(minLength: 0) }
            } else {
                LargeFilesResults(model: model)
            }
        }
        .padding(24)
        // Tamanho ideal fixo: sem isso, a lista longa vira a altura ideal da janela inteira.
        .frame(minWidth: 0, idealWidth: 680, maxWidth: .infinity,
               minHeight: 0, idealHeight: 600, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Opções

private struct LargeFilesOptionsCard: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Label {
                    Text(model.rootDisplay).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: "folder.fill").foregroundStyle(Theme.teal)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Design.Radius.s, style: .continuous))
                .help(model.root.path)

                Button("Escolher pasta…") { model.chooseFolder() }
                if !model.isHomeRoot {
                    Button("Pasta pessoal") { model.resetRoot() }
                }
                Spacer()
                if model.isScanning {
                    Button("Cancelar") { model.cancelScan() }
                        .keyboardShortcut(.cancelAction)
                } else if !model.items.isEmpty {
                    Button { model.startScan() } label: {
                        Label("Procurar de novo", systemImage: "magnifyingglass")
                    }
                    .finderPrimaryAction()
                    .lineLimit(1).fixedSize()
                    .disabled(model.trashing)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { sizePicker; toggles; Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 8) {
                    sizePicker
                    HStack(spacing: 18) { toggles }
                }
            }
            .toggleStyle(.checkbox)
            .disabled(model.isScanning)
            .font(.callout)

            // Com a lista na tela, a explicação vira uma dica no ícone para sobrar espaço.
            if model.items.isEmpty && !model.isScanning {
                Text(skipExplanation)
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .heroCard(tint: Module.largeFiles.tint, radius: 20)
    }

    private var sizePicker: some View {
        HStack(spacing: 8) {
            Text("Maiores que").foregroundStyle(.secondary).fixedSize()
            Picker("Tamanho mínimo", selection: $model.minSize) {
                ForEach(LargeFilesModel.sizeOptions, id: \.bytes) { Text($0.label).tag($0.bytes) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(minWidth: 200, maxWidth: 300)
        }
    }

    @ViewBuilder
    private var toggles: some View {
        Toggle("Incluir ~/Library", isOn: $model.includeLibrary)
            .help("A Biblioteca guarda dados de apps. Arquivos grandes ali costumam ser caches ou bancos de dados "
                + "em uso; o módulo Limpeza do sistema cuida deles com mais segurança.")
        Toggle("Incluir ocultas e de desenvolvimento", isOn: $model.includeHiddenAndDev)
            .help("Pastas ocultas, node_modules, .git, Pods, DerivedData e afins.")
        if !model.items.isEmpty || model.isScanning {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
                .help(skipExplanation)
        }
    }

    private var skipExplanation: String {
        var parts: [String] = []
        if !model.includeLibrary { parts.append("~/Library (dados de apps)") }
        if !model.includeHiddenAndDev {
            parts.append("pastas ocultas e de desenvolvimento como node_modules e .git (são recriadas por ferramentas, "
                + "e apagar um arquivo solto pode quebrar um projeto)")
        }
        parts.append("o conteúdo de apps e pacotes (.app, bibliotecas de Fotos), que não se apaga por partes")
        return "Ficam de fora: " + parts.joined(separator: "; ") + ". Nada é apagado sem sua confirmação."
    }
}

// MARK: - Progresso

private struct LargeFilesProgressCard: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        FinderProgressCard(module: .largeFiles, title: "Procurando arquivos grandes…",
                           bytes: model.totalFound, bytesCaption: "em arquivos grandes até agora",
                           detail: "\(LargeFilesModel.count(model.checked)) verificados · "
                               + "\(LargeFilesModel.count(model.items.count)) grandes",
                           path: LargeFilesModel.abbreviate(model.currentFolder)) { EmptyView() }
    }
}

// MARK: - Vazio

private struct LargeFilesEmptyState: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        FinderHero(module: .largeFiles,
                   chips: [("film.fill", Color(red: 0.62, green: 0.45, blue: 0.95)),
                           ("shippingbox.fill", Color(red: 0.35, green: 0.55, blue: 1.0)),
                           ("arrow.down.circle.fill", Theme.green)],
                   title: title, message: message,
                   buttonTitle: model.isScanning ? nil : (model.phase == .idle ? "Procurar arquivos grandes" : "Procurar de novo"),
                   buttonDisabled: model.trashing,
                   action: { model.startScan() })
    }

    private var icon: String {
        switch model.phase {
        case .done: "checkmark.seal"
        case .scanning: "hourglass"
        default: "doc.badge.clock"
        }
    }

    private var title: String {
        switch model.phase {
        case .idle: "Arquivos grandes e esquecidos"
        case .scanning: "Procurando…"
        case .done: "Nada acima de \(LargeFilesModel.sizeLabel(model.scannedMinSize))"
        case .cancelled: "Busca cancelada"
        }
    }

    private var message: String {
        switch model.phase {
        case .idle:
            "Vídeos antigos, instaladores que ficaram em Downloads, backups compactados… "
                + "O FileDiet lista os arquivos maiores que o tamanho escolhido e mostra há quanto tempo "
                + "ninguém os abre. Nenhum vem marcado: você escolhe."
        case .scanning:
            "Os arquivos aparecem aqui conforme forem encontrados."
        case .done:
            "Nenhum arquivo nessa pasta passa do tamanho mínimo. Tente um limite menor ou outra pasta."
        case .cancelled:
            "Nenhum arquivo grande tinha sido encontrado até o cancelamento."
        }
    }
}

// MARK: - Resultados

private struct LargeFilesResults: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        let visible = model.visibleItems
        let summary = model.kindSummary()

        VStack(spacing: 14) {
            FinderStatCard(module: .largeFiles, bytes: model.totalFound,
                           caption: "\(LargeFilesModel.files(model.items.count)) grandes e esquecidos") {
                if !model.selection.isEmpty {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(formatBytes(model.selectedBytes))
                            .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                        Text("selecionados").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            list(visible: visible, summary: summary)
        }
    }

    private func list(visible: [LargeFilesItem], summary: [LargeFilesKind: (count: Int, bytes: Int64)]) -> some View {
        VStack(spacing: 0) {
            filterBar(summary: summary)
                .padding(12)
            Divider().opacity(0.4)
            columnHeader
            Divider().opacity(0.4)

            if visible.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 30)).foregroundStyle(.secondary)
                    Text("Nenhum arquivo com esses filtros.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        if model.grouped {
                            ForEach(model.visibleGroups) { group in
                                Section {
                                    rows(group.items)
                                } header: {
                                    LargeFilesGroupHeader(model: model, group: group)
                                }
                            }
                        } else {
                            rows(visible)
                        }
                    }
                }
            }

            Divider().opacity(0.4)
            LargeFilesFooter(model: model)
        }
        .heroCard(tint: Module.largeFiles.tint, radius: 20)
        .clipShape(RoundedRectangle(cornerRadius: Design.Radius.xxl, style: .continuous))
    }

    @ViewBuilder
    private func rows(_ items: [LargeFilesItem]) -> some View {
        ForEach(items) { item in
            LargeFilesRow(model: model, item: item, selected: model.isSelected(item),
                          badges: model.badges(for: item))
        }
    }

    private func filterBar(summary: [LargeFilesKind: (count: Int, bytes: Int64)]) -> some View {
        // Numa linha quando cabe; senão os tipos ficam numa linha própria e os controles embaixo.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                kindChips(summary: summary)
                Spacer(minLength: 8)
                filterControls
            }
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) { kindChips(summary: summary) }
                HStack(spacing: 8) { Spacer(minLength: 0); filterControls }
            }
        }
        .controlSize(.small)
    }

    private func kindChips(summary: [LargeFilesKind: (count: Int, bytes: Int64)]) -> some View {
        HStack(spacing: 6) {
            let all = summary.values.reduce(0) { $0 + $1.count }
            LargeFilesChip(title: "Todos", symbol: "square.grid.2x2", count: all,
                           active: model.kindFilter == nil) { model.kindFilter = nil }
            ForEach(LargeFilesKind.allCases) { kind in
                if let s = summary[kind] {
                    LargeFilesChip(title: kind.shortTitle, symbol: kind.symbol, count: s.count,
                                   active: model.kindFilter == kind) {
                        model.kindFilter = model.kindFilter == kind ? nil : kind
                    }
                    .help("\(kind.title): \(formatBytes(s.bytes))")
                }
            }
        }
    }

    @ViewBuilder
    private var filterControls: some View {
        Picker("Idade", selection: $model.age) {
            ForEach(LargeFilesAge.allCases) { Text($0.title).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
        Toggle(isOn: $model.onlyCandidates) {
            Label("Bons candidatos", systemImage: "star")
        }
        .toggleStyle(.button)
        .help("Mostra só instaladores esquecidos em Downloads e cópias repetidas (mesmo nome e tamanho).")
        Toggle(isOn: $model.grouped) {
            Image(systemName: "rectangle.grid.1x2")
        }
        .toggleStyle(.button)
        .help("Agrupar por tipo")
    }

    private var columnHeader: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 18, height: 1)
            sortButton(.name).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 42)
            sortButton(.lastUsed).frame(width: 150, alignment: .leading)
            sortButton(.size).frame(width: 90, alignment: .trailing)
            Color.clear.frame(width: 52, height: 1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14).padding(.vertical, 7)
    }

    private func sortButton(_ s: LargeFilesSort) -> some View {
        Button { model.setSort(s) } label: {
            HStack(spacing: 3) {
                Text(s.title)
                if model.sort == s {
                    Image(systemName: model.ascending ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                }
            }
            .foregroundStyle(model.sort == s ? Color.primary : Color.secondary)
        }
        .buttonStyle(.plain)
        .help("Ordenar por \(s.title.lowercased())")
    }
}

private struct LargeFilesChip: View {
    let title: String
    let symbol: String
    let count: Int
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                Text(title).fixedSize()
                Text("\(count)").monospacedDigit().foregroundStyle(active ? Color.white.opacity(0.85) : Color.secondary)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(active ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.white.opacity(0.07)),
                        in: Capsule())
            .foregroundStyle(active ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

private struct LargeFilesCheckbox: View {
    /// true = marcado, false = vazio, nil = parcial.
    let state: Bool?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: state == true ? "checkmark.square.fill" : state == nil ? "minus.square.fill" : "square")
                .font(.system(size: 15))
                .foregroundStyle(state == false ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(Theme.green))
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
    }
}

private struct LargeFilesGroupHeader: View {
    @ObservedObject var model: LargeFilesModel
    let group: LargeFilesGroup

    var body: some View {
        let state = model.groupState(group)
        HStack(spacing: 10) {
            LargeFilesCheckbox(state: state) { model.selectGroup(group, on: state != true) }
                .help(state == true ? "Desmarcar o grupo" : "Marcar o grupo inteiro")
            Image(systemName: group.kind.symbol).foregroundStyle(Theme.teal).frame(width: 20)
            Text(group.kind.title).font(.callout.weight(.semibold))
            Text(LargeFilesModel.files(group.items.count)).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(formatBytes(group.total)).font(.callout.weight(.semibold)).monospacedDigit()
                .padding(.trailing, 62)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Theme.background.opacity(0.96))
    }
}

private struct LargeFilesRow: View {
    @ObservedObject var model: LargeFilesModel
    let item: LargeFilesItem
    let selected: Bool
    let badges: LargeFilesBadges

    var body: some View {
        HStack(spacing: 10) {
            LargeFilesCheckbox(state: selected) { model.toggle(item) }
            FileIconTile(image: model.icon(for: item), tint: Module.largeFiles.tint)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    if badges.contains(.installerInDownloads) {
                        LargeFilesBadge(text: "Instalador em Downloads", symbol: "arrow.down.circle")
                            .help("Instaladores já usados costumam poder sair: o app continua instalado.")
                    }
                    if badges.contains(.duplicate) {
                        Button { model.showInDuplicates?(item) } label: {
                            LargeFilesBadge(text: "Cópia repetida", symbol: "doc.on.doc")
                        }
                        .buttonStyle(.plain)
                        .help("Existe outro arquivo com o mesmo nome e o mesmo tamanho na lista. Toque para conferir em Duplicados.")
                    }
                }
                Text(LargeFilesModel.abbreviate(item.folder))
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(LargeFilesModel.relativeDate(item.lastUsed))
                .font(.caption)
                .foregroundStyle(isOld ? Color.orange.opacity(0.9) : Color.secondary)
                .frame(width: 150, alignment: .leading)
                .help("Último acesso: \(LargeFilesModel.absoluteDate(item.accessed))\n"
                    + "Última modificação: \(LargeFilesModel.absoluteDate(item.modified))")

            Text(formatBytes(item.size))
                .font(.callout.weight(.semibold)).monospacedDigit()
                .frame(width: 90, alignment: .trailing)

            HStack(spacing: 8) {
                Button { model.quickLook(item) } label: { Image(systemName: "eye") }
                    .buttonStyle(.borderless)
                    .help("Pré-visualizar (Quick Look)")
                FinderButton(paths: [item.path])
            }
            .frame(width: 52)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(selected ? Theme.green.opacity(0.10) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(item) }
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: selected ? "Desmarcar" : "Marcar") { model.toggle(item) }
        .contextMenu {
            Button(selected ? "Desmarcar" : "Marcar") { model.toggle(item) }
            Button("Pré-visualizar") { model.quickLook(item) }
            if badges.contains(.duplicate), let show = model.showInDuplicates {
                Button("Ver em Duplicados") { show(item) }
            }
            Button("Mostrar no Finder") { FileOps.revealInFinder([item.path]) }
            Button("Copiar caminho") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.path, forType: .string)
            }
        }
        .overlay(alignment: .bottom) { Divider().opacity(0.25).padding(.leading, 84) }
    }

    private var isOld: Bool {
        guard let d = item.lastUsed, let limit = LargeFilesAge.oneYear.cutoff else { return false }
        return d < limit
    }
}

private struct LargeFilesBadge: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Theme.green.opacity(0.16), in: Capsule())
            .foregroundStyle(Theme.green)
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Rodapé

private struct LargeFilesFooter: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        VStack(spacing: 8) {
            if let msg = model.resultMessage {
                HStack(spacing: 8) {
                    Image(systemName: model.resultIsWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(model.resultIsWarning ? Color.orange : Theme.green)
                    Text(msg).font(.callout).lineLimit(2).truncationMode(.tail)
                    Spacer()
                    Button { model.resultMessage = nil } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fechar aviso").help("Fechar aviso")
                        .buttonStyle(.borderless)
                }
                .padding(10)
                .background((model.resultIsWarning ? Color.orange : Theme.green).opacity(0.12),
                            in: RoundedRectangle(cornerRadius: Design.Radius.s))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if model.selection.isEmpty {
                        Text("Nada selecionado").font(.callout.weight(.medium))
                        Text(statusLine).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    } else {
                        Text("\(LargeFilesModel.files(model.selection.count)) · \(formatBytes(model.selectedBytes))")
                            .font(.callout.weight(.semibold)).monospacedDigit()
                        let hidden = model.hiddenSelectedCount
                        Text(hidden > 0 ? "\(hidden) selecionado(s) fora dos filtros atuais também serão movidos"
                                        : statusLine)
                            .font(.caption).lineLimit(1).truncationMode(.tail)
                            .foregroundStyle(hidden > 0 ? Color.orange : Color.secondary)
                    }
                }
                .layoutPriority(-1)
                Spacer(minLength: 8)
                Button("Marcar visíveis") { model.selectAllVisible() }
                    .buttonStyle(.borderless)
                    .disabled(model.visibleItems.isEmpty)
                    .fixedSize()
                Button("Desmarcar") { model.clearSelection() }
                    .buttonStyle(.borderless)
                    .disabled(model.selection.isEmpty)
                    .fixedSize()
                Button { model.trashSelected() } label: {
                    if model.trashing {
                        HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Movendo…") }
                    } else {
                        Label("Mover para a Lixeira", systemImage: "trash")
                    }
                }
                .finderPrimaryAction()
                .fixedSize()
                .disabled(model.selection.isEmpty || model.trashing || model.isScanning)
                .opacity(model.selection.isEmpty ? 0.45 : 1)
            }
        }
        .padding(12)
    }

    private var statusLine: String {
        var s = "\(LargeFilesModel.files(model.items.count)) encontrados · \(formatBytes(model.totalFound))"
        switch model.phase {
        case .done:
            s += " · \(LargeFilesModel.count(model.checked)) verificados em "
                + String(format: "%.1f s", model.seconds).replacingOccurrences(of: ".", with: ",")
        case .cancelled: s += " · busca cancelada (resultado parcial)"
        default: break
        }
        if model.denied > 0 { s += " · \(model.denied) pasta(s) sem permissão de leitura" }
        return s
    }
}
