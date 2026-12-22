import AppKit
import SwiftUI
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

/// Content continues under the title bar, and the title bar draws neither a fill nor a separator.
/// The traffic lights and the sidebar accessory stay. In fullscreen the same style is applied
/// to the strip window that carries those controls when the menu bar is revealed.
@MainActor
enum TitlebarChrome {
    static func apply(to window: NSWindow) {
        if window.titlebarAppearsTransparent == false {
            window.titlebarAppearsTransparent = true
        }
        if window.titlebarSeparatorStyle != .none {
            window.titlebarSeparatorStyle = .none
        }
    }
}

/// One sidebar button, held in a left titlebar accessory. AppKit places that accessory
/// immediately to the right of the traffic lights, and in fullscreen it moves with those
/// lights into the strip that comes down with the menu bar. The window toolbar stays hidden.
/// A hidden toolbar does not hide this accessory: the button stays in the title bar, and in
/// fullscreen it hides and shows with the traffic-light strip.
@MainActor
enum SidebarTitlebarButton {
    private static var hostKey: UInt8 = 0
    private static var accessoryKey: UInt8 = 0
    private static var syncing = false
    private static var cachedDraw: SymbolDraw?
    static let identifier = "sidebar.toggle"
    static let symbolName = "sidebar.leading"
    /// Round button beside the traffic lights, the size of the floating button used when the
    /// sidebar is hidden. The glyph is drawn inside it, not scaled by the button cell.
    nonisolated static let buttonSize = NSSize(width: 28, height: 28)
    /// Visible symbol after the system image's padding is ignored. Traffic lights are about 14 points.
    static let glyphBox = NSSize(width: 17, height: 15)
    /// Left accessory: AppKit places it beside the close, miniaturize, and zoom buttons.
    nonisolated static let accessoryLayout = NSLayoutConstraint.Attribute.left

    /// The game window itself does not carry the sidebar button. In fullscreen the button
    /// lives in the traffic-light strip, which is a separate window.
    nonisolated static func placesControlOnGameWindow(fullscreen: Bool) -> Bool {
        _ = fullscreen
        return false
    }

    /// Where the vector symbol sits. `sidebar.leading` keeps its strokes in a corner of a much
    /// larger typographic image. The point size is chosen so that ink fills `glyphBox`, and the
    /// image is the system symbol itself, not a cropped bitmap.
    struct SymbolDraw: Equatable {
        var pointSize: CGFloat
        var imageSize: NSSize
        /// Ink bounds in the image's point coordinates, origin at the bottom left.
        var ink: CGRect
    }

