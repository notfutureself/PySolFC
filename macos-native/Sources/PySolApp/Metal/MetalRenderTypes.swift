import Foundation
import simd

/// How the table image is laid over the felt. Mirrors `TileScale` and `FeltBackground`.
enum FeltTileMode: UInt32, Sendable, Equatable {
    case none = 0
    /// Repeat the image at its point size (`TileScale.tile`).
    case tile = 1
    /// Stretch the image to the viewport (`TileScale.stretch`).
    case stretch = 2
    /// Aspect-fill, centered (`TileScale.aspect`, `TableTileFrame.cover`).
    case aspectFill = 3
}

/// Mirror of `FeltUniforms` in Shaders/CardTableShaders.metal. Size 96, 16-byte aligned.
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

/// Mirror of `SlotInstance` in Shaders/CardTableShaders.metal. Size 32.
struct SlotInstance: Equatable, Sendable {
    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    var cornerRadius: Float = 0
    var lineWidth: Float = 1
    /// Matches `EmptySlot`: black at 16 %.
    var fillAlpha: Float = 0.16
    /// Matches `EmptySlot`: white at 38 %.
    var strokeAlpha: Float = 0.38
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

    /// Keep drawing every refresh (animations). `false` returns to on-demand drawing.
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
