import AppKit
import QuartzCore
import SwiftUI
import PySolEngine

struct TableScreen: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let proposed = proxy.size
                let width = model.tableWidth(proposed: proposed.width)
                let area = CGSize(width: width, height: proposed.height)
                ScrollView([.horizontal, .vertical]) {
                    // Identity follows the ruleset so a switch never diffs the previous game's slots.
                    TableCanvas(model: model, area: area)
                        .id(model.game.metadata.id)
                        .coordinateSpace(name: "table")
                }
                .background {
                    FeltBackground(theme: model.theme, tile: model.tileImage(), scale: model.activeTile?.scale ?? .tile)
                }
                .onChange(of: area, initial: true) { _, newValue in
                    model.updateTableArea(newValue)
                }
                .onChange(of: proposed.width) { _, newValue in
                    model.noteProposedWidth(newValue)
                }
                .background {
                    ColumnSpanProbe(onChange: { model.noteColumnSpan($0) }, onWindow: { model.noteGameWindow($0) })
                }
            }
            Group {
                if let note = model.statusNote {
                    VStack {
                        Text(note)
                            .font(.callout)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.28), in: Capsule())
                            .padding(.top, 8)
                        Spacer()
                    }
                    .transition(.opacity)
                }
            }
            .animation(TableMotion.fade, value: model.statusNote)
            .allowsHitTesting(false)
            Group {
                if model.game.state.won {
                    WinOverlay(model: model)
                        .transition(.opacity)
                }
            }
            .animation(TableMotion.fade, value: model.game.state.won)
        }
        .navigationTitle(model.gameTitle(model.game.metadata))
        .modifier(HiddenToolbarTitle())
        .toolbar { TableToolbar(model: model) }
    }
}

/// The game name is a toolbar item of its own. The system title would sit in the same band
/// as the score labels and draw on top of them.
private struct HiddenToolbarTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbar(removing: .title)
        } else {
            content
        }
    }
}

/// Reads the detail column of the enclosing split view. While the sidebar opens, that
/// column keeps its old width and moves right; the width still inside the window is what
/// the cards need.
private struct ColumnSpanProbe: NSViewRepresentable {
    var onChange: (TableColumnSpan) -> Void
    var onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> ColumnSpanView {
        let view = ColumnSpanView()
        view.onChange = onChange
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: ColumnSpanView, context: Context) {
        nsView.onChange = onChange
        nsView.onWindow = onWindow
        nsView.onWindow(nsView.window)
    }
}

final class ColumnSpanView: NSView {
    var onChange: (TableColumnSpan) -> Void = { _ in }
    var onWindow: (NSWindow?) -> Void = { _ in }
    private var displayLink: CADisplayLink?
    private var last: TableColumnSpan?
    private var pending: TableColumnSpan?
    private var deliverQueued = false

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            stopDisplayLink()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindow(window)
        stopDisplayLink()
        guard let window else { return }
        ToolbarSeam.align(window: window)
        // CADisplayLink's own factory is unavailable on macOS. The window's link follows that display's refresh.
        let link = window.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        sample()
    }

    @objc private func tick(_ link: CADisplayLink) {
        _ = link
        sample()
    }

    /// The sidebar moves on the display refresh. A fixed timer falls between those frames, so the
    /// cards step. Sampling from `layout` re-enters the sidebar list, so the link measures the
    /// column and the next turn applies the newest width. One turn is a single frame, in step with the slide.
    private func sample() {
        if let window { ToolbarSeam.align(window: window) }
        guard let span = TableColumnSpan.measure(from: self) else { return }
        if let last, last.nearlyEquals(span) { return }
        last = span
        pending = span
        guard !deliverQueued else { return }
        deliverQueued = true
        DispatchQueue.main.async { [weak self] in
            self?.deliver()
        }
    }

    private func deliver() {
        deliverQueued = false
        guard let pending else { return }
        self.pending = nil
        onChange(pending)
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }
}

extension TableColumnSpan {
    /// The detail column that contains `view`, and how much of it still meets the window.
    @MainActor
    static func measure(from view: NSView) -> TableColumnSpan? {
        var current: NSView? = view
        while let view = current {
            if let split = view.superview as? NSSplitView {
                guard let content = split.window?.contentView else { return nil }
                // The split view grows past the window while the sidebar opens, so its own
                // frame is not the clip. The on-screen width is what still meets the window.
                let column = split.convert(view.frame, to: nil)
                let windowRect = content.convert(content.bounds, to: nil)
                let visible = column.intersection(windowRect).width
                guard visible > 40, view.frame.width > 40 else { return nil }
                return TableColumnSpan(visibleWidth: visible, columnWidth: view.frame.width)
            }
            current = view.superview
        }
        return nil
    }
}

/// Enabled toolbar icons use the label color, which is black on a light toolbar.
/// A template symbol is faint gray until the pointer enters, and that hover color then sticks.
/// Gray is reserved for a control that cannot be used right now. The hover plate is the toolbar's own.
struct ToolbarIconLabel: View {
    var title: String
    var systemImage: String
    var enabled: Bool = true

    var body: some View {
        // The system image keeps the toolbar item's size and the hover plate, but it is the
        // symbol the toolbar paints faint gray. Drawing the bitmap on top left that gray glyph
        // visible behind it, larger and shifted, so each enabled icon looked doubled.
        // The system image stays in the layout and is not drawn.
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .opacity(0)
        }
        .overlay {
            // Keep the bitmap view in the tree, not drawn, so the enabled-state check
            // can still read whether this control can be used.
            ToolbarSymbol(name: systemImage, enabled: enabled)
                .opacity(0)
        }
        .overlay {
            // Draw the same system symbol SwiftUI uses for the toolbar, so size and
            // centering match the untouched icons. The bitmap path drew it smaller and low.
            Image(systemName: systemImage)
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(enabled ? Color(nsColor: .labelColor) : Color(nsColor: .disabledControlTextColor))
        }
    }
}

@MainActor
enum ToolbarIconInk {
    /// Matches the toolbar glyph. The bitmap is this size in points, so the item does not grow.
    static let symbolPointSize: CGFloat = 16

    static func color(enabled: Bool) -> NSColor {
        enabled ? .labelColor : .disabledControlTextColor
    }

