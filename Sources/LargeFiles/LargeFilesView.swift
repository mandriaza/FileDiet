import SwiftUI

// PROVISÓRIO: será substituído pelo módulo de verdade.
@MainActor
final class LargeFilesModel: ObservableObject {
    init() {}
}

struct LargeFilesView: View {
    @ObservedObject var model: LargeFilesModel

    var body: some View {
        Text("Em construção").foregroundStyle(.secondary)
    }
}