    static func symbol(pointSize: CGFloat) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
            ?? NSImage(size: NSSize(width: pointSize, height: pointSize))
        image.isTemplate = true
        return image
    }

    static func symbolDraw() -> SymbolDraw {
        if let cachedDraw { return cachedDraw }
        let referenceSize: CGFloat = 64
        let reference = symbol(pointSize: referenceSize)
        let referenceInk = inkBounds(of: reference)
        let factor = min(glyphBox.width / max(referenceInk.width, 0.5), glyphBox.height / max(referenceInk.height, 0.5))
        let pointSize = referenceSize * factor
        let fitted = symbol(pointSize: pointSize)
        let draw = SymbolDraw(
            pointSize: pointSize,
            imageSize: fitted.size,
            ink: inkBounds(of: fitted)
        )
        cachedDraw = draw
        return draw
    }

    /// Draws the system symbol into the current context. The image is a vector symbol, so the
    /// context's backing scale is what rasterizes it.
    static func drawSymbol(in bounds: NSRect) {
        let placement = symbolDraw()
        let image = symbol(pointSize: placement.pointSize)
        let origin = CGPoint(
            x: bounds.midX - placement.ink.midX,
            y: bounds.midY - placement.ink.midY
        )
        image.isTemplate = true
        NSColor.labelColor.set()
        image.draw(
            in: NSRect(origin: origin, size: image.size),
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: false,
            hints: nil
        )
    }

    /// Tight bounds of the symbol's opaque pixels, in the image's point space (origin bottom-left).
    /// Used only to place the vector. The pixels themselves are not what the button shows.
    private static func inkBounds(of image: NSImage) -> CGRect {
        let scale: CGFloat = 4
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
              ) else {
            return CGRect(origin: .zero, size: image.size)
        }
        // The rep's default size is its pixel size. Drawing the image into its point size
        // then only covers a corner, and the ink rect is not in image coordinates.
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.isTemplate = true
        NSColor.black.set()
        image.draw(
            in: NSRect(origin: .zero, size: image.size),
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: false,
            hints: nil
        )
        NSGraphicsContext.restoreGraphicsState()
        var minX = pixelsWide
        var minY = pixelsHigh
        var maxX = -1
        var maxY = -1
        for y in 0..<pixelsHigh {
            for x in 0..<pixelsWide {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.2 else { continue }
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY else {
            return CGRect(origin: .zero, size: image.size)
        }
        return CGRect(
            x: CGFloat(minX) / scale,
            y: CGFloat(minY) / scale,
            width: CGFloat(maxX - minX + 1) / scale,
            height: CGFloat(maxY - minY + 1) / scale
        )
    }

    /// Review 25g: the sidebar button is the system toggle that NavigationSplitView places in the
    /// window toolbar, beside the traffic lights. The toolbar stays visible, and neither the old
    /// titlebar accessory nor the floating button on the table is installed. The title bar keeps
    /// the system look, so the toggle sits in the same glass bar the system draws for it.
    static func sync(window: NSWindow, model: AppModel) {
        if window.toolbar == nil {
            return
        }
        if window.toolbar?.isVisible == false {
            window.toolbar?.isVisible = true
        }
        // Custom buttons from an earlier launch of this window are not part of the official design.
        if let accessory = installedAccessory(on: window),
           let index = window.titlebarAccessoryViewControllers.firstIndex(where: { $0 === accessory }) {
            window.removeTitlebarAccessoryViewController(at: index)
        }
        if let floating = SidebarFloatingButton.installed(in: window), floating.isHidden == false {
            floating.isHidden = true
        }
        FullscreenSidebarTitlebar.sync(window: window)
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

    private static func refreshLabel(window: NSWindow, model: AppModel) {
        guard let accessory = installedAccessory(on: window),
              let button = button(in: accessory.view) else { return }
        let host = objc_getAssociatedObject(button, &hostKey) as? SidebarToggleHost
        host?.model = model
        host?.gameWindow = window
        host?.sync(button)
    }

    /// The sidebar button, whether it is in the windowed title bar or in the fullscreen strip.
    static func installedButton(in window: NSWindow) -> NSButton? {
        if let accessory = installedAccessory(on: window), let button = button(in: accessory.view) {
            return button
        }
        for controller in window.titlebarAccessoryViewControllers {
            if let button = button(in: controller.view) {
                return button
            }
        }
        return nil
    }

    private static func installedAccessory(on window: NSWindow) -> NSTitlebarAccessoryViewController? {
        objc_getAssociatedObject(window, &accessoryKey) as? NSTitlebarAccessoryViewController
    }

    private static func installAccessory(on window: NSWindow) -> NSTitlebarAccessoryViewController {
        let button = SidebarToggleButton(frame: NSRect(origin: .zero, size: buttonSize))
        button.identifier = NSUserInterfaceItemIdentifier(identifier)
        button.translatesAutoresizingMaskIntoConstraints = true
        let host = SidebarToggleHost()
        host.gameWindow = window
        button.target = host
        button.action = #selector(SidebarToggleHost.toggle(_:))
        objc_setAssociatedObject(button, &hostKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

        let accessory = SidebarAccessoryController(button: button)
        accessory.layoutAttribute = accessoryLayout
        objc_setAssociatedObject(window, &accessoryKey, accessory, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        window.addTitlebarAccessoryViewController(accessory)
        return accessory
    }

    /// Phase 13 parked the button on the theme frame. Drop that leftover if a reused window still has it.
    private static func removeGameWindowButton(_ window: NSWindow) {
        guard let theme = window.contentView?.superview else { return }
        for subview in theme.subviews {
            guard let button = subview as? NSButton, button.identifier?.rawValue == identifier else { continue }
            button.removeFromSuperview()
        }
    }

    private static func button(in view: NSView) -> NSButton? {
        if let button = view as? NSButton, button.identifier?.rawValue == identifier {
            return button
        }
        for subview in view.subviews {
            if let button = button(in: subview) {
                return button
            }
        }
        return nil
    }
}

/// Left titlebar accessory. The width is the button. AppKit sets the height to the title bar
/// and moves the view beside the traffic lights, including into the fullscreen strip.
@MainActor
private final class SidebarAccessoryController: NSTitlebarAccessoryViewController {
    private let button: SidebarToggleButton

    init(button: SidebarToggleButton) {
        self.button = button
        super.init(nibName: nil, bundle: nil)
        layoutAttribute = SidebarTitlebarButton.accessoryLayout
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarAccessoryController is created in code")
    }

    override func loadView() {
        let container = SidebarAccessoryView(frame: NSRect(origin: .zero, size: NSSize(width: SidebarTitlebarButton.buttonSize.width, height: 32)))
        container.identifier = NSUserInterfaceItemIdentifier(SidebarTitlebarButton.identifier)
        container.button = button
        button.frame = NSRect(origin: .zero, size: SidebarTitlebarButton.buttonSize)
        container.addSubview(button)
        view = container
    }
}

/// Puts the top of the sidebar button on the top of the traffic lights, so the larger round
/// button grows downward and the title-bar band does not have to grow to fit it. In fullscreen
/// the accessory lives in the traffic-light strip, and the same alignment is used there.
private final class SidebarAccessoryView: NSView {
    weak var button: NSButton?

    override func layout() {
        super.layout()
        centerButton()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        centerButton()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        centerButton()
    }

    /// The round button grows below the 28 point accessory. Let it draw past the accessory and
    /// its containers, up to the window that holds the title bar (the fullscreen strip there).
    private func allowDrawingBelow() {
        var view: NSView? = self
        while let current = view, String(describing: type(of: current)) != "NSThemeFrame" {
            if current.clipsToBounds { current.clipsToBounds = false }
            view = current.superview
        }
        if let root = window?.contentView?.superview, root.clipsToBounds { root.clipsToBounds = false }
    }

    private func centerButton() {
        allowDrawingBelow()
        guard let button else { return }
        var size = SidebarTitlebarButton.buttonSize
        var y = ((bounds.height - size.height) / 2).rounded(.toNearestOrAwayFromZero)
        if let window, let light = window.standardWindowButton(.closeButton) ?? window.standardWindowButton(.zoomButton),
           let lightSuperview = light.superview {
            // Rect conversion, not point conversion: a point ignores a flipped titlebar view.
            let lightInWindow = lightSuperview.convert(light.frame, to: nil)
            let lightTop = lightInWindow.maxY
            let localTop = convert(NSPoint(x: 0, y: lightTop), from: nil).y
            // The fullscreen strip is its own 32 point window, which clips at its edges. A 28 point
            // button hung from the top of the traffic lights reaches about 5 points below that edge,
            // so there the round button shrinks to the room under the top of the traffic lights.
            if window.frame.height < 60 {
                let room = isFlipped ? bounds.height - localTop : localTop
                if room < size.height {
                    let fitted = max(18, (room - 1).rounded(.down))
                    size = NSSize(width: fitted, height: fitted)
                }
            }
            // The plate is drawn 1 point inside the button, so the button sits 1 point higher
            // and the visible circle starts on the top of the traffic lights.
            let lift = SidebarRoundPlate.inset
            y = isFlipped ? localTop - lift : localTop - size.height + lift
            y = y.rounded(.toNearestOrAwayFromZero)
        }
        let next = NSRect(
            x: 0,
            y: y,
            width: size.width,
            height: size.height
        )
        if button.frame.integral != next.integral {
            button.frame = next
        }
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
        refusesFirstResponder = true
        glyphView.autoresizingMask = [.width, .height]
        glyphView.frame = bounds
        // The button cell never calls the button's draw method, so the round plate and its
        // glyph are drawn by the glyph subview, the same view that drew the bare glyph before.
        addSubview(glyphView)
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("SidebarToggleButton is created in code")
    }

    override var wantsUpdateLayer: Bool { false }

    override func draw(_ dirtyRect: NSRect) {}
}

/// The round light plate shared by the sidebar button beside the traffic lights and the
/// floating button shown when the sidebar is hidden, so both look like the same control.
enum SidebarRoundPlate {
    /// Space between the button bounds and the visible circle.
    static let inset: CGFloat = 1

    static func draw(in bounds: NSRect, highlighted: Bool) {
        let plate = bounds.insetBy(dx: inset, dy: inset)
        let path = NSBezierPath(ovalIn: plate)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        (highlighted ? NSColor(white: 0.86, alpha: 1) : NSColor(white: 0.97, alpha: 0.96)).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.12).setStroke()
        path.lineWidth = 0.5
        path.stroke()
    }

    /// Dark ink regardless of the window appearance.
    static func drawGlyph(in bounds: NSRect) {
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            SidebarTitlebarButton.drawSymbol(in: bounds)
        }
    }
}

/// Draws nothing, so the button cell cannot paint a second, smaller copy of the symbol.
private final class SilentButtonCell: NSButtonCell {
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {}
    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {}
    override func drawImage(_ image: NSImage, withFrame frame: NSRect, in controlView: NSView) {}
    override func drawBezel(withFrame frame: NSRect, in controlView: NSView) {}
}

/// Draws the sidebar symbol as a vector system image. Clicks pass through to the button.
private final class SidebarGlyphView: NSView {
    override var isOpaque: Bool { false }
    override var wantsUpdateLayer: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        SidebarRoundPlate.draw(in: bounds, highlighted: (superview as? NSButton)?.isHighlighted ?? false)
        SidebarRoundPlate.drawGlyph(in: bounds)
    }
}