    /// Label and disabled colors baked to plain sRGB. The catalog colors are black or white with an
    /// alpha, so reading the components and forcing them opaque made a disabled icon black too.
    /// Enabled ink is the solid label color. Disabled ink is that color over the window, which is gray
    /// on a light toolbar. A vibrant toolbar cannot retint a bitmap.
    static func resolvedColor(enabled: Bool, appearance: NSAppearance) -> NSColor {
        let ink = sample(color(enabled: enabled), appearance: appearance)
        if enabled {
            return NSColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
        }
        let paper = sample(.windowBackgroundColor, appearance: appearance)
        let alpha = ink.alpha
        return NSColor(
            srgbRed: ink.red * alpha + paper.red * (1 - alpha),
            green: ink.green * alpha + paper.green * (1 - alpha),
            blue: ink.blue * alpha + paper.blue * (1 - alpha),
            alpha: 1
        )
    }

    private static func sample(_ color: NSColor, appearance: NSAppearance) -> (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 1,
            pixelsHigh: 1,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: rep) else {
            return (0, 0, 0, 1)
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        appearance.performAsCurrentDrawingAppearance {
            color.setFill()
            NSRect(x: 0, y: 0, width: 1, height: 1).fill()
        }
        context.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        guard let pixel = rep.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB) else {
            return (0, 0, 0, 1)
        }
        return (pixel.redComponent, pixel.greenComponent, pixel.blueComponent, pixel.alphaComponent)
    }

    /// A non-template bitmap. Hover can no longer swap the symbol for a resolved tint and leave it there.
    static func symbol(named name: String, enabled: Bool, dark: Bool) -> NSImage {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) ?? NSAppearance.currentDrawing()
        let color = resolvedColor(enabled: enabled, appearance: appearance)
        let configuration = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .regular)
        let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let painted = (base?.copy() as? NSImage) ?? NSImage(size: NSSize(width: symbolPointSize, height: symbolPointSize))
        painted.isTemplate = true
        return recolor(painted, color: color)
    }

    /// The symbol is a mask. Its alpha is coverage; the RGB is the baked label or disabled color.
    private static func recolor(_ symbol: NSImage, color: NSColor) -> NSImage {
        let ink = color.usingColorSpace(.sRGB) ?? color
        let size = symbol.size
        guard size.width > 0.5, size.height > 0.5 else {
            symbol.isTemplate = false
            return symbol
        }
        let result = NSImage(size: size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        for scale in [CGFloat(2), CGFloat(3)] {
            let pixelsWide = max(1, Int((size.width * scale).rounded(.up)))
            let pixelsHigh = max(1, Int((size.height * scale).rounded(.up)))
            let bytesPerRow = pixelsWide * 4
            guard let context = CGContext(
                data: nil,
                width: pixelsWide,
                height: pixelsHigh,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { continue }
            let graphics = NSGraphicsContext(cgContext: context, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = graphics
            graphics.imageInterpolation = .high
            symbol.draw(in: NSRect(origin: .zero, size: size))
            NSGraphicsContext.restoreGraphicsState()
            guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { continue }
            let red = UInt8((min(1, max(0, ink.redComponent)) * 255).rounded())
            let green = UInt8((min(1, max(0, ink.greenComponent)) * 255).rounded())
            let blue = UInt8((min(1, max(0, ink.blueComponent)) * 255).rounded())
            for index in stride(from: 0, to: pixelsWide * pixelsHigh * 4, by: 4) {
                let coverage = bytes[index + 3]
                bytes[index] = UInt8((Int(red) * Int(coverage)) / 255)
                bytes[index + 1] = UInt8((Int(green) * Int(coverage)) / 255)
                bytes[index + 2] = UInt8((Int(blue) * Int(coverage)) / 255)
            }
            guard let cgImage = context.makeImage() else { continue }
            let rep = NSBitmapImageRep(cgImage: cgImage)
            rep.size = size
            result.addRepresentation(rep)
        }
        result.isTemplate = false
        return result
    }
}

private struct ToolbarSymbol: NSViewRepresentable {
    var name: String
    var enabled: Bool

    func makeNSView(context: Context) -> ToolbarSymbolView {
        let view = ToolbarSymbolView()
        view.name = name
        view.enabled = enabled
        return view
    }

    func updateNSView(_ view: ToolbarSymbolView, context: Context) {
        view.setSymbol(name: name, enabled: enabled)
    }
}

/// Draws one toolbar glyph. Clicks pass through to the toolbar button, whose hover plate stays.
final class ToolbarSymbolView: NSView {
    var name = ""
    var enabled = true
    private var cached: NSImage?
    private var cacheKey = ""

    override var isOpaque: Bool { false }
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        setAccessibilityElement(false)
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        cacheKey = ""
        needsDisplay = true
    }

    func setSymbol(name: String, enabled: Bool) {
        guard name != self.name || enabled != self.enabled else { return }
        self.name = name
        self.enabled = enabled
        cacheKey = ""
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let key = "\(name)|\(enabled)|\(dark)"
        let image: NSImage
        if key == cacheKey, let cached {
            image = cached
        } else {
            image = ToolbarIconInk.symbol(named: name, enabled: enabled, dark: dark)
            cached = image
            cacheKey = key
        }
        let size = image.size
        guard size.width > 0.5, size.height > 0.5 else { return }
        let rect = NSRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

private struct TableToolbar: ToolbarContent {
    @Bindable var model: AppModel

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                GameWindowActions.newDealOrShow(model: model)
            } label: {
                ToolbarIconLabel(title: model.text("toolbar.newDeal"), systemImage: "plus.rectangle.on.rectangle")
            }
            .help(model.text("toolbar.newDeal"))
            Button {
                model.restartDeal()
            } label: {
                ToolbarIconLabel(title: model.text("toolbar.restartDeal"), systemImage: "arrow.counterclockwise")
            }
            .help(model.text("toolbar.restartDeal"))
            Button {
                model.surpriseMe()
            } label: {
                ToolbarIconLabel(
                    title: model.text("toolbar.surprise"),
                    systemImage: "dice",
                    enabled: !model.isReplaying
                )
            }
            .help(model.text("toolbar.surpriseHelp"))
            .disabled(model.isReplaying)
            if model.canReturnToPreviousGame {
                Button {
                    model.returnToPreviousGame()
                } label: {
                    ToolbarIconLabel(title: model.text("toolbar.back"), systemImage: "chevron.backward")
                }
                .help(model.backHelp())
            }
            HStack(spacing: 4) {
                Text(model.text("toolbar.deal"))
                    .foregroundStyle(.secondary)
                TextField(model.text("toolbar.deal"), text: $model.dealField)
                    .frame(width: 64)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.commitDealField() }
            }
            // Leading, beside the deal field. A centered title sits on the score labels.
            GameTitleLabel(title: model.gameTitle(model.game.metadata))
                .fixedSize(horizontal: true, vertical: false)
        }
        // The system title used to hold the leading items away from the trailing ones.
        // A flexible space keeps that gap, which is where the score labels spread out.
        if #available(macOS 26.0, *) {
            ToolbarSpacer(.flexible)
        }
        scoreboard
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.undo()
            } label: {
                ToolbarIconLabel(title: model.text("toolbar.undo"), systemImage: "arrow.uturn.backward", enabled: model.canUndo)
            }
            .help(model.text("toolbar.undo"))
            .disabled(!model.canUndo)
            Button {
                model.redo()
            } label: {
                ToolbarIconLabel(title: model.text("toolbar.redo"), systemImage: "arrow.uturn.forward", enabled: model.canRedo)
            }
            .help(model.text("toolbar.redo"))
            .disabled(!model.canRedo)
            Button {
                model.showHint()
            } label: {
                ToolbarIconLabel(
                    title: model.text("toolbar.hint"),
                    systemImage: "lightbulb",
                    enabled: !model.isReplaying && !model.game.state.won
                )
            }
            .help(model.text("toolbar.hint"))
            .disabled(model.isReplaying || model.game.state.won)
            Button {
                model.autoComplete()
            } label: {
                ToolbarIconLabel(
                    title: model.text("toolbar.autoComplete"),
                    systemImage: "checkmark.circle",
                    enabled: !model.isReplaying && !model.game.state.won
                )
            }
            .help(model.text("toolbar.autoComplete"))
            .disabled(model.isReplaying || model.game.state.won)
            Button {
                model.presentRules()
            } label: {
                ToolbarIconLabel(title: model.text("toolbar.rules"), systemImage: "text.book.closed")
            }
            .help(model.text("toolbar.rules"))
            .popover(isPresented: $model.showRules, arrowEdge: .bottom) {
                RulesPopover(model: model, meta: model.rulesMetadata)
            }
            Button {
                model.showStats = true
            } label: {
                ToolbarIconLabel(title: model.text("toolbar.statistics"), systemImage: "chart.bar")
            }
            .help(model.text("toolbar.statistics"))
            CardsetPicker(model: model)
            TablePicker(model: model)
            SoundPicker(model: model)
            HintModePicker(model: model)
            MotionPicker(model: model)
        }
    }

    /// One item fills the gap in front of the action buttons. Separate flexible spacers collapse to the
    /// normal inter-item gap, so the labels are spaced inside this item instead.
    @ToolbarContentBuilder
    private var scoreboard: some ToolbarContent {
        if #available(macOS 26.0, *) {
            scoreboardItem.sharedBackgroundVisibility(.hidden)
        } else {
            scoreboardItem
        }
    }

    private var scoreboardItem: some CustomizableToolbarContent {
        ToolbarItem(id: "scoreboard") {
            Scoreboard(
                moves: model.movesLabel(model.game.state.moveCount),
                time: model.timeText,
                pass: model.game.state.maxRounds != 1 ? model.passLabel(model.game.state.round) : nil,
                score: model.scoreLabel(model.game.state.score)
            )
        }
    }
}

