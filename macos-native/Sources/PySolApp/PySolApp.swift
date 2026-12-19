import SwiftUI
import PySolEngine

@main
struct PySolNativeApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView(model: AppRuntime.model)
        }
        .defaultSize(width: 1200, height: 800)
        .commands { GameCommands(model: AppRuntime.model) }
    }
}

@MainActor
enum AppRuntime {
    static let model = AppModel()
}

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            GameBrowser(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            TableScreen(model: model)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 960, minHeight: 640)
        .sheet(isPresented: $model.showStats) {
            StatsSheet(model: model)
        }
    }
}

@MainActor
struct GameCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Deal") { model.newDeal() }
                .keyboardShortcut("n")
            Button("Restart Deal") { model.restartDeal() }
                .keyboardShortcut("r")
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { model.undo() }
                .keyboardShortcut("z")
                .disabled(!model.canUndo)
            Button("Redo") { model.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.canRedo)
        }
        CommandMenu("Game") {
            Button("Hint") { model.showHint() }
                .keyboardShortcut("h", modifiers: [])
                .disabled(model.isReplaying || model.game.state.won)
            Button("Auto-Complete") { model.autoComplete() }
                .disabled(model.isReplaying || model.game.state.won)
            Button("Deal from Stock") { model.dealStock() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!model.canDealStock)
            Divider()
            Button("Rules") { model.presentRules() }
            Button("Statistics") { model.showStats = true }
            Divider()
            Menu("Felt") {
                ForEach(FeltTheme.allCases) { theme in
                    Button(theme.label) { model.theme = theme }
                }
            }
        }
    }
}