@MainActor
private final class SidebarToggleHost: NSObject {
    weak var model: AppModel?
    /// The game window. In fullscreen the button lives in the traffic-light strip, so `sender.window` is not the game.
    weak var gameWindow: NSWindow?

    @objc func toggle(_ sender: NSButton) {
        guard let model else { return }
        // Follow the split view, not a stale binding. A click that only wrote the
        // binding could hide the sidebar and then fail to open it again.
        let window = gameWindow ?? sender.window
        if let window, let hidden = TableColumnSpan.sidebarIsHidden(in: window) {
            model.noteSidebarHidden(hidden)
        }
        model.toggleSidebar()
        sync(sender)
    }

    func sync(_ button: NSButton) {
        guard let model else { return }
        let title = model.sidebarToggleTitle()
        if button.toolTip != title {
            button.toolTip = title
            button.setAccessibilityLabel(title)
        }
    }
}

/// What a request for the game window should do. Command-N deals only while that window is open.
enum GameWindowPolicy {
    static let quitsWhenLastWindowCloses = false
    /// One game, one window. The tab bar, the tab overview, and opening another game as a tab stay off.
    static let allowsWindowTabbing = false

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
    private static var tabbingObserver: NSObjectProtocol?
    private static var menuObserver: NSObjectProtocol?
    /// Windows this app claimed as the game window. SwiftUI can rename a window's identifier
    /// (for example "game-AppWindow-1"), so the claim itself is remembered too.
    private static let claimedWindows = NSHashTable<NSWindow>.weakObjects()

