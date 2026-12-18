import AppKit
import SwiftUI

/// Janelinha flutuante ao lado dos Ajustes: o macOS não abre a lista do Acesso Total ao Disco direto
/// (o endereço só rola até a linha), então a pessoa clica na linha e arrasta o ícone do FileDiet para a lista.
@MainActor
enum FullDiskAccessPanel {
    private static var panel: NSPanel?

    static func show() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 270),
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
        guard let p = panel, let screen = NSScreen.main?.visibleFrame else { return }
        p.setFrameOrigin(NSPoint(x: screen.maxX - p.frame.width - 24, y: screen.minY + 24))
        p.orderFrontRegardless()
    }

    static func hide() { panel?.orderOut(nil) }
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
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
                    Text("Libere o FileDiet").font(.headline)
                    Spacer()
                }
                VStack(alignment: .leading, spacing: 9) {
                    step("1", "Clique em **Acesso Total ao Disco**.")
                    step("2", "Clique no **+** embaixo da lista.")
                    step("3", "Escolha **FileDiet** em Aplicativos e clique em **Abrir**.")
                    step("4", "Confirme com a sua senha ou Touch ID.")
                }
                Text("O FileDiet percebe sozinho quando o acesso chegar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(22)
        .frame(width: 340, height: 270)
        .background(.regularMaterial)
        .onChange(of: guide.granted) { _, ok in
            if ok { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { FullDiskAccessPanel.hide() } }
        }
    }

    private func step(_ n: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(n).font(.caption.bold()).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(Theme.green, in: Circle())
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