/// Even gaps, including the ends, so moves, time, and score stay apart when the toolbar has room.
/// Obstacles, such as the game name, split that space. Labels stay in the pieces that remain.
enum ScoreSpreadLayout {
    static func frames(widths: [CGFloat], heights: [CGFloat], in bounds: CGRect, avoiding obstacles: [CGRect] = []) -> [CGRect] {
        guard !widths.isEmpty, widths.count == heights.count, bounds.width > 1 else { return [] }
        let segments = freeSegments(in: bounds, avoiding: obstacles, padding: 10)
        if segments.count == 1 {
            return spread(widths: widths, heights: heights, in: segments[0])
        }
        if segments.isEmpty {
            return spread(widths: widths, heights: heights, in: bounds)
        }
        return spread(widths: widths, heights: heights, across: segments, bounds: bounds)
    }

    /// Horizontal slices of `bounds` that do not meet an obstacle. Padding keeps text off the obstacle.
    static func freeSegments(in bounds: CGRect, avoiding obstacles: [CGRect], padding: CGFloat) -> [CGRect] {
        var blocked: [(CGFloat, CGFloat)] = []
        for obstacle in obstacles {
            guard obstacle.width > 1, obstacle.height > 1 else { continue }
            guard obstacle.maxY >= bounds.minY - 8, obstacle.minY <= bounds.maxY + 8 else { continue }
            let start = max(bounds.minX, obstacle.minX - padding)
            let end = min(bounds.maxX, obstacle.maxX + padding)
            guard end - start > 1 else { continue }
            blocked.append((start, end))
        }
        blocked.sort { $0.0 < $1.0 }
        var merged: [(CGFloat, CGFloat)] = []
        for span in blocked {
            if let last = merged.last, span.0 <= last.1 + 1 {
                merged[merged.count - 1].1 = max(last.1, span.1)
            } else {
                merged.append(span)
            }
        }
        var segments: [CGRect] = []
        var cursor = bounds.minX
        for (start, end) in merged {
            if start - cursor > 8 {
                segments.append(CGRect(x: cursor, y: bounds.minY, width: start - cursor, height: bounds.height))
            }
            cursor = max(cursor, end)
        }
        if bounds.maxX - cursor > 8 {
            segments.append(CGRect(x: cursor, y: bounds.minY, width: bounds.maxX - cursor, height: bounds.height))
        }
        return segments
    }

    private static func spread(widths: [CGFloat], heights: [CGFloat], in bounds: CGRect) -> [CGRect] {
        let text = widths.reduce(0, +)
        let gap = max(0, (bounds.width - text) / CGFloat(widths.count + 1))
        var x = bounds.minX + gap
        return zip(widths, heights).map { width, height in
            let y = bounds.minY + (bounds.height - height) / 2
            let rect = CGRect(x: x, y: y, width: width, height: height)
            x += width + gap
            return rect
        }
    }