    static let tabActions: [Selector] = [
        #selector(NSWindow.toggleTabBar(_:)),
        #selector(NSWindow.toggleTabOverview(_:)),
        #selector(NSWindow.mergeAllWindows(_:)),
        #selector(NSWindow.moveTabToNewWindow(_:)),
        #selector(NSWindow.selectNextTab(_:)),
        #selector(NSWindow.selectPreviousTab(_:))
    ]

    static func register(open: @escaping () -> Void) {
        opener = open
    }

    /// Turns off automatic tabbing for the process. Call this before the first window is shown,
    /// or the View menu keeps Show Tab Bar and the tab overview.
    static func disallowTabbing() {
        NSWindow.allowsAutomaticWindowTabbing = GameWindowPolicy.allowsWindowTabbing
        guard tabbingObserver == nil else { return }
        tabbingObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated {
                guard window.level == .normal, window.styleMask.contains(.titled) else { return }
                applyTabbing(window)
            }
        }
        guard menuObserver == nil else { return }
        menuObserver = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { note in
            nonisolated(unsafe) let menu = note.object as? NSMenu
            MainActor.assumeIsolated {
                guard let menu else { return }
                removeTabCommands(from: menu)
            }
        }
    }

    static func applyTabbing(_ window: NSWindow) {
        if window.tabbingMode != .disallowed {
            window.tabbingMode = .disallowed
        }
    }

    /// Drops Show Tab Bar, Show All Tabs, and the other tab commands. AppKit inserts them by
    /// selector, so this does not depend on the menu language.
    static func removeTabCommands(from menu: NSMenu) {
        for item in menu.items.reversed() {
            if let action = item.action, tabActions.contains(action) {
                menu.removeItem(item)
            } else if let submenu = item.submenu {
                removeTabCommands(from: submenu)
            }
        }
    }

    static func claim(_ window: NSWindow) {
        window.identifier = NSUserInterfaceItemIdentifier(identifier)
        claimedWindows.add(window)
        window.isReleasedWhenClosed = false
        disallowTabbing()
        applyTabbing(window)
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

    /// "game", or the scene id with a suffix SwiftUI adds, such as "game-AppWindow-1".
    static func isGameIdentifier(_ raw: String?) -> Bool {
        guard let raw else { return false }
        return raw == identifier || raw.hasPrefix(identifier + "-")
    }

    static func isGame(_ window: NSWindow) -> Bool {
        guard window.canBecomeKey else { return false }
        if claimedWindows.contains(window) { return true }
        if isGameIdentifier(window.identifier?.rawValue) { return true }
        // Last resort: the window that hosts the table.
        guard let content = window.contentView else { return false }
        return hostsTable(content)
    }

    private static func hostsTable(_ view: NSView) -> Bool {
        if view.identifier?.rawValue == "table.canvas" { return true }
        return view.subviews.contains { hostsTable($0) }
    }
}


