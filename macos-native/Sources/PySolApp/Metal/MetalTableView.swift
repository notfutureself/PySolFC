import AppKit
import Metal
import PySolEngine
import QuartzCore
import SwiftUI

/// SwiftUI wrapper that puts the Metal felt behind the table, in place of `FeltBackground`.
/// Falls back to the SwiftUI `FeltBackground` when Metal or the shaders are unavailable.
struct MetalFeltBackground: View {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale

    var body: some View {
        if MetalTableSupport.isAvailable {
            MetalFeltRepresentable(theme: theme, tile: tile, scale: scale)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            FeltBackground(theme: theme, tile: tile, scale: scale)
        }
    }
}

@MainActor
enum MetalTableSupport {
    /// Created once. `nil` when there is no Metal device or the shaders cannot be loaded.
    static let renderer: MetalTableRenderer? = {
        do {
            return try MetalTableRenderer()
        } catch {
            NSLog("PySolNative: Metal felt unavailable, using SwiftUI felt. \(error)")
            return nil
        }
    }()

    static var isAvailable: Bool { renderer != nil }
}

private struct MetalFeltRepresentable: NSViewRepresentable {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale

    func makeNSView(context: Context) -> MetalTableNSView {
        let view = MetalTableNSView(frame: .zero)
        view.update(theme: theme, tile: tile, scale: scale)
        return view
    }

    func updateNSView(_ view: MetalTableNSView, context: Context) {
        view.update(theme: theme, tile: tile, scale: scale)
    }

    static func dismantleNSView(_ view: MetalTableNSView, coordinator: ()) {
        view.stop()
    }
}

