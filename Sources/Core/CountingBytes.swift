import SwiftUI

/// Tamanho em bytes que, ao aparecer ou mudar, conta até o valor (≈1 s). A unidade fica fixa na do valor
/// final, para o texto não pular de KB para MB para GB no meio da contagem. Com "Reduzir movimento",
/// mostra o valor direto.
struct CountingBytes: View {
    let bytes: Int64
    @StateObject private var shown = CountingValue()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CountingBytesText(value: shown.value, target: bytes)
            .onAppear { animate(to: bytes) }
            .onChange(of: bytes) { animate(to: bytes) }
    }

    private func animate(to target: Int64) {
        if reduceMotion { shown.value = Double(target); return }
        withAnimation(.easeOut(duration: 1.1)) { shown.value = Double(target) }
    }
}

@MainActor
final class CountingValue: ObservableObject {
    @Published var value: Double = 0
}

/// O texto em si: `Animatable`, então o SwiftUI o redesenha a cada quadro com o valor intermediário.
private struct CountingBytesText: View, @preconcurrency Animatable {
    var value: Double
    let target: Int64

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Self.format(Int64(value.rounded()), unitOf: target))
    }

    static func format(_ b: Int64, unitOf target: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = target >= 1_000_000_000 ? .useGB : target >= 1_000_000 ? .useMB : [.useKB, .useBytes]
        return f.string(fromByteCount: b)
    }
}