    /// Places labels in order across more than one free slice, skipping the blocked part.
    private static func spread(widths: [CGFloat], heights: [CGFloat], across segments: [CGRect], bounds: CGRect) -> [CGRect] {
        let text = widths.reduce(0, +)
        let free = segments.reduce(CGFloat(0)) { $0 + $1.width }
        let gap = max(0, (free - text) / CGFloat(widths.count + 1))
        var segmentIndex = 0
        var x = segments[0].minX + min(gap, max(0, segments[0].width - (widths.first ?? 0)))
        return zip(widths, heights).map { width, height in
            while segmentIndex < segments.count, x + width > segments[segmentIndex].maxX + 0.5 {
                segmentIndex += 1
                if segmentIndex < segments.count {
                    x = segments[segmentIndex].minX + min(gap, 12)
                }
            }
            let host = segmentIndex < segments.count ? segments[segmentIndex] : segments[segments.count - 1]
            let y = bounds.minY + (bounds.height - height) / 2
            let rect = CGRect(x: min(x, host.maxX - width), y: y, width: width, height: height)
            x = rect.maxX + gap
            return rect
        }
    }
}

/// Drop-target, selection, and hint rings. The drop target stays off gold, light blue, and white.
enum TableHighlight {
    static let selection = (red: 0.98, green: 0.82, blue: 0.28)
    static let hint = (red: 0.55, green: 0.88, blue: 1.0)
    static let destination = (red: 0.95, green: 0.36, blue: 0.05)

    static var selectionColor: Color { color(selection) }
    static var hintColor: Color { color(hint) }
    static var destinationColor: Color { color(destination) }

    private static func color(_ rgb: (red: Double, green: Double, blue: Double)) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// Light card behind the win title. Opaque so green felt and picture tables do not show through.
enum WinCardChrome {
    static let fill = (red: 0.985, green: 0.975, blue: 0.955)
    static let title = (red: 0.11, green: 0.12, blue: 0.14)
    static let detail = (red: 0.24, green: 0.26, blue: 0.30)

    static var fillColor: Color { Color(red: fill.red, green: fill.green, blue: fill.blue) }
    static var titleColor: Color { Color(red: title.red, green: title.green, blue: title.blue) }
    static var detailColor: Color { Color(red: detail.red, green: detail.green, blue: detail.blue) }
}

/// The game name as its own text field, so the toolbar can keep the whole string and the score
/// labels can see where it ends. The system title is removed; this field takes that place.
struct GameTitleLabel: NSViewRepresentable {
    var title: String

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(labelWithString: title)
        field.font = NSFont.preferredFont(forTextStyle: .headline)
        field.textColor = .labelColor
        field.lineBreakMode = .byClipping
        field.maximumNumberOfLines = 1
        field.setContentCompressionResistancePriority(.required, for: .horizontal)
        field.setContentHuggingPriority(.required, for: .horizontal)
        field.identifier = NSUserInterfaceItemIdentifier("toolbar.gameTitle")
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        if field.stringValue != title {
            field.stringValue = title
        }
        field.identifier = NSUserInterfaceItemIdentifier("toolbar.gameTitle")
    }
}

private struct Scoreboard: NSViewRepresentable {
    var moves: String
    var time: String
    var pass: String?
    var score: String

    func makeNSView(context: Context) -> ScoreboardView {
        ScoreboardView()
    }

    func updateNSView(_ view: ScoreboardView, context: Context) {
        view.update(moves: moves, time: time, pass: pass, score: score)
    }

    static func dismantleNSView(_ nsView: ScoreboardView, coordinator: ()) {
        nsView.reclaimFields()
    }
}

