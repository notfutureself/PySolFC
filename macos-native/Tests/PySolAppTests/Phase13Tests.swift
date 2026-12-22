import AppKit
import SwiftUI
import Testing
@testable import PySolApp

@Test func sidebarAccessoryUsesTheLeftTitlebarSlot() {
    #expect(SidebarTitlebarButton.accessoryLayout == .left)
}

@Test func sidebarControlDoesNotStayOnTheGameWindow() {
    #expect(SidebarTitlebarButton.placesControlOnGameWindow(fullscreen: false) == false)
    #expect(SidebarTitlebarButton.placesControlOnGameWindow(fullscreen: true) == false)
}

@Test func sidebarButtonKeepsTheTitlebarHitTarget() {
    #expect(SidebarTitlebarButton.buttonSize == NSSize(width: 28, height: 28))
}

@MainActor
@Test func windowedSidebarButtonIsTheSystemToolbarToggle() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-sidebar-float-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.setLanguage(.en)
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 60, width: 1200, height: 800),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1200, height: 800))
    window.orderFrontRegardless()
    defer {
        window.contentViewController = nil
        window.close()
    }
    for _ in 0..<12 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(40))
    }

    // Review 25g: the sidebar button is the system toggle in the visible toolbar.
    #expect(window.toolbar?.isVisible == true)
    if let accessory = SidebarTitlebarButton.installedButton(in: window) {
        #expect(accessory.isHidden)
    }
    if let floating = SidebarFloatingButton.installed(in: window) {
        #expect(floating.isHidden)
    }
    let button = try #require(systemSidebarToggle(in: window))
    let buttonFrame = button.convert(button.bounds, to: nil)
    let zoom = try #require(window.standardWindowButton(.zoomButton))
    let zoomFrame = zoom.convert(zoom.bounds, to: nil)
    #expect(buttonFrame.minX > zoomFrame.maxX)
}

@MainActor
private func themeFrameHasSidebarButton(_ window: NSWindow) -> Bool {
    guard let theme = window.contentView?.superview else { return false }
    return theme.subviews.contains {
        ($0 as? NSButton)?.identifier?.rawValue == SidebarTitlebarButton.identifier
    }
}
