import AppKit
import SwiftUI

/// Fills the table canvas. Mouse events are converted through this view, whose origin is the
/// same point the cards are laid out from. Hit testing returns nil so a button drawn above
/// the table, such as the win banner, still receives the click.
final class TableCanvasAnchor: NSView {
    weak var model: AppModel?
    private var reportQueued = false

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            TablePointerRouter.detach(self)
        } else {
            TablePointerRouter.attach(self)
            scheduleReport()
        }
    }

    override func layout() {
        super.layout()
        scheduleReport()
    }

    /// The visible part of the canvas. Scroll position is included, so a card's canvas rect
    /// minus this origin is where that card sits in the window.
    func visibleRectInCanvas() -> CGRect {
        guard let clip = enclosingScrollView?.contentView else { return bounds }
        // A sidebar inset can put the clip origin left of the canvas. The visible table is
        // the part that actually meets the cards, so the floating stats use that corner.
        let visible = convert(clip.bounds, from: clip).intersection(bounds)
        guard visible.width > 40, visible.height > 40 else { return bounds }
        return visible
    }

    private func scheduleReport() {
        guard window != nil, !reportQueued else { return }
        reportQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.reportQueued = false
            guard self.window != nil else { return }
            self.model?.noteVisibleTable(self.visibleRectInCanvas())
        }
    }
}

struct TableCanvasAnchorBox: NSViewRepresentable {
    var model: AppModel

    func makeNSView(context: Context) -> TableCanvasAnchor {
        let view = TableCanvasAnchor()
        view.identifier = NSUserInterfaceItemIdentifier("table.canvas")
        view.model = model
        return view
    }

    func updateNSView(_ view: TableCanvasAnchor, context: Context) {
        view.model = model
        view.identifier = NSUserInterfaceItemIdentifier("table.canvas")
    }
}

/// Turns window mouse events into canvas points. A local monitor runs before the SwiftUI
/// gesture, which reads the scrolled column and lands one slot to the right.
@MainActor
enum TablePointerRouter {
    private final class Box {
        weak var anchor: TableCanvasAnchor?
        init(_ anchor: TableCanvasAnchor) { self.anchor = anchor }
    }

    private static var monitor: Any?
    private static var anchors: [ObjectIdentifier: Box] = [:]
    private static weak var tracking: TableCanvasAnchor?

    static func attach(_ anchor: TableCanvasAnchor) {
        anchors[ObjectIdentifier(anchor)] = Box(anchor)
        install()
    }

    static func detach(_ anchor: TableCanvasAnchor) {
        anchors.removeValue(forKey: ObjectIdentifier(anchor))
        if tracking === anchor { tracking = nil }
    }

    private static func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { event in
            let drop = MainActor.assumeIsolated {
                consumes(event)
            }
            return drop ? nil : event
        }
    }

    /// True when this press belongs to the table and SwiftUI must not see it.
    static func consumes(_ event: NSEvent) -> Bool {
        handle(event) == nil
    }

    static func handle(_ event: NSEvent) -> NSEvent? {
        switch event.type {
        case .leftMouseDown:
            guard let anchor = anchor(containing: event), let model = anchor.model else { return event }
            if passesToControl(event) { return event }
            SidebarSearchFocus.resignIfClickLeavesText(event)
            let point = anchor.convert(event.locationInWindow, from: nil)
            tracking = anchor
            model.pointerDown(at: point, clickCount: event.clickCount)
            return nil
        case .leftMouseDragged:
            guard let anchor = tracking, let model = anchor.model else { return event }
            model.pointerDragged(to: anchor.convert(event.locationInWindow, from: nil))
            return nil
        case .leftMouseUp:
            guard let anchor = tracking, let model = anchor.model else { return event }
            tracking = nil
            model.pointerUp(at: anchor.convert(event.locationInWindow, from: nil))
            return nil
        default:
            return event
        }
    }

    private static func anchor(containing event: NSEvent) -> TableCanvasAnchor? {
        prune()
        guard let window = event.window else { return nil }
        for box in anchors.values {
            guard let anchor = box.anchor, anchor.window === window else { continue }
            let point = anchor.convert(event.locationInWindow, from: nil)
            if anchor.bounds.contains(point) { return anchor }
        }
        return nil
    }

    /// A button or a text field drawn over the table keeps the click. Scrollbars do too.
    private static func passesToControl(_ event: NSEvent) -> Bool {
        // Review 25d: the floating sidebar button sits on the theme frame, above the content
        // view, so a hit test that starts at the content view never finds it. With the sidebar
        // hidden the button drops below the traffic lights into the table canvas, and this
        // router swallowed the click. A press on that button belongs to the button.
        if let window = event.window, let button = SidebarFloatingButton.installed(in: window),
           button.isHidden == false, let superview = button.superview {
            let inSuperview = superview.convert(event.locationInWindow, from: nil)
            if button.frame.contains(inSuperview) { return true }
        }
        var view = SidebarSearchFocus.hitView(for: event)
        while let current = view {
            if current is NSScroller { return true }
            if current is NSButton || current is NSPopUpButton || current is NSSegmentedControl || current is NSSlider {
                return true
            }
            if let field = current as? NSTextField, field.isEditable { return true }
            view = current.superview
        }
        return false
    }

    private static func prune() {
        anchors = anchors.filter { $0.value.anchor != nil }
    }
}
