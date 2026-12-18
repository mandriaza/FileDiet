import AppKit
import SwiftUI

/// Janelinha flutuante ao lado dos Ajustes: o macOS não abre a lista do Acesso Total ao Disco direto
/// (o endereço só rola até a linha), então a pessoa clica na linha e arrasta o ícone do FileDiet para a lista.
@MainActor
enum FullDiskAccessPanel {
    private static var panel: NSPanel?

    static func show() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 250),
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
                HStack(alignment: .top, spacing: 10) {
                    step("1", "Clique em **Acesso Total ao Disco** nos Ajustes.")
                    step("2", "Arraste o ícone abaixo para a lista.")
                }
                AppIconDragSource()
                    .frame(width: 84, height: 84)
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                    .help("Arraste para a lista do Acesso Total ao Disco")
                Text("Ou: botão **+** e escolha o FileDiet em Aplicativos.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(22)
        .frame(width: 340, height: 250)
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

/// Arrasto nativo do .app: não ativa o FileDiet (a janela principal não cobre os Ajustes no meio do arrasto).
private struct AppIconDragSource: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ v: DragView, context: Context) {}

    final class DragView: NSView, NSDraggingSource {
        private let icon = NSApp.applicationIconImage ?? NSImage()
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }
        override func draw(_ r: NSRect) { icon.draw(in: bounds) }
        override func mouseDown(with event: NSEvent) { NSApp.preventWindowOrdering() }
        override func mouseDragged(with event: NSEvent) {
            let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
            item.setDraggingFrame(bounds, contents: icon)
            beginDraggingSession(with: [item], event: event, source: self)
        }
        func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation {
            [.copy, .link, .generic]
        }
    }
}
