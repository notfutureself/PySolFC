import AppKit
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
        .onAppear { SidebarSearchFocus.install() }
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
            Button(model.backHelp()) { model.returnToPreviousGame() }
                .disabled(!model.canReturnToPreviousGame)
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

/// Clicks on the table do not take keyboard focus away from the sidebar search field.
/// H and Space are then inserted into the search. A query that matches nothing used to
/// remove the list that hosts the field, so the sidebar could not be cleared.
@MainActor
enum SidebarSearchFocus {
    private static var monitor: Any?

    static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            MainActor.assumeIsolated {
                resignIfClickLeavesText(event)
            }
            return event
        }
    }

    static func resignIfClickLeavesText(_ event: NSEvent) {
        guard let window = event.window else { return }
        guard window.firstResponder is NSTextView else { return }
        guard clickIsInsideTextInput(hitView(for: event), window: window) == false else { return }
        window.makeFirstResponder(nil)
    }

    static func hitView(for event: NSEvent) -> NSView? {
        guard let window = event.window, let content = window.contentView else { return nil }
        let inContent = content.convert(event.locationInWindow, from: nil)
        let inSuperview = content.superview?.convert(inContent, from: content) ?? event.locationInWindow
        return content.hitTest(inSuperview)
    }

    static func clickIsInsideTextInput(_ hit: NSView?, window: NSWindow) -> Bool {
        guard let hit else { return false }
        if let editor = window.firstResponder as? NSTextView {
            if hit === editor || hit.isDescendant(of: editor) { return true }
            if let field = editor.delegate as? NSTextField, hit === field || hit.isDescendant(of: field) {
                return true
            }
        }
        var current: NSView? = hit
        while let view = current {
            if view is NSTextField || view is NSTextView { return true }
            current = view.superview
        }
        return false
    }
}
