import AppKit
import ObjectiveC

/// Where the toolbar's vertical split should meet the sidebar.
/// The detail titlebar material is laid out a few points to the left of the sidebar's
/// right edge, so the top bar paints into the sidebar. The correction starts that
/// material on the edge. A closed sidebar has no edge to follow.
enum ToolbarSeam {
    struct Correction: Equatable {
        var minX: CGFloat
        var width: CGFloat
    }

    /// Left column's right edge, in window coordinates, while a real sidebar is open.
    static func sidebarEdge(columns: [CGRect]) -> CGFloat? {
        let visible = columns.filter { $0.width > 40 && $0.height > 40 }
        guard visible.count >= 2 else { return nil }
        guard let left = visible.min(by: { $0.minX < $1.minX }), left.minX < 2 else { return nil }
        guard visible.contains(where: { $0.minX > left.minX + 20 }) else { return nil }
        return left.maxX
    }

    /// A titlebar fill that crosses the sidebar edge. The sidebar's own fill ends on the edge and is left alone.
    static func detailBackground(minX: CGFloat, width: CGFloat, edge: CGFloat) -> Correction? {
        let maxX = minX + width
        guard minX > 1, minX < edge - 0.5, maxX > edge + 0.5 else { return nil }
        return Correction(minX: edge, width: maxX - edge)
    }

    /// A titlebar seam that sits entirely inside the sidebar, a few points wide.
    static func divider(minX: CGFloat, width: CGFloat, edge: CGFloat) -> Correction? {
        let maxX = minX + width
        guard width > 0.5, width < 16, minX < edge - 0.5, maxX <= edge + 0.5, edge - minX < 16 else { return nil }
        return Correction(minX: edge, width: width)
    }

    @MainActor
    private static var aligning = false

    /// Pulls the detail titlebar fill and its seam onto the sidebar edge. Safe to call every frame.
    @MainActor
    static func align(window: NSWindow) {
        if aligning { return }
        aligning = true
        defer { aligning = false }
        guard let root = window.contentView?.superview else { return }
        guard let edge = sidebarEdge(columns: splitColumns(in: root)) else { return }
        walk(root) { view in
            let name = String(describing: type(of: view))
            let frame = view.convert(view.bounds, to: nil)
            let correction: Correction?
            if name == "NSTitlebarBackgroundView" {
                correction = detailBackground(minX: frame.minX, width: frame.width, edge: edge)
            } else if name == "NSTitlebarContainerBlockingView" {
                correction = divider(minX: frame.minX, width: frame.width, edge: edge)
            } else {
                correction = nil
            }
            guard let correction else { return }
            place(view, correction: correction, windowFrame: frame)
        }
    }

    @MainActor
    private static func splitColumns(in root: NSView) -> [CGRect] {
        var columns: [CGRect] = []
        walk(root) { view in
            guard let split = view as? NSSplitView, split.isVertical else { return }
            for item in split.arrangedSubviews {
                columns.append(split.convert(item.frame, to: nil))
            }
        }
        return columns
    }

    @MainActor
    private static func place(_ view: NSView, correction: Correction, windowFrame: NSRect) {
        guard let superview = view.superview else { return }
        let target = NSRect(x: correction.minX, y: windowFrame.minY, width: correction.width, height: windowFrame.height)
        let local = superview.convert(target, from: nil)
        guard abs(view.frame.minX - local.minX) > 0.4 || abs(view.frame.width - local.width) > 0.4 else { return }
        view.frame = local
    }

    @MainActor
    private static func walk(_ view: NSView, visit: (NSView) -> Void) {
        visit(view)
        for subview in view.subviews {
            walk(subview, visit: visit)
        }
    }
}

/// One sidebar button, immediately to the right of the traffic lights. The window toolbar stays
/// hidden, so the old strip of controls cannot come back. The button is a sibling of the
/// traffic lights' theme frame: a titlebar accessory hides with the toolbar.
@MainActor
enum SidebarTitlebarButton {
    private static var hostKey: UInt8 = 0
    private static var syncing = false
    static let identifier = "sidebar.toggle"
    static let buttonSize = NSSize(width: 28, height: 22)

    static func sync(window: NSWindow, model: AppModel) {
        if syncing { return }
        syncing = true
        defer { syncing = false }
        if window.toolbar?.isVisible == true {
            window.toolbar?.isVisible = false
        }
        retireSystemToggle(window)
        guard let theme = window.contentView?.superview,
              let anchor = window.standardWindowButton(.zoomButton)
                ?? window.standardWindowButton(.miniaturizeButton)
                ?? window.standardWindowButton(.closeButton) else { return }
        let button = installedButton(in: theme) ?? install(in: theme)
        let host = objc_getAssociatedObject(button, &hostKey) as? SidebarToggleHost
        host?.model = model
        host?.sync(button)
        let anchorFrame = anchor.convert(anchor.bounds, to: theme)
        let next = NSRect(
            x: anchorFrame.maxX + 8,
            y: anchorFrame.midY - buttonSize.height / 2,
            width: buttonSize.width,
            height: buttonSize.height
        )
        if button.frame.integral != next.integral {
            button.frame = next
        }
        if theme.subviews.last !== button {
            theme.addSubview(button)
        }
    }