/// Review 25: while the sidebar is hidden in a window, the sidebar button beside the traffic
/// lights is a bare dark glyph that almost disappears on the dark red felt. In that state the
/// accessory glyph steps aside and a floating round button, with its own light plate, takes the
/// same spot in the top band, above the first row of cards. With the sidebar open, and in
/// fullscreen, the titlebar accessory button stays exactly as before.
@MainActor
enum SidebarFloatingButton {
    static let identifier = "sidebar.floating"
    /// Review 25d: the large sidebar buttons are 28 pt tall. The round glass button is 32 pt so
    /// the circle reads as the same size family. The drawing is scaled to this frame.
    static let diameter: CGFloat = 32
    static let gapAfterTrafficLights: CGFloat = 10
    /// Review 25f: spacing between the button and the corner it floats in, the same in a window
    /// and in fullscreen, with the sidebar open or hidden. This is the spacing the windowed
    /// button already had with the sidebar open (11 points from the top and from the table edge).
    static let cornerSpacing: CGFloat = 11
    private static var key: UInt8 = 0
    private static var hostKey: UInt8 = 0

    /// In a window the round button on the theme frame is the sidebar button in both sidebar
    /// states. The titlebar accessory is only 28 points tall and clips anything below that, so a
    /// 28 point round button top-aligned with the traffic lights lost its bottom there.
    /// In fullscreen the accessory travels into the traffic-light strip and stays the button.
    /// Review 25c: the floating button on the table is the only sidebar button, in a window
    /// and in fullscreen, with the sidebar open or hidden.
    nonisolated static func wantsFloating(sidebarHidden: Bool, fullscreen: Bool) -> Bool {
        _ = sidebarHidden
        _ = fullscreen
        // Review 25c, 20:23: the sidebar button comes back as a Liquid Glass button on the table.
        return true
    }

