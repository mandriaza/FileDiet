import AppKit
import SwiftUI

/// Janela "Atualização do FileDiet": versão nova, notas da release e ações.
struct UpdaterView: View {
    @ObservedObject var model: UpdaterModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let r = model.release {
                ScrollView {
                    Text(UpdaterNotes.render(r.notes))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
            }
            status
            Toggle("Verificar atualizações automaticamente", isOn: $model.autoCheck)
                .font(.callout)
            buttons
        }
        .padding(20)
        .frame(width: 560, height: 460)
        .background(Theme.background)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text("Nova versão do FileDiet disponível").font(.title3.bold())
                if let r = model.release {
                    Text("A versão \(r.version.description) está disponível. Você tem a \(model.currentVersionText).")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var status: some View {
        switch model.phase {
        case .downloading(let p):
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: p).tint(Theme.green)
                Text("Baixando… \(Int(p * 100))%").font(.caption).foregroundStyle(.secondary)
            }
        case .verifying:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Conferindo o SHA-256 e a assinatura…").font(.callout).foregroundStyle(.secondary)
            }
        case .installing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Instalando: o FileDiet vai fechar e abrir de novo.").font(.callout).foregroundStyle(.secondary)
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            switch model.phase {
            case .downloading, .verifying:
                Spacer()
                Button("Cancelar") { model.cancelDownload() }
            case .installing:
                Spacer()
            case .failed:
                Button("Abrir página da release") { model.openReleasePage() }
                Spacer()
                Button("Fechar") { model.remindLater() }
                    .keyboardShortcut(.cancelAction)
                Button("Tentar de novo") { model.installNow() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            default:
                Button("Pular esta versão") { model.skipVersion() }
                Spacer()
                Button("Lembrar depois") { model.remindLater() }
                    .keyboardShortcut(.cancelAction)
                Button("Atualizar agora") { model.installNow() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// Converte as notas da release (markdown) em texto formatado. O SwiftUI só desenha a parte "inline"
/// do markdown, então títulos e listas são ajustados linha a linha.
enum UpdaterNotes {
    static func render(_ markdown: String) -> AttributedString {
        let text = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return AttributedString("Esta versão não tem notas.") }
        var out = AttributedString()
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        for (i, raw) in lines.enumerated() {
            var line = raw
            var heading = false
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") {
                line = String(trimmed.drop(while: { $0 == "#" })).trimmingCharacters(in: .whitespaces)
                heading = true
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                let indent = String(line.prefix(while: { $0 == " " }))
                line = indent + "• " + trimmed.dropFirst(2)
            }
            var piece = (try? AttributedString(
                markdown: line,
                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(line)
            if heading { piece.font = .headline }
            out += piece
            if i < lines.count - 1 { out += AttributedString("\n") }
        }
        return out
    }
}
