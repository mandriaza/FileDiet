import AppKit
import SwiftUI

/// Janelinha flutuante ao lado dos Ajustes: o macOS não abre a lista do Acesso Total ao Disco direto
/// (o endereço só rola até a linha), então a pessoa clica na linha e arrasta o ícone do FileDiet para a lista.
@MainActor
enum FullDiskAccessPanel {
    private static var panel: NSPanel?

    static func show() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 410),
                            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel, .utilityWindow],
                            backing: .buffered, defer: false)
            p.titlebarAppearsTransparent = true
            p.titleVisibility = .hidden
            p.isMovableByWindowBackground = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isReleasedWhenClosed = false
            p.becomesKeyOnlyIfNeeded = true
            p.contentView = NSHostingView(rootView: FullDiskAccessDragView())
            panel = p
        }
        guard let p = panel, let screen = NSScreen.main else { return }
        p.setFrameOrigin(origin(for: p.frame.size, screen: screen))
        p.orderFrontRegardless()

    }

    static func hide() { panel?.orderOut(nil) }

    /// Ao lado da janela dos Ajustes (à direita; sem espaço, à esquerda; sem janela, canto inferior direito).
    private static func origin(for size: NSSize, screen: NSScreen) -> NSPoint {
        let vis = screen.visibleFrame, full = screen.frame
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let info = list.first(where: { ($0[kCGWindowOwnerPID as String] as? Int32) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }),
              let b = info[kCGWindowBounds as String] as? [String: CGFloat],
              let x = b["X"], let y = b["Y"], let w = b["Width"], let h = b["Height"] else {
            return NSPoint(x: vis.maxX - size.width - 24, y: vis.minY + 24)
        }
        // CGWindow usa origem no topo; AppKit, embaixo.
        let top = full.maxY - y
        let py = min(max(top - size.height, vis.minY + 12), vis.maxY - size.height)
        if x + w + 16 + size.width <= vis.maxX { return NSPoint(x: x + w + 16, y: py) }
        if x - size.width - 16 >= vis.minX { return NSPoint(x: x - size.width - 16, y: py) }
        return NSPoint(x: vis.minX + 24, y: max(full.maxY - (y + h) - size.height - 12, vis.minY + 12))
    }
}

private struct FullDiskAccessDragView: View {
    @ObservedObject private var guide = FullDiskAccessGuide.shared

    var body: some View {
        VStack(spacing: 14) {
            if guide.granted {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 54)).foregroundStyle(Theme.green)
                Text("Acesso liberado").font(.title3.bold())
                Text("Pode fechar os Ajustes.").font(.callout).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Libere o FileDiet nos Ajustes").font(.headline)
                        Text("5 cliques, só uma vez.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                VStack(spacing: 8) {
                    guideStep(1, "Na janela ao lado, clique em") {
                        mock { Image(systemName: "internaldrive.fill").foregroundStyle(.gray)
                               Text("Acesso Total ao Disco").font(.system(size: 11, weight: .medium))
                               Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary) }
                    }
                    guideStep(2, "Embaixo da lista, clique no") {
                        mock { Image(systemName: "plus").font(.system(size: 12, weight: .bold)) }
                    }
                    guideStep(3, "Em Aplicativos, escolha e clique em Abrir") {
                        mock { Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 16, height: 16)
                               Text("FileDiet").font(.system(size: 11, weight: .medium)) }
                    }
                    guideStep(4, "No aviso do macOS, clique em") {
                        mock { Text("Ignorar Proteções do Sistema").font(.system(size: 11, weight: .medium)) }
                    }
                    Text("Não use \"Escolher Pastas\": o FileDiet precisa do disco todo para achar o lixo.")
                        .font(.caption).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 34)
                    guideStep(5, "Confirme com a sua senha ou") {
                        mock { Image(systemName: "touchid").foregroundStyle(.pink)
                               Text("Touch ID").font(.system(size: 11, weight: .medium)) }
                    }
                }
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Esperando o acesso. O FileDiet volta sozinho quando ele chegar.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(22)
        .frame(width: 400, height: 410)
        .background(.regularMaterial)
        .onChange(of: guide.granted) { _, ok in
            if ok { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { FullDiskAccessPanel.hide() } }
        }
    }

    private func guideStep<M: View>(_ n: Int, _ text: String, @ViewBuilder mock m: () -> M) -> some View {
        HStack(spacing: 10) {
            Text("\(n)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(Theme.green.gradient, in: Circle())
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            m()
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Design.Radius.m, style: .continuous))
    }

    /// Miniatura do controle que a pessoa vai procurar nos Ajustes.
    private func mock<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 5) { c() }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: Design.Radius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Design.Radius.xs, style: .continuous).strokeBorder(Theme.green.opacity(0.7), lineWidth: 1.2))
    }
}
