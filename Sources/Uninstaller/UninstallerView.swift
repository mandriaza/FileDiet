import SwiftUI

// PROVISÓRIO: será substituído pelo módulo de verdade.
@MainActor
final class UninstallerModel: ObservableObject {
    init() {}
}

struct UninstallerView: View {
    @ObservedObject var model: UninstallerModel

    var body: some View {
        Text("Em construção").foregroundStyle(.secondary)
    }
}