    /// SwiftUI keeps its own sidebar toggle in the toolbar after `.toolbar(removing:)`.
    /// The toolbar is hidden; this also collapses that item so it cannot draw or take a click.
    private static func retireSystemToggle(_ window: NSWindow) {
        guard let toolbar = window.toolbar else { return }
        for item in toolbar.items where item.itemIdentifier.rawValue.contains("toggleSidebar") {
            guard let view = item.view else { continue }
            view.isHidden = true
            view.alphaValue = 0
            if view.frame.size != .zero {
                view.frame.size = .zero
            }
        }
    }

    private static func installedButton(in theme: NSView) -> NSButton? {
        theme.subviews.compactMap { $0 as? NSButton }.first { $0.identifier?.rawValue == identifier }
    }

    private static func install(in theme: NSView) -> NSButton {
        let button = NSButton()
        button.identifier = NSUserInterfaceItemIdentifier(identifier)
        button.bezelStyle = .texturedRounded
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.controlSize = .small
        button.isBordered = true
        button.setButtonType(.momentaryPushIn)
        button.translatesAutoresizingMaskIntoConstraints = true
        let host = SidebarToggleHost()
        button.target = host
        button.action = #selector(SidebarToggleHost.toggle(_:))
        objc_setAssociatedObject(button, &hostKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        button.frame = NSRect(origin: .zero, size: buttonSize)
        theme.addSubview(button)
        return button
    }
}

@MainActor
private final class SidebarToggleHost: NSObject {
    weak var model: AppModel?
    private var painted: String?

    @objc func toggle(_ sender: NSButton) {
        model?.toggleSidebar()
        sync(sender)
    }

    func sync(_ button: NSButton) {
        guard let model else { return }
        let title = model.sidebarToggleTitle()
        if button.toolTip != title {
            button.toolTip = title
            button.setAccessibilityLabel(title)
        }
        let dark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let key = "\(title)|\(dark)"
        if painted != key || button.image == nil {
            painted = key
            button.image = ToolbarIconInk.symbol(named: "sidebar.leading", enabled: true, dark: dark)
        }
        button.contentTintColor = .labelColor
    }
}

/// What a request for the game window should do. Command-N deals only while that window is open.
enum GameWindowPolicy {
    static let quitsWhenLastWindowCloses = false

    enum Request: Equatable {
        case commandN
        case dock
        case showGame
    }

    enum Action: Equatable {
        case newDeal
        case reopen
        /// The system already shows the visible window. Do not open a second one.
        case none
    }

    static func action(for request: Request, gameWindowVisible: Bool) -> Action {
        switch request {
        case .commandN:
            return gameWindowVisible ? .newDeal : .reopen
        case .dock:
            return gameWindowVisible ? .none : .reopen
        case .showGame:
            return .reopen
        }
    }
}

/// Command-N deals while the game window is on screen. With the window closed, it brings that game back.
@MainActor
enum GameWindowActions {
    static func newDealOrShow(model: AppModel) {
        switch GameWindowPolicy.action(for: .commandN, gameWindowVisible: GameWindows.hasVisibleGameWindow) {
        case .newDeal:
            model.newDeal()
        case .reopen:
            GameWindows.reopen()
        case .none:
            break
        }
    }
}

/// Brings the same game window back after Command-W. The model is the app's singleton,
/// so the deal, the undo stack, and the elapsed time are still there.
@MainActor
enum GameWindows {
    static let sceneID = "game"
    static let identifier = "game"
    private static var opener: (() -> Void)?
    private static var monitor: Any?

    static func register(open: @escaping () -> Void) {
        opener = open
    }

    static func claim(_ window: NSWindow) {
        window.identifier = NSUserInterfaceItemIdentifier(identifier)
        window.isReleasedWhenClosed = false
    }

    static var hasVisibleGameWindow: Bool {
        NSApp.windows.contains { isGame($0) && $0.isVisible }
    }

    static func reopen() {
        // A window cannot become key until the app is active. Activate first.
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { isGame($0) && $0.contentView != nil }) {
            window.makeKeyAndOrderFront(nil)
            return
        }
        opener?()
    }

    /// Command-N deals while a window is open. With none, it reopens instead of beeping.
    /// Command-Shift-0 is Show Game and reopens even when the menu cannot take the key.
    static func installKeyMonitor() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let key = event.charactersIgnoringModifiers?.lowercased()
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard !hasVisibleGameWindow else { return false }
                if flags == .command, key == "n" {
                    reopen()
                    return true
                }
                if flags == [.command, .shift], key == "0" {
                    reopen()
                    return true
                }
                return false
            }
            return handled ? nil : event
        }
    }

    private static func isGame(_ window: NSWindow) -> Bool {
        window.identifier?.rawValue == identifier && window.canBecomeKey
    }
}
