import SwiftUI
import PySolEngine

@main
struct PySolNativeApp: App {
    var body: some Scene {
        WindowGroup {
            EngineReadyView()
        }
    }
}

/// Placeholder table. The game browser replaces this view once the classic games are in place.
struct EngineReadyView: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("PySol Native")
                .font(.largeTitle)
            Text("Engine \(PySolNative.engineVersion)")
                .foregroundStyle(.secondary)
            Text("\(GameCatalog.allMetadata.count) tableau games ready")
                .foregroundStyle(.secondary)
            Text(PySolNative.targetTriple)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(minWidth: 720, minHeight: 480)
    }
}
