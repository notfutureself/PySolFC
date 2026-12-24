
import ImageIO
import AppKit
import Foundation
import Metal
import PySolEngine
import SwiftUI
import Testing
@testable import PySolApp

@Suite("San Francisco live table capture")
@MainActor
struct SanFranciscoLiveCaptureTests {
    @Test("Capture the live San Francisco table")
    func capture() async throws {
        guard let out = ProcessInfo.processInfo.environment["PYSOL_CAPTURE_DIR"], !out.isEmpty else { return }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pysol-sf-cap-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        guard model.hasSanFranciscoDeck else { return }
        model.selectCardset(AppearanceID.sanFranciscoClassic)
        model.selectGame("klondike")
        let window = NSWindow(
            contentRect: NSRect(x: 40, y: 60, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
        window.setContentSize(NSSize(width: 1200, height: 800))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(1500))

        let renderer = try #require(MetalTableSupport.renderer)
        func shot(_ name: String) throws {
            let scene = model.metalBridge.scene
            let atlas = try #require(renderer.cardAtlas(
                cardsetID: AppearanceID.sanFranciscoClassic, cardset: nil, classicDeckURL: nil,
                sanFranciscoDeckURL: model.sanFranciscoDeckURL, art: CardArt(), theme: model.theme, backingScale: 2
            ))
            let size = CGSize(width: 1100, height: 760)
            let uniforms = FeltUniforms.make(theme: model.theme, tile: nil, tileTexture: nil, scale: .tile, viewportPoints: size, pixelsPerPoint: 2)
            let cg = try #require(renderer.renderCGImage(
                uniforms: uniforms, tile: nil, slots: scene.slots, slotGlyphs: scene.slotGlyphs,
                cards: scene.cards, pileBadges: scene.pileBadges, cardAtlas: atlas, canvasOrigin: .zero,
                contentClipPixels: nil, pixelWidth: 2200, pixelHeight: 1520, glass: scene.glassAppearance
            ))
            try savePNG(cg, name)
        }
        func savePNG(_ cg: CGImage, _ name: String) throws {
            let url = URL(fileURLWithPath: out).appendingPathComponent(name)
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, cg, nil)
                CGImageDestinationFinalize(dest)
            }
        }
        if let glow = ProcessInfo.processInfo.environment["PYSOL_CAPTURE_GLOW"] {
            if let g = SanFranciscoGlowColor(rawValue: glow) { model.setSanFranciscoGlow(g) }
        }
        if ProcessInfo.processInfo.environment["PYSOL_CAPTURE_RT_OFF"] == "1" {
            model.setSanFranciscoRayTracing(false)
        }
        for _ in 0..<2 {
            model.dealStock()
            try await Task.sleep(for: .milliseconds(1600))
        }
        try await Task.sleep(for: .milliseconds(500))
        try shot("live-table.png")
        model.dealStock()
        try await Task.sleep(for: .milliseconds(Int(ProcessInfo.processInfo.environment["PYSOL_CAPTURE_FLIGHT_MS"] ?? "250") ?? 250))
        try shot("live-flight.png")
        try await Task.sleep(for: .milliseconds(1600))
    }
}
