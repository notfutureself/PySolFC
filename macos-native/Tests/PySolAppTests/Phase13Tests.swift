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
    #expect(SidebarTitlebarButton.buttonSize == NSSize(width: 32, height: 24))
}

@MainActor
@Test func windowedSidebarButtonSitsInTheLeftTitlebarAccessory() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-sidebar-accessory-\(UUID().uuidString)", isDirectory: true)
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
    for _ in 0..<16 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(40))
    }

    #expect(window.toolbar?.isVisible != true)
    #expect(window.titlebarAccessoryViewControllers.contains { $0.layoutAttribute == .left })
    #expect(themeFrameHasSidebarButton(window) == false)
    let button = try #require(SidebarTitlebarButton.installedButton(in: window))
    #expect(button.window === window)
    #expect(button.isHidden == false)
    let buttonFrame = button.convert(button.bounds, to: nil)
    let zoom = try #require(window.standardWindowButton(.zoomButton))
    let zoomFrame = zoom.convert(zoom.bounds, to: nil)
    #expect(buttonFrame.minX + 1 >= zoomFrame.maxX)
    #expect(buttonFrame.minX < zoomFrame.maxX + 40)
    #expect(abs(buttonFrame.midY - zoomFrame.midY) < 18)
}

@MainActor
private func themeFrameHasSidebarButton(_ window: NSWindow) -> Bool {
    guard let theme = window.contentView?.superview else { return false }
    return theme.subviews.contains {
        ($0 as? NSButton)?.identifier?.rawValue == SidebarTitlebarButton.identifier
    }
}