    static func installed(in window: NSWindow) -> NSButton? {
        objc_getAssociatedObject(window, &key) as? NSButton
    }

    static func update(window: NSWindow, model: AppModel, accessoryButton: NSButton) {
        let fullscreen = window.styleMask.contains(.fullScreen)
        let show = wantsFloating(sidebarHidden: model.sidebarIsHidden, fullscreen: fullscreen)
        guard let theme = window.contentView?.superview else { return }
        guard show else {
            if let floating = installed(in: window), floating.isHidden == false {
                floating.isHidden = true
            }
            return
        }
        let floating = installed(in: window) ?? install(on: window, theme: theme)
        if floating.superview !== theme {
            floating.removeFromSuperview()
            theme.addSubview(floating, positioned: .above, relativeTo: nil)
        }
        let host = objc_getAssociatedObject(floating, &hostKey) as? SidebarToggleHost
        host?.model = model
        host?.gameWindow = window
        if let host {
            host.sync(floating)
        }
        if let frame = placement(window: window, theme: theme, model: model), floating.frame != frame {
            floating.frame = frame
        }
        if let glass = floating as? FloatingSidebarToggleButton {
            glass.fitDrawing(to: floating.frame.width)
        }
        if floating.isHidden {
            floating.isHidden = false
        }
        theme.addSubview(floating, positioned: .above, relativeTo: nil)
        // The accessory button stays in place, enabled and drawn; the opaque floating plate
        // sits over it, so the floating button is the one sidebar button on screen.
        _ = accessoryButton
    }