/// Lays the score labels out across the empty toolbar gap in front of the action buttons.
private final class ScoreboardView: NSView {
    private let movesField = ScoreboardView.makeField()
    private let timeField = ScoreboardView.makeField()
    private let passField = ScoreboardView.makeField()
    private let scoreField = ScoreboardView.makeField()
    private var spreading = false
    private var spreadQueued = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        movesField.identifier = NSUserInterfaceItemIdentifier("stat.moves")
        timeField.identifier = NSUserInterfaceItemIdentifier("stat.time")
        passField.identifier = NSUserInterfaceItemIdentifier("stat.pass")
        scoreField.identifier = NSUserInterfaceItemIdentifier("stat.score")
        for field in [movesField, timeField, passField, scoreField] {
            addSubview(field)
        }
        passField.isHidden = true
        setContentHuggingPriority(.defaultHigh, for: .horizontal)
        setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    }

    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize {
        let fields = shownFields
        let text = fields.reduce(CGFloat(0)) { $0 + $1.intrinsicContentSize.width }
        let width = text + CGFloat(fields.count + 1) * 16
        let height = max(22, fields.map(\.intrinsicContentSize.height).max() ?? 22)
        return NSSize(width: max(width, 120), height: height)
    }

    func update(moves: String, time: String, pass: String?, score: String) {
        movesField.stringValue = moves
        timeField.stringValue = time
        scoreField.stringValue = score
        if let pass {
            passField.stringValue = pass
            passField.isHidden = false
        } else {
            passField.isHidden = true
        }
        invalidateIntrinsicContentSize()
        needsLayout = true
        queueSpread()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            reclaimFields()
            return
        }
        queueSpread()
    }

    /// Pulls the labels back before SwiftUI tears the toolbar host down. They are owned here.
    func reclaimFields() {
        guard !spreading else { return }
        for field in [movesField, timeField, passField, scoreField] where field.superview !== self {
            addSubview(field)
        }
    }

    override func layout() {
        super.layout()
        guard !spreading else { return }
        let fields = shownFields
        if let placed = spreadHost(for: fields, move: false),
           fields.allSatisfy({ $0.superview === placed.host }) {
            layoutLabels(fields, in: placed.rect, avoiding: placed.obstacles)
            return
        }
        let fallback = bounds.width > 1 ? bounds : CGRect(x: 0, y: 0, width: intrinsicContentSize.width, height: 22)
        layoutLabels(fields, in: fallback)
        queueSpread()
    }

    /// Moving labels during `layout()` releases views AppKit is still visiting. Do it on the next turn.
    private func queueSpread() {
        guard window != nil, !spreadQueued else { return }
        spreadQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.spreadQueued = false
            guard self.window != nil else { return }
            self.spreadNow()
        }
    }

    private func spreadNow() {
        guard !spreading else { return }
        spreading = true
        defer { spreading = false }
        let fields = shownFields
        guard let placed = spreadHost(for: fields, move: true) else { return }
        layoutLabels(fields, in: placed.rect, avoiding: placed.obstacles)
    }

    private var shownFields: [NSTextField] {
        [movesField, timeField, passField, scoreField].filter { !$0.isHidden }
    }

    /// Puts the labels on the wide toolbar view that already covers the gap. The item itself stays
    /// its text width, so the action buttons keep the trailing edge.
    private func spreadHost(for fields: [NSTextField], move: Bool) -> (host: NSView, rect: CGRect, obstacles: [CGRect])? {
        guard window != nil,
              let itemView = enclosingToolbarItemView(),
              let content = window?.contentView,
              let gap = toolbarGap(around: itemView),
              let host = wideHost(above: itemView, covering: gap) else { return nil }
        let band = itemView.convert(itemView.bounds, to: nil)
        let contentFrame = content.convert(content.bounds, to: nil)
        // An overflowed item sits outside the toolbar. Leave its labels there instead of
        // painting them on the table.
        guard band.maxY > contentFrame.maxY - 80, band.minY > contentFrame.midY else { return nil }
        let gapLocal = host.convert(gap, from: nil)
        let itemLocal = host.convert(itemView.bounds, from: itemView)
        guard gapLocal.width > itemLocal.width + 8 else { return nil }
        let rect = CGRect(x: gapLocal.minX, y: itemLocal.minY, width: gapLocal.width, height: max(itemLocal.height, 22))
        let bandMidY = itemView.convert(itemView.bounds, to: nil).midY
        let obstacles = toolbarObstacles(in: gap, bandMidY: bandMidY, excluding: itemView).map {
            host.convert($0, from: nil)
        }
        guard move else { return (host, rect, obstacles) }
        for field in fields {
            field.translatesAutoresizingMaskIntoConstraints = true
            field.autoresizingMask = []
            if field.superview !== host {
                host.addSubview(field)
            }
        }
        if host.clipsToBounds {
            host.clipsToBounds = false
        }
        return (host, rect, obstacles)
    }

    private func wideHost(above itemView: NSView, covering gap: NSRect) -> NSView? {
        var current = itemView.superview
        while let view = current {
            let frame = view.convert(view.bounds, to: nil)
            if frame.minX <= gap.minX + 8, frame.maxX >= gap.maxX - 8, frame.width >= gap.width - 8 {
                return view
            }
            current = view.superview
        }
        return nil
    }

    private func layoutLabels(_ fields: [NSTextField], in rect: CGRect, avoiding obstacles: [CGRect] = []) {
        guard !fields.isEmpty, rect.width > 1 else { return }
        let frames = ScoreSpreadLayout.frames(
            widths: fields.map(\.intrinsicContentSize.width),
            heights: fields.map(\.intrinsicContentSize.height),
            in: rect,
            avoiding: obstacles
        )
        for (field, frame) in zip(fields, frames) {
            field.frame = frame
        }
    }

    private func toolbarGap(around itemView: NSView) -> NSRect? {
        guard let toolbar = window?.toolbar,
              let index = toolbar.items.firstIndex(where: { $0.view === itemView }) else { return nil }
        let items = toolbar.items
        guard let before = items[..<index].reversed().compactMap(\.view).first,
              let after = items[items.index(after: index)...].compactMap(\.view).first else { return nil }
        let leading = before.convert(before.bounds, to: nil).maxX + 8
        let trailing = after.convert(after.bounds, to: nil).minX - 8
        guard trailing - leading > 48 else { return nil }
        let band = itemView.convert(itemView.bounds, to: nil)
        return NSRect(x: leading, y: band.minY, width: trailing - leading, height: band.height)
    }

    private func enclosingToolbarItemView() -> NSView? {
        guard let items = window?.toolbar?.items else { return nil }
        var current: NSView? = self
        while let view = current {
            if items.contains(where: { $0.view === view }) { return view }
            current = view.superview
        }
        return nil
    }

    /// Text drawn in the score gap, including a title that sits across the middle of it.
    private func toolbarObstacles(in gap: NSRect, bandMidY: CGFloat, excluding itemView: NSView) -> [NSRect] {
        var found: [NSRect] = []
        visitToolbarBand(bandMidY: bandMidY, excluding: itemView) { frame in
            guard frame.width > 8, frame.width < gap.width * 0.92 else { return }
            guard frame.maxX > gap.minX + 4, frame.minX < gap.maxX - 4 else { return }
            found.append(frame)
        }
        return found
    }

    private func visitToolbarBand(bandMidY: CGFloat, excluding itemView: NSView, visit: (NSRect) -> Void) {
        guard let window else { return }
        var seen = Set<ObjectIdentifier>()
        func walk(_ view: NSView) {
            guard seen.insert(ObjectIdentifier(view)).inserted else { return }
            if view === itemView || view.isDescendant(of: itemView) { return }
            if view === movesField || view === timeField || view === passField || view === scoreField { return }
            if view.identifier?.rawValue == "toolbar.gameTitle" { return }
            let frame = view.convert(view.bounds, to: nil)
            let text = toolbarText(view)
            if abs(frame.midY - bandMidY) < 24,
               frame.width > 8, frame.height > 8, frame.height < 48,
               !text.isEmpty {
                visit(frame)
            }
            for subview in view.subviews {
                walk(subview)
            }
        }
        if let content = window.contentView {
            walk(content)
            var ancestor = content.superview
            while let view = ancestor {
                walk(view)
                ancestor = view.superview
            }
        }
        for item in window.toolbar?.items ?? [] {
            if let view = item.view { walk(view) }
        }
    }

    private func toolbarText(_ view: NSView) -> String {
        if let field = view as? NSTextField {
            if !field.stringValue.isEmpty { return field.stringValue }
            let drawn = field.attributedStringValue.string
            if !drawn.isEmpty { return drawn }
        }
        if let button = view as? NSButton {
            if !button.title.isEmpty { return button.title }
            let drawn = button.attributedTitle.string
            if !drawn.isEmpty { return drawn }
        }
        if let text = view as? NSTextView, !text.string.isEmpty { return text.string }
        return ""
    }

    private static func makeField() -> NSTextField {
        let field = NSTextField(labelWithString: "")
        let base = NSFont.preferredFont(forTextStyle: .callout)
        field.font = NSFont.monospacedDigitSystemFont(ofSize: base.pointSize, weight: .regular)
        field.textColor = .labelColor
        field.alignment = .center
        field.lineBreakMode = .byClipping
        field.maximumNumberOfLines = 1
        field.setContentCompressionResistancePriority(.required, for: .horizontal)
        return field
    }
}

