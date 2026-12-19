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
            Button(model.text("toolbar.newDeal")) { model.newDeal() }
                .keyboardShortcut("n")
            Button(model.text("toolbar.restartDeal")) { model.restartDeal() }
                .keyboardShortcut("r")
            Button(model.text("toolbar.surprise")) { model.surpriseMe() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.isReplaying)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(model.text("toolbar.undo")) { model.undo() }
                .keyboardShortcut("z")
                .disabled(!model.canUndo)
            Button(model.text("toolbar.redo")) { model.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.canRedo)
        }
        CommandMenu(model.text("menu.game")) {
            Button(model.text("toolbar.hint")) { model.showHint() }
                .keyboardShortcut("h", modifiers: [])
                .disabled(model.isReplaying || model.game.state.won)
            Button(model.text("toolbar.autoComplete")) { model.autoComplete() }
                .disabled(model.isReplaying || model.game.state.won)
            Button(model.text("menu.dealFromStock")) { model.dealStock() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(!model.canDealStock)
            Divider()
            Button(model.text("toolbar.rules")) { model.presentRules() }
            Button(model.text("toolbar.statistics")) { model.showStats = true }
            Divider()
            Menu(model.text("language.menu")) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Button {
                        model.setLanguage(language)
                    } label: {
                        if language == model.profile.language {
                            Label(model.languageTitle(language), systemImage: "checkmark")
                        } else {
                            Text(model.languageTitle(language))
                        }
                    }
                }
            }
            CardsetPicker(model: model)
            TablePicker(model: model)
            SoundPicker(model: model)
        }
    }
}