/// NSView backed by a `CAMetalLayer`, driven by a `CAMetalDisplayLink` that pauses when idle.
///
/// Resize recipe: sync `contentsScale` with the window backing scale, sync `drawableSize` on
/// every size change, and present inside the Core Animation transaction (`presentsWithTransaction`)
/// while the window is in live resize or the view size is changing (sidebar animation), so the
/// Metal frame lands in the same frame as the window edge. Normal drawing is asynchronous.
@MainActor
final class MetalTableNSView: NSView, @preconcurrency CAMetalDisplayLinkDelegate {
    private(set) var metalLayer: CAMetalLayer?
    private var displayLink: CAMetalDisplayLink?
    private(set) var scheduler = MetalFrameScheduler()
    private var theme: FeltTheme = .classicGreen
    private var tile: NSImage?
    private var tileScale: TileScale = .tile
    private var transactionUntil: CFTimeInterval = 0
    private var observers: [NSObjectProtocol] = []
    private var lastBoundsSize: CGSize = .zero
    /// Frames drawn through the display link or synchronously. Tests read this.
    private(set) var renderedFrames = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        layerContentsPlacement = .topLeft
    }

    override var isFlipped: Bool { true }

    override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        if let renderer = MetalTableSupport.renderer {
            layer.device = renderer.device
        }
        layer.pixelFormat = MetalTableRenderer.pixelFormat
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.framebufferOnly = true
        layer.isOpaque = true
        layer.maximumDrawableCount = 3
        layer.presentsWithTransaction = false
        metalLayer = layer
        return layer
    }

    /// The felt never takes clicks; the table pointer and SwiftUI above it handle input.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeObservers()
        guard let window else {
            displayLink?.isPaused = true
            return
        }
        syncScale()
        startDisplayLinkIfNeeded()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didChangeBackingPropertiesNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncScale()
                self?.updateDrawableSize(transactional: true)
                self?.requestFrame()
            }
        })
        observers.append(center.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncScale()
                self?.updateDrawableSize(transactional: true)
                self?.requestFrame()
            }
        })
        observers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.window?.occlusionState.contains(.visible) == true {
                    self.requestFrame()
                } else {
                    self.displayLink?.isPaused = true
                }
            }
        })
        updateDrawableSize(transactional: false)
        requestFrame()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        syncScale()
        updateDrawableSize(transactional: true)
        requestFrame()
    }

    override func viewWillStartLiveResize() {
        super.viewWillStartLiveResize()
        transactionUntil = .infinity
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        transactionUntil = 0
        metalLayer?.presentsWithTransaction = false
        requestFrame()
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed {
            // Deferred: drawing synchronously inside AppKit layout trips Swift exclusivity
            // checks on macOS 27 (crash in _NSViewLayout). The next run-loop turn draws the
            // new size inside a Core Animation transaction instead.
            scheduleResizeDraw()
        }
    }

    private var resizeDrawScheduled = false

    private func scheduleResizeDraw() {
        guard !resizeDrawScheduled else { return }
        resizeDrawScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.resizeDrawScheduled = false
                self.noteSizeChange()
            }
        }
    }

    private func noteSizeChange() {
        lastBoundsSize = bounds.size
        // Size changes outside live resize (sidebar sliding, split adjustments) animate too.
        if !inLiveResize {
            transactionUntil = max(transactionUntil, CACurrentMediaTime() + 0.4)
        }
        let transactional = inLiveResize || CACurrentMediaTime() < transactionUntil
        if updateDrawableSize(transactional: transactional) == false, transactional {
            renderSynchronously(transactional: true)
        }
    }

    func update(theme: FeltTheme, tile: NSImage?, scale: TileScale) {
        let changed = theme != self.theme || tile !== self.tile || scale != tileScale
        self.theme = theme
        self.tile = tile
        self.tileScale = scale
        if changed {
            requestFrame()
        }
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        removeObservers()
    }

    private func removeObservers() {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers.removeAll()
    }

    private func startDisplayLinkIfNeeded() {
        guard displayLink == nil, let metalLayer, MetalTableSupport.renderer != nil else { return }
        let link = CAMetalDisplayLink(metalLayer: metalLayer)
        link.delegate = self
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.preferredFrameLatency = 2
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func syncScale() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        if metalLayer?.contentsScale != scale {
            metalLayer?.contentsScale = scale
        }
    }

    /// Returns true when the drawable size changed.
    @discardableResult
    private func updateDrawableSize(transactional: Bool) -> Bool {
        guard let metalLayer else { return false }
        let scale = metalLayer.contentsScale
        let size = CGSize(width: max(1, (bounds.width * scale).rounded()), height: max(1, (bounds.height * scale).rounded()))
        guard metalLayer.drawableSize != size else { return false }
        metalLayer.drawableSize = size
        renderSynchronously(transactional: transactional)
        return true
    }

    /// Ask for a frame. Wakes the paused display link.
    func requestFrame() {
        scheduler.requestFrame()
        guard window != nil else { return }
        startDisplayLinkIfNeeded()
        displayLink?.isPaused = scheduler.isPaused
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        guard scheduler.shouldDraw() else {
            link.isPaused = true
            return
        }
        let transactional = inLiveResize || CACurrentMediaTime() < transactionUntil
        draw(drawable: update.drawable, transactional: transactional)
        scheduler.didDraw()
        if scheduler.isPaused {
            link.isPaused = true
        }
        if !transactional, transactionUntil != .infinity, transactionUntil != 0, CACurrentMediaTime() >= transactionUntil {
            transactionUntil = 0
        }
    }

    private func renderSynchronously(transactional: Bool) {
        guard let metalLayer, window != nil else { return }
        // A CAMetalLayer driven by CAMetalDisplayLink must not hand out drawables through
        // nextDrawable(). Detach the link for this one synchronous frame, then attach it again.
        let hadLink = displayLink != nil
        if hadLink {
            displayLink?.invalidate()
            displayLink = nil
        }
        if let drawable = metalLayer.nextDrawable() {
            draw(drawable: drawable, transactional: transactional)
        }
        if hadLink {
            startDisplayLinkIfNeeded()
            displayLink?.isPaused = scheduler.isPaused
        }
    }

    private func draw(drawable: any CAMetalDrawable, transactional: Bool) {
        guard let renderer = MetalTableSupport.renderer, let metalLayer else { return }
        let scale = metalLayer.contentsScale
        let tileTexture = renderer.texture(for: tile)
        let uniforms = FeltUniforms.make(
            theme: theme,
            tile: tileTexture == nil ? nil : tile,
            tileTexture: tileTexture,
            scale: tileScale,
            viewportPoints: bounds.size,
            pixelsPerPoint: scale
        )
        guard let buffer = renderer.commandQueue.makeCommandBuffer() else { return }
        renderer.encode(into: drawable.texture, commandBuffer: buffer, uniforms: uniforms, tile: tileTexture, viewportPoints: bounds.size)
        if transactional {
            metalLayer.presentsWithTransaction = true
            buffer.commit()
            buffer.waitUntilScheduled()
            drawable.present()
            if !inLiveResize {
                metalLayer.presentsWithTransaction = false
            }
        } else {
            metalLayer.presentsWithTransaction = false
            buffer.commit()
            drawable.present()
        }
        renderedFrames += 1
    }
}