private struct TableCanvas: View {
    var model: AppModel
    var area: CGSize

    var body: some View {
        // One snapshot: slot indices and the pile array come from the same game value.
        let game = model.game
        let piles = game.state.piles
        let usable = resolvedArea
        let geometry = model.layout(in: usable)
        let metrics = geometry.metrics
        let held = model.heldCardIDs
        let home = DragReveal.homeFrames(cards: geometry.cards, piles: piles, held: held)
        let revealed = home.filter { frame in !geometry.cards.contains { $0.cardID == frame.cardID } }
        let lingering = model.lingeringFrames().filter { frame in !geometry.cards.contains { $0.cardID == frame.cardID } }
        let board = CGSize(
            width: max(geometry.size.width, usable.width),
            height: max(geometry.size.height, usable.height)
        )
        return ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)
                .frame(width: board.width, height: board.height)
                .onTapGesture { model.performClick(nil) }
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), DragReveal.showsEmptyOutline(piles[slot.pile], held: held) {
                    slotView(slot, metrics: metrics)
                }
            }
            ForEach(lingering) { frame in
                if let card = coveredCard(frame) {
                    placedCard(card, frame: frame, home: home, metrics: metrics, role: .linger)
                }
            }
            ForEach(geometry.cards) { frame in
                if let card = model.card(at: frame) {
                    // The gesture stays on this view. While it is held it is clear, so the card under it shows.
                    placedCard(card, frame: frame, home: home, metrics: metrics, role: held.contains(frame.cardID) ? .keeper : .resting)
                }
            }
            ForEach(revealed) { frame in
                if let card = model.card(at: frame) {
                    placedCard(card, frame: frame, home: home, metrics: metrics, role: .resting)
                }
            }
            ForEach(geometry.cards) { frame in
                if held.contains(frame.cardID), let card = model.card(at: frame) {
                    placedCard(card, frame: frame, home: home, metrics: metrics, role: .hand)
                }
            }
            ForEach(geometry.slots) { slot in
                if let badge = model.badge(for: slot) {
                    Text(badge)
                        .font(.system(size: max(9, 11 * metrics.scale), weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5 * metrics.scale)
                        .padding(.vertical, 1 * metrics.scale)
                        .background(.black.opacity(0.5), in: Capsule())
                        .position(x: slot.rect.midX, y: slot.rect.maxY + 8 * metrics.scale)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: board.width, height: board.height, alignment: .topLeading)
        // The sidebar already eases. Animating the fitted size again would leave the cards behind it.
        .animation(nil, value: metrics.scale)
    }

    private var resolvedArea: CGSize {
        area.width > 40 && area.height > 40 ? area : model.tableArea
    }

    /// Every card uses the same gesture stack so a deal can animate the view from the stock
    /// to the waste. There is no double-tap recognizer: that waits ~250–300ms before a
    /// single click. The stock deals inside `receiveTap` before that wait.
    @ViewBuilder
    private func slotView(_ slot: SlotFrame, metrics: CardMetrics) -> some View {
        let hit = TableHit.slot(slot)
        EmptySlot(
            symbol: model.placeholder(for: slot),
            ring: slotRing(slot),
            metrics: metrics
        )
        .frame(width: slot.rect.width, height: min(slot.rect.height, metrics.height))
        .position(x: slot.rect.midX, y: slot.rect.minY + metrics.height / 2)
        .animation(nil, value: metrics.scale)
        .zIndex(slot.z)
        .onTapGesture { model.receiveTap(hit) }
    }

    private enum CardRole {
        /// Sitting on the table, including a card revealed under the hand.
        case resting
        /// The original view, kept in place so the drag gesture is not cancelled. It does not paint.
        case keeper
        /// The copy that follows the pointer.
        case hand
        /// A card a dry overlap is covering. It stays fully drawn until the card on top has arrived.
        case linger
    }

    /// A covered card is still in its pile, just no longer the one the layout draws.
    private func coveredCard(_ frame: CardFrame) -> Card? {
        if let card = model.card(at: frame) { return card }
        for pile in model.game.state.piles {
            if let card = pile.cards.first(where: { $0.id == frame.cardID }) {
                return card
            }
        }
        return nil
    }

    private func slotRing(_ slot: SlotFrame) -> Color? {
        if model.isDestination(pile: slot.pile, index: nil) { return TableHighlight.destinationColor }
        if model.isHinted(pile: slot.pile, index: nil) { return TableHighlight.hintColor }
        return nil
    }

    @ViewBuilder
    private func placedCard(_ card: Card, frame: CardFrame, home: [CardFrame], metrics: CardMetrics, role: CardRole) -> some View {
        let hit = TableHit.card(frame)
        let faceImage = model.faceImage(for: card)
        let hidden = role == .keeper
        // The hand lifts while it follows the pointer. A card settling into a slot only eases
        // its position; a scale and shadow popping on at the drop reads as a hitch.
        let lifted = role == .hand
        let chrome = CardChrome(
            card: card,
            theme: model.theme,
            language: model.catalogLanguage,
            faceImage: faceImage,
            backImage: model.backImage(),
            classicFace: model.profile.cardsetID == AppearanceID.classicCardset && faceImage != nil,
            covered: card.faceUp && role == .resting && verticallyCovered(frame, among: home, metrics: metrics),
            selected: model.isSelected(pile: frame.pile, index: frame.index),
            hinted: model.isHinted(pile: frame.pile, index: frame.index),
            destination: model.isDestination(pile: frame.pile, index: frame.index),
            lifted: lifted,
            metrics: metrics
        )
        .compositingGroup()
        .opacity(hidden ? 0 : 1)
        .position(x: frame.rect.midX, y: frame.rect.midY)
        // Scale changes with the sidebar. `nil` keeps that motion on the sidebar's curve instead of
        // starting a second ease that lags and then catches up. A deal or a move does not change the
        // scale, so the flight transaction still eases the card.
        .animation(nil, value: metrics.scale)
        .offset(role == .keeper || role == .linger ? .zero : model.presentationOffset(for: frame))
        .zIndex(role == .keeper || role == .linger ? frame.z : model.stackOrder(for: frame))
        let presence = CardPresence(overlap: model.profile.cardMotion == .overlap, linger: role == .linger, hidden: hidden)
        if role == .hand || role == .linger {
            chrome
                .allowsHitTesting(false)
                .modifier(presence)
        } else {
            chrome
                .onTapGesture { model.receiveTap(hit) }
                .highPriorityGesture(dragGesture(frame, area: resolvedArea))
                .modifier(presence)
        }
    }

    private func dragGesture(_ frame: CardFrame, area: CGSize) -> some Gesture {
        // A card that cannot be lifted keeps a huge minimum so a shaky click still deals.
        DragGesture(minimumDistance: model.canDrag(frame) ? 6 : 10_000, coordinateSpace: .named("table"))
            .onChanged { value in
                model.updateDrag(frame: frame, translation: value.translation)
            }
            .onEnded { value in
                model.endDrag(at: value.location, area: area)
            }
    }

    /// A later card in the same column hides everything below the fan offset.
    /// Cards in the hand are not in `home`, so the card they covered is drawn in full.
    private func verticallyCovered(_ frame: CardFrame, among home: [CardFrame], metrics: CardMetrics) -> Bool {
        guard let below = home.first(where: { $0.pile == frame.pile && $0.index == frame.index + 1 }) else {
            return false
        }
        let dy = below.rect.minY - frame.rect.minY
        let sameColumn = abs(below.rect.minX - frame.rect.minX) < max(2, metrics.width * 0.02)
        return sameColumn && dy > 1 && dy < metrics.height
    }
}