    /// Left edge of the table in window coordinates: the sidebar's right edge while it is open,
    /// otherwise the window's left edge.
    private static func tableLeft(window: NSWindow, theme: NSView) -> CGFloat {
        var edge: CGFloat?
        func walk(_ view: NSView) {
            if edge != nil { return }
            if let split = view as? NSSplitView, split.isVertical, split.arrangedSubviews.count >= 2 {
                let sidebar = split.arrangedSubviews[0]
                if !sidebar.isHidden, sidebar.frame.width >= 40 {
                    // The detail column's frame starts at the split's left edge on this macOS,
                    // so the table starts where the sidebar column ends.
                    let inWindow = NSRect(x: sidebar.frame.maxX, y: sidebar.frame.minY, width: 0, height: 0)
                    let inWindowConverted = split.convert(inWindow, to: nil)
                    edge = theme.convert(NSPoint(x: inWindowConverted.minX, y: 0), from: nil).x
                } else {
                    edge = 0
                }
                return
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(theme)
        return max(0, edge ?? 0)
    }

    /// Top of the first row of cards or empty slots, in points down from the top of the table.
    private static func firstRowTop(model: AppModel) -> CGFloat? {
        let geometry = model.layout(in: model.tableArea)
        let tops = geometry.cards.map { $0.rect.minY } + geometry.slots.map { $0.rect.minY }
        guard let top = tops.min() else { return nil }
        return top - model.visibleTable.minY
    }

    /// Top-left corner of the table, with the same breathing room above, below, and to the left.
    /// The room below is measured down to the first row, so the button never covers it.
    /// Review 25f: the button keeps the large diameter even when that band is short.
    private static func placement(window: NSWindow, theme: NSView, model: AppModel) -> NSRect? {
        guard let layoutTop = firstRowTop(model: model), layoutTop > 8 else { return nil }
        // Review 25f: the sidebar button keeps the large size in every state, fullscreen included.
        // When the strip above the first row is short, the button keeps its size and a card may
        // pass under it, instead of shrinking below the large sidebar buttons.
        let size = diameter
        // Review 25f: at least 8 points of breathing room, even when the large button is taller
        // than the strip above the first row and overlaps the stock's corner.
        // Review 25f, 21:36: the same spacing from the corner in every state. It does not depend
        // on the room above the first row, so the button is never squeezed toward a corner.
        let pad = cornerSpacing
        let left = tableLeft(window: window, theme: theme)
        let top = theme.isFlipped ? theme.bounds.minY : theme.bounds.maxY
        var y = theme.isFlipped ? top + pad : top - pad - size
        let x = (left + pad).rounded()
        // Sidebar hidden: the traffic lights sit over the table's top-left corner, and in fullscreen
        // their strip comes down over it. Keep the button below that band.
        if let bandBottom = trafficLightBandBottom(window: window, theme: theme) {
            let lightsRight = trafficLightsRight(window: window, theme: theme)
            if x < lightsRight + pad {
                let limit = bandBottom - pad
                if theme.isFlipped {
                    y = max(y, limit)
                } else {
                    y = min(y, limit - size)
                }
            }
        }
        return NSRect(x: x, y: y.rounded(), width: size, height: size)
    }

    /// Bottom of the traffic-light band, in theme coordinates, or nil when nothing covers the corner.
    private static func trafficLightBandBottom(window: NSWindow, theme: NSView) -> CGFloat? {
        let fullscreen = window.styleMask.contains(.fullScreen)
        if fullscreen {
            // The traffic lights live in the fullscreen strip, a separate window about 32 points tall
            // that comes down over the top of the table. Measure from the top of the table itself.
            let strip: CGFloat = 36
            return theme.isFlipped ? strip : theme.bounds.maxY - strip
        }
        guard let close = window.standardWindowButton(.closeButton), let superview = close.superview,
              close.isHidden == false, close.frame.height > 2, close.window === window else { return nil }
        let inWindow = superview.convert(close.frame, to: nil)
        let inTheme = theme.convert(inWindow, from: nil)
        return theme.isFlipped ? inTheme.maxY : inTheme.minY
    }

    private static func trafficLightsRight(window: NSWindow, theme: NSView) -> CGFloat {
        var right: CGFloat = 0
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = window.standardWindowButton(kind), let superview = button.superview else { continue }
            let inTheme = theme.convert(superview.convert(button.frame, to: nil), from: nil)
            right = max(right, inTheme.maxX)
        }
        // In fullscreen the lights can be off screen until the strip is revealed. The strip's lights
        // sit at the left, so reserve the usual width.
        return max(right, 70)
    }

    private static func install(on window: NSWindow, theme: NSView) -> NSButton {
        let button = FloatingSidebarToggleButton(frame: NSRect(x: 0, y: 0, width: diameter, height: diameter))
        button.identifier = NSUserInterfaceItemIdentifier(identifier)
        let host = SidebarToggleHost()
        host.gameWindow = window
        button.target = host
        button.action = #selector(SidebarToggleHost.toggle(_:))
        objc_setAssociatedObject(button, &hostKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        objc_setAssociatedObject(window, &key, button, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        theme.addSubview(button, positioned: .above, relativeTo: nil)
        return button
    }
}

/// Review 25c: the floating sidebar button uses the SwiftUI Liquid Glass button style,
/// `.buttonStyle(.glass)` with a clear tint, as in Apple's Landmarks badges.
/// The AppKit button stays as the host, so the identifier, tooltip, and accessibility label stay.
private final class FloatingSidebarToggleButton: NSButton {
    private var hosting: NSHostingView<SidebarGlassToggleLabel>?
    private let label = SidebarGlassToggleModel()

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
        refusesFirstResponder = true
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityRole(.button)
        let host = NSHostingView(rootView: SidebarGlassToggleLabel(model: label))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        hosting = host
    }

    override func layout() {
        super.layout()
        hosting?.frame = bounds
    }

    /// Scales the SwiftUI glass circle so it fills the current button frame.
    func fitDrawing(to width: CGFloat) {
        let scale = width / SidebarGlassToggleModel.naturalDiameter
        if abs(label.scale - scale) > 0.01 {
            label.scale = scale
        }
    }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// The SwiftUI glass label is only the drawing. Clicks belong to this AppKit button.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, let superview else { return nil }
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }
    override var wantsUpdateLayer: Bool { false }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("FloatingSidebarToggleButton is created in code")
    }

