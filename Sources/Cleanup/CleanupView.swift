import SwiftUI

// PROVISÓRIO: será substituído pelo módulo de verdade.
@MainActor
final class CleanupModel: ObservableObject {
    init() {}
}

struct CleanupView: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        Text("Em construção").foregroundStyle(.secondary)
    }
}