private struct CardChrome: View {
    var card: Card
    var theme: FeltTheme
    var language: CatalogLanguage
    var faceImage: NSImage?
    var backImage: NSImage?
    var classicFace: Bool
    var covered: Bool
    var selected: Bool
    var hinted: Bool
    var destination: Bool
    var lifted: Bool
    var metrics: CardMetrics

    var body: some View {
        cardBody
            .overlay {
                RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                    .strokeBorder(ring ?? .clear, lineWidth: ring == nil ? 0 : max(2, 3 * metrics.scale))
            }
            .shadow(
                color: .black.opacity(lifted ? 0.45 : 0.30),
                radius: (lifted ? 16 : 3) * metrics.scale,
                y: (lifted ? 10 : 2) * metrics.scale
            )
            .scaleEffect(lifted ? 1.04 : 1)
            .rotationEffect(.degrees(lifted ? 2 : 0))
    }

    @ViewBuilder
    private var cardBody: some View {
        if classicFace, let faceImage {
            ClassicCardFace(card: card, image: faceImage, covered: covered, language: language, metrics: metrics)
        } else if card.faceUp, let faceImage {
            scaledCard(faceImage)
        } else if !card.faceUp, let backImage {
            scaledCard(backImage)
        } else {
            CardFace(card: card, theme: theme, language: language, metrics: metrics)
        }
    }

    private func scaledCard(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: metrics.width, height: metrics.height)
            .clipShape(RoundedRectangle(cornerRadius: metrics.corner, style: .continuous))
            .accessibilityLabel(card.faceUp ? card.named(language) : StringCatalog.text("card.faceDown", language))
    }

    private var ring: Color? {
        if selected { return TableHighlight.selectionColor }
        if destination { return TableHighlight.destinationColor }
        if hinted { return TableHighlight.hintColor }
        return nil
    }
}

/// Classic faces are transparent ink. The white frame, border, and table shadow make the card.
/// A covered cascade card keeps a suit in the top-right, where the fan still shows.
private struct ClassicCardFace: View {
    var card: Card
    var image: NSImage
    var covered: Bool
    var language: CatalogLanguage
    var metrics: CardMetrics

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                .fill(Self.paper)
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .padding(.horizontal, 5 * metrics.scale)
                .padding(.vertical, 4 * metrics.scale)
            if covered {
                CoveredSuitMark(suit: card.suit, scale: metrics.scale)
            }
        }
        .frame(width: metrics.width, height: metrics.height)
        .clipShape(RoundedRectangle(cornerRadius: metrics.corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                .strokeBorder(Color.black.opacity(0.28), lineWidth: max(1, metrics.scale))
        }
        .accessibilityLabel(card.named(language))
    }

    fileprivate static let paper = Color(red: 0.99, green: 0.98, blue: 0.96)
}

private struct CoveredSuitMark: View {
    var suit: Suit
    var scale: CGFloat

    private var ink: Color {
        suit.isRed
            ? Color(red: 0.76, green: 0.09, blue: 0.16)
            : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    var body: some View {
        Text(suit.symbol)
            .font(.system(size: 13 * scale, weight: .bold))
            .foregroundStyle(ink)
            .shadow(color: ClassicCardFace.paper, radius: scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, scale)
            .padding(.trailing, 4 * scale)
    }
}

private struct EmptySlot: View {
    var symbol: String
    var ring: Color?
    var metrics: CardMetrics

    var body: some View {
        RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
            .fill(Color.black.opacity(0.16))
            .overlay {
                RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                    .strokeBorder(
                        ring ?? Color.white.opacity(0.38),
                        lineWidth: (ring == nil ? 1.2 : 2.5) * metrics.scale
                    )
            }
            .overlay {
                Text(symbol)
                    .font(.system(size: (symbol.count > 1 ? 18 : 26) * metrics.scale, weight: .semibold, design: .serif))
                    .foregroundStyle(.white.opacity(0.62))
            }
    }
}

struct FeltBackground: View {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale

