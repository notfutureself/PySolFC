import Foundation
import simd

/// How the table image is laid over the felt. Mirrors TileScale and FeltBackground.
enum FeltTileMode: UInt32, Sendable, Equatable {
    case none = 0
    /// Repeat the image at its point size (TileScale.tile).
    case tile = 1
    /// Stretch the image to the viewport (TileScale.stretch).
    case stretch = 2
    /// Aspect-fill, centered (TileScale.aspect, TableTileFrame.cover).
    case aspectFill = 3
}

/// Mirror of FeltUniforms in Shaders/CardTableShaders.metal. Size 96, 16-byte aligned.
struct FeltUniforms: Equatable, Sendable {
    var viewportSize: SIMD2<Float> = .zero
    var tilePixelSize: SIMD2<Float> = .zero
    var tilePointSize: SIMD2<Float> = .zero
    var highlight: SIMD4<Float> = SIMD4(0, 0, 0, 1)
    var base: SIMD4<Float> = SIMD4(0, 0, 0, 1)
    var gradientStart: Float = 40
    var gradientEnd: Float = 980
    var tileMode: UInt32 = 0
    var grainStrength: Float = 0.018
    var vignetteStrength: Float = 0.10
    var pixelsPerPoint: Float = 2
    var pad1: Float = 0
    var pad2: Float = 0
}

/// Mirror of TableTransform in Shaders/CardTableShaders.metal. Size 16, 16-byte aligned.
struct TableTransform: Equatable, Sendable {
    var viewportSize: SIMD2<Float> = .zero
    var canvasOrigin: SIMD2<Float> = .zero
}

/// Mirror of SlotInstance in Shaders/CardTableShaders.metal. Size 48, 16-byte aligned.
struct SlotInstance: Equatable, Sendable {
    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    var cornerRadius: Float = 0
    var lineWidth: Float = 1.2
    /// Matches EmptySlot: black at 16 %.
    var fillAlpha: Float = 0.16
    /// Matches EmptySlot: white at 38 %.
    var strokeAlpha: Float = 0.38
    /// Optional highlight ring (sRGB RGBA). Alpha == 0 uses the default white outline.
    var ringColor: SIMD4<Float> = .zero
}

/// Mirror of DecoratorInstance in Shaders/CardTableShaders.metal. Stride 40, 8-byte aligned.
/// One textured quad for a table decorator drawn inside the Metal pass: an empty-slot glyph
/// (foundation suit, stock recycle arrow, free-cell dot) or a pile count badge.
struct DecoratorInstance: Equatable, Sendable {
    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    /// Slice in the decorator texture2d_array.
    var sliceIndex: UInt32 = 0
    /// UV of the quad's bottom-right corner inside its slice (slices share one size).
    var uvMax: SIMD2<Float> = SIMD2(1, 1)
    var pad0: Float = 0
}

/// A decorator before rasterization. The renderer turns it into a DecoratorInstance and a
/// texture slice, cached per text, size, and Retina backing scale.
enum TableDecoratorStyle: UInt8, Sendable, Hashable {
    /// Empty-slot glyph: semibold serif, white at 62 %, like the SwiftUI slot symbol.
    case slotSymbol
    /// Pile count: semibold system font, white on a black capsule at 50 %.
    case pileBadge
}

struct TableDecorator: Equatable, Sendable, Hashable {
    var style: TableDecoratorStyle
    var text: String
    /// Canvas points, top-left origin.
    var center: SIMD2<Float>
    /// Card scale (metrics.scale).
    var scale: Float
}

/// Mirror of CardInstance in Shaders/CardTableShaders.metal. Size 80, 16-byte aligned.
struct CardInstance: Equatable, Sendable {
    static let noOverlay: UInt32 = 0xFFFF_FFFF
    static let flagDimmed: UInt32 = 1 << 0
    /// Dragged (held) or flying card: drawn after the pile count badges so no stationary
    /// decorator ever covers it or its shadow.
    static let flagMoving: UInt32 = 1 << 1

    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    /// 0 = resting on the table, 1 = lifted in the hand.
    var elevation: Float = 0
    /// Rotation around the card center in radians (positive = clockwise in flipped coords).
    var rotationZ: Float = 0
    /// Horizontal scale factor (used for lift scale and stock-deal flip).
    var scaleX: Float = 1
    /// Vertical scale factor (used for lift scale).
    var scaleY: Float = 1
    var cornerRadius: Float = 8
    /// Texture array slice index: 0..51 faces, 52 card back.
    var sliceIndex: UInt32 = 0
    /// Optional overlay slice (53..56 for ClassicDeck covered suit mark), or noOverlay.
    var overlaySlice: UInt32 = CardInstance.noOverlay
    /// Highlight ring stroke width in points (0 disables the ring).
    var ringWidth: Float = 0
    /// Selection / destination / hint ring color (sRGB RGBA).
    var highlightColor: SIMD4<Float> = .zero
    var opacity: Float = 1
    /// Subtle dark border inside the rounded card edge (0.28 for built-in/classic paper cards).
    var borderAlpha: Float = 0
    /// Card scale relative to CardMetrics.design.width (86 pt).
    var cardScale: Float = 1
    var flags: UInt32 = 0
}

/// Cache key for the active cardset's MTLTextureType.type2DArray.
struct CardAtlasKey: Equatable, Hashable, Sendable {
    var cardsetID: String
    /// Only affects the texture array when the cardset uses the built-in themed card back.
    var backTheme: FeltTheme
    /// Rounded backing scale (1, 2, or 3) so Retina displays get crisp mipmapped textures.
    var backingScale: Int
}

/// Snapshot of the table's instanced Metal geometry, in canvas coordinates (top-left origin).
struct MetalTableScene: Equatable, Sendable {
    var slots: [SlotInstance] = []
    /// Empty-slot glyphs, drawn right after the slot outlines and before every card.
    var slotGlyphs: [TableDecorator] = []
    /// All visible cards in draw order. Stationary cards come first, then cards flagged
    /// `flagMoving` (dragged and flying cards).
    var cards: [CardInstance] = []
    /// Pile count badges, drawn after stationary cards and before moving cards.
    var pileBadges: [TableDecorator] = []
}

/// Decides when the display link runs. The table is static most of the time, so the link stays
/// paused until something asks for a frame; after the frame is drawn it pauses again unless
/// continuous animation was requested (Phase 3 motion).
struct MetalFrameScheduler: Equatable, Sendable {
    private(set) var isPaused = true
    private(set) var needsFrame = false
    private(set) var continuous = false
    /// Frames actually drawn since creation. Tests read this.
    private(set) var drawnFrames = 0

    /// Ask for one more frame.
    mutating func requestFrame() {
        needsFrame = true
        isPaused = false
    }

    /// Keep drawing every refresh (animations). false returns to on-demand drawing.
    mutating func setContinuous(_ on: Bool) {
        continuous = on
        if on {
            isPaused = false
        } else {
            requestFrame()
        }
    }

    /// Called by the display link. Returns true when this tick should draw.
    mutating func shouldDraw() -> Bool {
        if continuous || needsFrame {
            needsFrame = false
            drawnFrames += 1
            return true
        }
        isPaused = true
        return false
    }

    /// Called after drawing. Pauses the link when nothing else is pending.
    mutating func didDraw() {
        if !continuous && !needsFrame {
            isPaused = true
        }
    }
}

