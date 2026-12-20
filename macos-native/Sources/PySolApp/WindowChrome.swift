import AppKit
import ObjectiveC
import QuartzCore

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
    /// Then drops the pale fill over the table while the sidebar is open. A closed sidebar keeps
    /// that fill: it is the traffic-light strip, and the felt starts beneath it.
    @MainActor
    static func align(window: NSWindow) {
        if aligning { return }
        aligning = true
        defer { aligning = false }
        guard let root = window.contentView?.superview else { return }
        let edge = sidebarEdge(columns: splitColumns(in: root))
        if let edge {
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
        TableTitlebarBand.apply(in: root, splitEdge: edge)
    }

    /// True when an open sidebar has no opaque titlebar fill left across the table.
    /// A closed sidebar still has that strip, so this is false.
    @MainActor
    static func tableBandIsClear(window: NSWindow) -> Bool {
        guard let root = window.contentView?.superview else { return false }
        let splitEdge = sidebarEdge(columns: splitColumns(in: root))
        var fillFrames: [(minX: CGFloat, width: CGFloat)] = []
        walk(root) { view in
            guard TableTitlebarBand.isFill(String(describing: type(of: view))) else { return }
            let frame = view.convert(view.bounds, to: nil)
            fillFrames.append((frame.minX, frame.width))
        }
        guard let edge = splitEdge ?? TableTitlebarBand.edge(fills: fillFrames) else { return false }
        var saw = false
        var clear = true
        walk(root) { view in
            let name = String(describing: type(of: view))
            let frame = view.convert(view.bounds, to: nil)
            let coversTable = frame.width > 20 && frame.height > 8 && frame.maxX > edge + 8
            guard coversTable else { return }
            guard TableTitlebarBand.isFill(name) || TableTitlebarBand.isDecoration(name) else { return }
            saw = true
            if !TableTitlebarBand.fillIsClear(view, edge: edge, windowFrame: frame) {
                clear = false
            }
        }
        return saw && clear
    }

    /// Class names and frames of the titlebar views. The band test prints this when the strip is wrong.
    @MainActor
    static func titlebarDump(window: NSWindow) -> String {
        guard let root = window.contentView?.superview else { return "no theme" }
        var lines: [String] = []
        walk(root) { view in
            let name = String(describing: type(of: view))
            guard name.localizedCaseInsensitiveContains("titlebar") || name.localizedCaseInsensitiveContains("Titlebar") else { return }
            let frame = view.convert(view.bounds, to: nil)
            let maskWidth = (view.layer?.mask as? CAShapeLayer)?.path.map { Int($0.boundingBox.width) } ?? -1
            lines.append("\(name) x=\(Int(frame.minX)) w=\(Int(frame.width)) h=\(Int(frame.height)) hidden=\(view.isHidden) mask=\(maskWidth)")
        }
        return lines.joined(separator: " | ")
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

/// The removed toolbar leaves a pale titlebar fill over the table while the sidebar is open.
/// That fill stays only while the sidebar is closed, where it is the traffic-light strip.
@MainActor
enum TableTitlebarBand {
    private static var touchedKey: UInt8 = 0

    nonisolated static func showsStrip(sidebarOpen: Bool) -> Bool { !sidebarOpen }

    nonisolated static func isFill(_ name: String) -> Bool {
        name == "NSTitlebarBackgroundView"
    }

    /// The unified titlebar draws this across the whole window, on top of the column fills.
    nonisolated static func isDecoration(_ name: String) -> Bool {
        name == "_NSTitlebarDecorationView"
    }

    /// Two column fills mean the sidebar is open. The edge is where the table's fill starts.
    /// A closed sidebar has one full-width fill and no edge.
    nonisolated static func edge(fills: [(minX: CGFloat, width: CGFloat)]) -> CGFloat? {
        let wide = fills.filter { $0.width > 40 }
        guard wide.contains(where: { $0.minX < 2 }) else { return nil }
        return wide.filter { $0.minX > 20 }.min(by: { $0.minX < $1.minX })?.minX
    }

    nonisolated static func isLine(_ name: String) -> Bool {
        name == "NSTitlebarSeparatorView"
            || name == "NSTitlebarContainerBlockingView"
            || name == "_NSTitlebarSeparatorView"
    }

    /// A fill that starts at the window edge and runs across the table is cropped to the sidebar,
    /// so the traffic lights keep their backing. A fill that is only over the table is hidden.
    nonisolated static func cropsToSidebar(minX: CGFloat, width: CGFloat, edge: CGFloat?) -> Bool {
        guard let edge, width > 8 else { return false }
        return minX < 2 && minX + width > edge + 16
    }

    nonisolated static func hidesFill(minX: CGFloat, width: CGFloat, edge: CGFloat?) -> Bool {
        guard let edge, width > 0.5 else { return false }
        if cropsToSidebar(minX: minX, width: width, edge: edge) { return false }
        return minX + width > edge + 0.5
    }

    /// A seam or separator over the table. A wide view is left alone so a parent of the traffic lights is not hidden.
    nonisolated static func hidesLine(minX: CGFloat, width: CGFloat, edge: CGFloat?) -> Bool {
        hidesFill(minX: minX, width: width, edge: edge) && width < 20
    }

    @MainActor
    static func fillIsClear(_ view: NSView, edge: CGFloat, windowFrame: NSRect) -> Bool {
        if view.isHidden || view.alphaValue < 0.05 { return true }
        guard let shape = view.layer?.mask as? CAShapeLayer, let path = shape.path else { return false }
        let localEdge = view.convert(NSPoint(x: edge, y: windowFrame.midY), from: nil).x
        return path.boundingBox.maxX <= localEdge + 1
    }

    @MainActor
    static func apply(in root: NSView, splitEdge: CGFloat?) {
        var fillFrames: [(minX: CGFloat, width: CGFloat)] = []
        walk(root) { view in
            guard isFill(String(describing: type(of: view))) else { return }
            let frame = view.convert(view.bounds, to: nil)
            fillFrames.append((frame.minX, frame.width))
        }
        let edge = splitEdge ?? edge(fills: fillFrames)
        walk(root) { view in
            let name = String(describing: type(of: view))
            let frame = view.convert(view.bounds, to: nil)
            if (isFill(name) || isDecoration(name)), cropsToSidebar(minX: frame.minX, width: frame.width, edge: edge), let edge {
                mark(view)
                view.isHidden = false
                view.alphaValue = 1
                maskToSidebar(view, edge: edge, windowFrame: frame)
            } else if isFill(name) && hidesFill(minX: frame.minX, width: frame.width, edge: edge)
                || isLine(name) && hidesLine(minX: frame.minX, width: frame.width, edge: edge) {
                mark(view)
                view.layer?.mask = nil
                view.isHidden = true
                view.alphaValue = 0
            } else if wasTouched(view) {
                clear(view)
            }
        }
    }

    @MainActor
    private static func maskToSidebar(_ view: NSView, edge: CGFloat, windowFrame: NSRect) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let localEdge = view.convert(NSPoint(x: edge, y: windowFrame.midY), from: nil).x
        let width = max(0, localEdge - view.bounds.minX)
        let mask = CAShapeLayer()
        mask.frame = view.bounds
        mask.path = CGPath(
            rect: CGRect(x: view.bounds.minX, y: view.bounds.minY, width: width, height: view.bounds.height),
            transform: nil
        )
        layer.mask = mask
    }

    @MainActor
    private static func mark(_ view: NSView) {
        objc_setAssociatedObject(view, &touchedKey, true, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    @MainActor
    private static func wasTouched(_ view: NSView) -> Bool {
        objc_getAssociatedObject(view, &touchedKey) as? Bool == true
    }

    @MainActor
    private static func clear(_ view: NSView) {
        view.layer?.mask = nil
        view.isHidden = false
        view.alphaValue = 1
        objc_setAssociatedObject(view, &touchedKey, false, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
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
    /// Hit target beside the traffic lights. The glyph is drawn inside it, not scaled by the button cell.
    static let buttonSize = NSSize(width: 32, height: 24)
    /// Visible symbol after the system image's padding is cropped. Traffic lights are about 14 points.
    static let glyphBox = NSSize(width: 17, height: 15)

    /// `sidebar.leading` keeps its strokes in a corner of a much larger image. Crop to the ink, then
    /// scale that ink into `glyphBox`, so the button matches the traffic lights instead of looking like a dot.
    static func preparedGlyph(dark: Bool) -> NSImage {
        let source = ToolbarIconInk.symbol(
            named: "sidebar.leading",
            pointSize: 26,
            weight: .semibold,
            enabled: true,
            dark: dark
        )
        let trimmed = trimmedInk(source)
        return scaled(trimmed, toFit: glyphBox)
    }

    private static func trimmedInk(_ image: NSImage) -> NSImage {
        let scale: CGFloat = 2
        let pixelsWide = max(1, Int((image.size.width * scale).rounded(.up)))
        let pixelsHigh = max(1, Int((image.size.height * scale).rounded(.up)))
        guard image.size.width > 0.5, image.size.height > 0.5,
              let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pixelsWide,
                pixelsHigh: pixelsHigh,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
              ) else { return image }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        var minX = pixelsWide
        var minY = pixelsHigh
        var maxX = -1
        var maxY = -1
        for y in 0..<pixelsHigh {
            for x in 0..<pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.2 else { continue }
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY,
              let cropped = rep.cgImage?.cropping(to: CGRect(
                x: minX,
                y: minY,
                width: maxX - minX + 1,
                height: maxY - minY + 1
              )) else { return image }
        let result = NSImage(cgImage: cropped, size: NSSize(
            width: CGFloat(cropped.width) / scale,
            height: CGFloat(cropped.height) / scale
        ))
        result.isTemplate = false
        return result
    }

    private static func scaled(_ image: NSImage, toFit box: NSSize) -> NSImage {
        guard image.size.width > 0.5, image.size.height > 0.5, box.width > 0.5, box.height > 0.5 else { return image }
        let factor = min(box.width / image.size.width, box.height / image.size.height)
        let size = NSSize(width: image.size.width * factor, height: image.size.height * factor)
        let result = NSImage(size: size, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        result.isTemplate = false
        return result
    }

    static func sync(window: NSWindow, model: AppModel) {
        if syncing { return }
        syncing = true
        defer { syncing = false }
        if window.toolbar?.isVisible == true {
            window.toolbar?.isVisible = false
        }
        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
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
        let button = SidebarToggleButton(frame: NSRect(origin: .zero, size: buttonSize))
        button.identifier = NSUserInterfaceItemIdentifier(identifier)
        button.translatesAutoresizingMaskIntoConstraints = true
        let host = SidebarToggleHost()
        button.target = host
        button.action = #selector(SidebarToggleHost.toggle(_:))
        objc_setAssociatedObject(button, &hostKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        theme.addSubview(button)
        return button
    }
}

/// The sidebar symbol is drawn by a plain view. An `NSButton` cell scales the same image down to a dot
/// and never calls `draw(_:)`, because the button updates its layer from that cell.
private final class SidebarToggleButton: NSButton {
    let glyphView = SidebarGlyphView(frame: NSRect(origin: .zero, size: SidebarTitlebarButton.buttonSize))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let cell = SilentButtonCell(textCell: "")
        cell.isBordered = false
        cell.imagePosition = .imageOnly
        cell.setButtonType(.momentaryChange)
        self.cell = cell
        isBordered = false
        image = nil
        imagePosition = .noImage
        glyphView.autoresizingMask = [.width, .height]
        glyphView.frame = bounds
        addSubview(glyphView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarToggleButton is created in code")
    }

    override var wantsUpdateLayer: Bool { false }

    var glyph: NSImage? {
        get { glyphView.image }
        set {
            image = nil
            glyphView.image = newValue
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isHighlighted else { return }
        NSColor.labelColor.withAlphaComponent(0.14).setFill()
        let plate = bounds.insetBy(dx: 2, dy: 3)
        NSBezierPath(roundedRect: plate, xRadius: 5, yRadius: 5).fill()
    }
}

/// Draws nothing, so the button cell cannot paint a second, smaller copy of the symbol.
private final class SilentButtonCell: NSButtonCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {}
    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {}
    override func drawImage(_ image: NSImage, withFrame frame: NSRect, in controlView: NSView) {}
    override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {}
}

/// Centers the sidebar symbol at the size it was rendered. Clicks pass through to the button.
private final class SidebarGlyphView: NSView {
    var image: NSImage? {
        didSet { needsDisplay = true }
    }

    override var isOpaque: Bool { false }
    override var wantsUpdateLayer: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, image.size.width > 0.5, image.size.height > 0.5 else { return }
        let size = image.size
        let rect = NSRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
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
        guard let toggle = button as? SidebarToggleButton else { return }
        if painted != key || toggle.glyph == nil {
            painted = key
            toggle.glyph = SidebarTitlebarButton.preparedGlyph(dark: dark)
        }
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