    var body: some View {
        GeometryReader { proxy in
            let bounds = proxy.size
            ZStack {
                RadialGradient(
                    colors: [theme.highlight, theme.base],
                    center: .center,
                    startRadius: 40,
                    endRadius: 980
                )
                if let tile {
                    tileView(tile, in: bounds)
                }
            }
            .frame(width: bounds.width, height: bounds.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func tileView(_ tile: NSImage, in bounds: CGSize) -> some View {
        switch scale {
        case .tile:
            Image(nsImage: tile)
                .resizable(resizingMode: .tile)
                .frame(width: bounds.width, height: bounds.height)
        case .stretch:
            Image(nsImage: tile)
                .resizable()
                .frame(width: bounds.width, height: bounds.height)
        case .aspect:
            let frame = TableTileFrame.cover(imageSize: tile.size, bounds: bounds)
            Image(nsImage: tile)
                .resizable()
                .frame(width: frame.width, height: frame.height)
                .frame(width: bounds.width, height: bounds.height)
                .clipped()
        }
    }
}

struct CardsetPicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Menu {
            Button {
                model.selectCardset(AppearanceID.builtinCardset)
            } label: {
                AppearanceMark(title: model.text("settings.builtinCards"), on: model.profile.cardsetID == AppearanceID.builtinCardset)
            }
            if model.hasClassicDeck {
                Button {
                    model.selectCardset(AppearanceID.classicCardset)
                } label: {
                    AppearanceMark(title: model.text("settings.classicCards"), on: model.profile.cardsetID == AppearanceID.classicCardset)
                }
            }
            let discovered = model.library.cardsets.filter {
                $0.id != AppearanceID.builtinCardset && $0.id != AppearanceID.classicCardset
            }
            if !discovered.isEmpty {
                Divider()
                ForEach(discovered) { cardset in
                    Button {
                        model.selectCardset(cardset.id)
                    } label: {
                        AppearanceMark(title: cardset.name, on: model.profile.cardsetID == cardset.id)
                    }
                }
            }
        } label: {
            ToolbarIconLabel(title: model.text("toolbar.cardset"), systemImage: "rectangle.on.rectangle")
        }
        .help(model.text("toolbar.cardset"))
    }
}

struct TablePicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Menu {
            Section(model.text("settings.feltThemes")) {
                ForEach(FeltTheme.allCases) { theme in
                    Button {
                        model.selectFelt(theme)
                    } label: {
                        AppearanceMark(title: model.feltTitle(theme), on: model.profile.tableID == AppearanceID.felt(theme.rawValue))
                    }
                }
            }
            if !model.library.tiles.isEmpty {
                Section(model.text("settings.tiles")) {
                    ForEach(model.library.tiles) { tile in
                        Button {
                            model.selectTile(tile)
                        } label: {
                            AppearanceMark(title: tile.name, on: model.profile.tableID == AppearanceID.tile(tile.id))
                        }
                    }
                }
            }
        } label: {
            ToolbarIconLabel(title: model.text("toolbar.table"), systemImage: "paintpalette")
        }
        .help(model.text("toolbar.table"))
    }
}

struct SoundPicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Button {
            model.setSoundEnabled(!model.profile.soundEnabled)
        } label: {
            ToolbarIconLabel(
                title: model.text(model.profile.soundEnabled ? "settings.soundOn" : "settings.soundOff"),
                systemImage: model.profile.soundEnabled ? "speaker.wave.2" : "speaker.slash"
            )
        }
        .help(model.text("toolbar.sound"))
    }
}

struct HintModePicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Button {
            model.setAutomaticHints(!model.profile.automaticHints)
        } label: {
            ToolbarIconLabel(
                title: model.text(model.profile.automaticHints ? "settings.automaticHintsOn" : "settings.automaticHintsOff"),
                systemImage: model.profile.automaticHints ? "lightbulb.max" : "lightbulb.slash"
            )
        }
        .help(model.text("settings.automaticHintsHelp"))
    }
}

struct MotionPicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Menu {
            ForEach(CardMotionStyle.allCases, id: \.self) { style in
                Button {
                    model.setCardMotion(style)
                } label: {
                    AppearanceMark(title: model.motionTitle(style), on: model.profile.cardMotion == style)
                }
            }
        } label: {
            ToolbarIconLabel(title: model.text("settings.motion"), systemImage: "square.stack")
        }
        .help(model.text("settings.motionHelp"))
    }
}

/// Fade is the opacity the table already uses. Dry overlap keeps a covered card solid,
/// and a card that is returning home does not crossfade into place.
private struct CardPresence: ViewModifier {
    var overlap: Bool
    var linger: Bool
    var hidden: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if linger {
            content
                .transition(.identity)
                .transaction { $0.disablesAnimations = true }
        } else if overlap {
            content
                .transition(.identity)
                .animation(nil, value: hidden)
        } else {
            content
                .transition(.opacity)
        }
    }
}

private struct AppearanceMark: View {
    var title: String
    var on: Bool

    var body: some View {
        if on {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }
}

private struct WinOverlay: View {
    var model: AppModel

    var body: some View {
        ZStack {
            WinSparkle()
                .allowsHitTesting(false)
            VStack(spacing: 8) {
                Text(model.text("win.title"))
                    .font(.system(size: 36, weight: .semibold, design: .serif))
                    .foregroundStyle(WinCardChrome.titleColor)
                Text(model.winDetail())
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(WinCardChrome.detailColor)
                Button(model.text("toolbar.newDeal")) { model.newDeal() }
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 4)
            }
            .padding(28)
            .background(WinCardChrome.fillColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.12), lineWidth: 1)
            }
            .environment(\.colorScheme, .light)
            .shadow(color: .black.opacity(0.28), radius: 20, y: 8)
        }
    }
}

private struct WinSparkle: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let symbols = ["♠", "♥", "♦", "♣"]
                for index in 0..<16 {
                    let phase = time * 0.35 + Double(index) * 0.55
                    let x = (sin(phase) * 0.42 + 0.5) * size.width
                    let travel = (time * 36 + Double(index) * 48).truncatingRemainder(dividingBy: size.height + 40)
                    let y = travel - 20
                    let symbol = symbols[index % symbols.count]
                    let alpha = 0.28 + 0.25 * abs(sin(phase))
                    context.draw(
                        Text(symbol)
                            .font(.system(size: 22))
                            .foregroundColor(.white.opacity(alpha)),
                        at: CGPoint(x: x, y: y)
                    )
                }
            }
        }
    }
}