    override func draw(_ dirtyRect: NSRect) {}
}

@MainActor
final class SidebarGlassToggleModel: ObservableObject {
    @Published var pressed = false
    /// Drawn diameter of the large glass circle button, measured on macOS 27.3.
    static let naturalDiameter: CGFloat = 28
    @Published var scale: CGFloat = SidebarFloatingButton.diameter / naturalDiameter
}

/// Draws the glass circle and the sidebar symbol. Clicks go to the AppKit button underneath.
struct SidebarGlassToggleLabel: View {
    @ObservedObject var model: SidebarGlassToggleModel

    var body: some View {
        GlassEffectContainer {
            Button {
                model.pressed.toggle()
            } label: {
                Image(systemName: SidebarTitlebarButton.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.glass)
            .tint(.clear)
            .buttonBorderShape(.circle)
            // Review 25d: large, the control size the sidebar buttons use.
            .controlSize(.large)
        }
        // The glass circle keeps its own size, so scale the drawing to the button frame.
        .scaleEffect(model.scale)
        .allowsHitTesting(false)
    }
}

/// On macOS 26/27, NavigationSplitView's tracking separator leaves a sidebar-width, titlebar-height
/// NSTitlebarBackgroundView inside NSSplitView that paints an opaque white rectangle behind the
/// sidebar's Liquid Glass in fullscreen whenever the toolbar auto-hides. Hide those split-view
/// titlebar background views while in fullscreen and restore them on exit; windowed mode is untouched.
@MainActor
enum FullscreenSidebarTitlebar {
    private static var observersKey: UInt8 = 0
    private static var activeKey: UInt8 = 0

    static func attach(to window: NSWindow) {
        if objc_getAssociatedObject(window, &observersKey) != nil {
            sync(window: window)
            return
        }
        let center = NotificationCenter.default
        let specs: [(Notification.Name, Bool)] = [
            (NSWindow.willEnterFullScreenNotification, true),
            (NSWindow.didEnterFullScreenNotification, true),
            (NSWindow.willExitFullScreenNotification, false),
            (NSWindow.didExitFullScreenNotification, false)
        ]
        let tokens = specs.map { name, hide in
            center.addObserver(forName: name, object: window, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated {
                    guard let window else { return }
                    setActive(hide, on: window)
                    apply(hidden: hide, in: window)
                }
            }
        }
        objc_setAssociatedObject(window, &observersKey, tokens, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        let inFullScreen = window.styleMask.contains(.fullScreen)
        setActive(inFullScreen, on: window)
        if inFullScreen {
            apply(hidden: true, in: window)
        }
    }

    static func sync(window: NSWindow) {
        let hide = isActive(on: window) || window.styleMask.contains(.fullScreen)
        if hide {
            apply(hidden: true, in: window)
        }
    }

    static func apply(hidden: Bool, in window: NSWindow) {
        guard let root = window.contentView else { return }
        walk(root) { view in
            guard String(describing: type(of: view)) == "NSTitlebarBackgroundView" else { return }
            if view.isHidden != hidden {
                view.isHidden = hidden
            }
        }
    }

    private static func setActive(_ active: Bool, on window: NSWindow) {
        objc_setAssociatedObject(window, &activeKey, active ? NSNumber(value: true) : nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private static func isActive(on window: NSWindow) -> Bool {
        (objc_getAssociatedObject(window, &activeKey) as? NSNumber)?.boolValue == true
    }

    private static func walk(_ view: NSView, _ visit: (NSView) -> Void) {
        visit(view)
        for subview in view.subviews {
            walk(subview, visit)
        }
    }
}
