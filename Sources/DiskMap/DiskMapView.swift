import SwiftUI

// PROVISÓRIO: será substituído pelo módulo de verdade.
@MainActor
final class DiskMapModel: ObservableObject {
    init() {}
}

struct DiskMapView: View {
    @ObservedObject var model: DiskMapModel

    var body: some View {
        Text("Em construção").foregroundStyle(.secondary)
    }
}
