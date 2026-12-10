import SwiftUI

// PROVISÓRIO: será substituído pelo módulo de verdade.
struct SmartScanView: View {
    @ObservedObject var model: CleanupModel
    var navigate: (Module) -> Void

    var body: some View {
        Text("Em construção").foregroundStyle(.secondary)
    }
}
