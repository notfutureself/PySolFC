import SwiftUI
import AppKit
import Metal
import PySolEngine
import QuartzCore
import simd

/// Where the shader library came from. Tests check both paths.
enum MetalLibrarySource: Equatable, Sendable {
    /// default.metallib compiled by scripts/build-app.sh into the app bundle.
    case bundledMetallib
    /// Runtime compile of the shader source, used by swift run and swift test.
    case runtimeSource
}

enum MetalTableError: Error, CustomStringConvertible {
    case noDevice
    case noLibrary(String)
    case missingFunction(String)

    var description: String {
        switch self {
        case .noDevice: "No Metal device"
        case .noLibrary(let why): "Metal library unavailable: \(why)"
        case .missingFunction(let name): "Metal function missing: \(name)"
        }
    }
}

/// Loads the table shaders: the bundled default.metallib first, then a runtime compile of
/// the .metal source that SwiftPM copies next to the binary (SwiftPM does not compile Metal).
enum MetalLibraryLoader {
    static let sourceFileName = "CardTableShaders.metal"

    static func load(device: MTLDevice, bundles: [Bundle]? = nil) throws -> (MTLLibrary, MetalLibrarySource) {
        let candidates = bundles ?? defaultBundles()
        for bundle in candidates {
            if bundle.url(forResource: "default", withExtension: "metallib") != nil,
               let library = try? device.makeDefaultLibrary(bundle: bundle),
               library.functionNames.contains("cardFragment") {
                return (library, .bundledMetallib)
            }
        }
        if let library = device.makeDefaultLibrary(), library.functionNames.contains("cardFragment") {
            return (library, .bundledMetallib)
        }
        guard let sourceURL = shaderSourceURL(in: candidates) else {
            throw MetalTableError.noLibrary("no default.metallib and no \(sourceFileName)")
        }
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        do {
            let library = try device.makeLibrary(source: source, options: nil)
            return (library, .runtimeSource)
        } catch {
            throw MetalTableError.noLibrary(String(describing: error))
        }
    }

    static func defaultBundles() -> [Bundle] {
        var bundles: [Bundle] = [Bundle.main]
        if let module = resourceBundle() { bundles.append(module) }
        let roots = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()].compactMap { $0 }
        for root in roots {
            let items = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.pathExtension == "bundle" {
                if let b = Bundle(url: item) { bundles.append(b) }
            }
        }
        return bundles
    }

    static func resourceBundle() -> Bundle? {
        let name = "PySolNative_PySolApp.bundle"
        let roots = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle.main.executableURL?.deletingLastPathComponent()].compactMap { $0 }
        for root in roots {
            let url = root.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path), let b = Bundle(url: url) { return b }
        }
        return nil
    }

    static func shaderSourceURL(in bundles: [Bundle]) -> URL? {
        for bundle in bundles {
            if let url = bundle.url(forResource: "CardTableShaders", withExtension: "metal") { return url }
        }
        // The source-tree fallback is only for development runs. Release builds ship default.metallib,
        // and leaving #filePath out of them keeps the build machine path out of the binary.
        #if DEBUG
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let dev = here.appendingPathComponent("Shaders/\(sourceFileName)")
        return FileManager.default.fileExists(atPath: dev.path) ? dev : nil
        #else
        return nil
        #endif
    }
}

/// Draws the entire table in a single Metal render pass:
/// 1) procedural felt background (or table image),
/// 2) SDF empty pile slots with optional highlight rings,
/// 3) empty-slot glyphs (foundation suit, stock recycle arrow, free-cell dot),
/// 4) stationary playing cards in one instanced draw call using a mipmapped texture2d_array
///    and analytical Gaussian rounded-rectangle soft shadows,
/// 5) pile count badges on stationary piles,
/// 6) dragged and flying cards with their shadows, above every stationary decorator.
@MainActor
final class MetalTableRenderer {
    let device: MTLDevice
    let librarySource: MetalLibrarySource
    let commandQueue: MTLCommandQueue
    let feltPipeline: MTLRenderPipelineState
    let slotPipeline: MTLRenderPipelineState
    let cardPipeline: MTLRenderPipelineState
    let decoratorPipeline: MTLRenderPipelineState
    let decoratorAtlas: TableDecoratorAtlas
    private let clampSampler: MTLSamplerState
    private let repeatSampler: MTLSamplerState
    private let cardSampler: MTLSamplerState
    static let maxCachedTiles = 4
    private var tileCache: [ObjectIdentifier: (NSImage, MTLTexture)] = [:]
    private var tileCacheOrder: [ObjectIdentifier] = []
    private var cachedAtlas: CardTextureAtlas?

    /// Reusable triple-buffered GPU storage for CardInstance arrays, eliminating per-frame
    /// device.makeBuffer allocations when >= 37 cards exceed Metal's 4096 B setVertexBytes cap.
    private var cardInstanceBuffers: [MTLBuffer?] = [nil, nil, nil]
    private var cardBufferSlot = 0
    private var stationaryScratch: [CardInstance] = []
    private var movingScratch: [CardInstance] = []

    /// Diagnostic counters inspected by unit tests.
    private(set) var cardInstanceBufferAllocations = 0
    private(set) var fullAtlasBuildCount = 0
    private(set) var backOnlyAtlasUpdateCount = 0

    /// Number of table textures currently cached. Tests read this.
    var tileCacheCount: Int { tileCache.count }
    /// 1x1 transparent placeholder bound when there is no table image.
    private let emptyTexture: MTLTexture

    static let pixelFormat: MTLPixelFormat = .bgra8Unorm_srgb

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device else { throw MetalTableError.noDevice }
        guard let queue = device.makeCommandQueue() else { throw MetalTableError.noDevice }
        self.device = device
        self.commandQueue = queue
        let (library, source) = try MetalLibraryLoader.load(device: device)
        self.librarySource = source

        func pipeline(vertex: String, fragment: String, blend: Bool) throws -> MTLRenderPipelineState {
            guard let v = library.makeFunction(name: vertex) else { throw MetalTableError.missingFunction(vertex) }
            guard let f = library.makeFunction(name: fragment) else { throw MetalTableError.missingFunction(fragment) }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = v
            d.fragmentFunction = f
            let c = d.colorAttachments[0]!
            c.pixelFormat = Self.pixelFormat
            if blend {
                c.isBlendingEnabled = true
                c.rgbBlendOperation = .add
                c.alphaBlendOperation = .add
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        feltPipeline = try pipeline(vertex: "feltVertex", fragment: "feltFragment", blend: false)
        slotPipeline = try pipeline(vertex: "slotVertex", fragment: "slotFragment", blend: true)
        cardPipeline = try pipeline(vertex: "cardVertex", fragment: "cardFragment", blend: true)
        decoratorPipeline = try pipeline(vertex: "decoratorVertex", fragment: "decoratorFragment", blend: true)
        decoratorAtlas = TableDecoratorAtlas(device: device)

        let clamp = MTLSamplerDescriptor()
        clamp.minFilter = .linear
        clamp.magFilter = .linear
        clamp.mipFilter = .linear
        clamp.sAddressMode = .clampToEdge
        clamp.tAddressMode = .clampToEdge
        guard let cs = device.makeSamplerState(descriptor: clamp) else { throw MetalTableError.noDevice }
        clampSampler = cs

        let rep = MTLSamplerDescriptor()
        rep.minFilter = .linear
        rep.magFilter = .linear
        rep.mipFilter = .linear
        rep.sAddressMode = .repeat
        rep.tAddressMode = .repeat
        guard let rs = device.makeSamplerState(descriptor: rep) else { throw MetalTableError.noDevice }
        repeatSampler = rs

        let cardSamp = MTLSamplerDescriptor()
        cardSamp.minFilter = .linear
        cardSamp.magFilter = .linear
        cardSamp.mipFilter = .linear
        cardSamp.maxAnisotropy = 8
        cardSamp.sAddressMode = .clampToEdge
        cardSamp.tAddressMode = .clampToEdge
        guard let cardS = device.makeSamplerState(descriptor: cardSamp) else { throw MetalTableError.noDevice }
        cardSampler = cardS

        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: 1, height: 1, mipmapped: false)
        td.usage = .shaderRead
        guard let empty = device.makeTexture(descriptor: td) else { throw MetalTableError.noDevice }
        var zero: [UInt8] = [0, 0, 0, 0]
        empty.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 4)
        emptyTexture = empty
    }

    /// Returns the cached card texture2d_array for the active cardset, rebuilding only when the
    /// cardset, themed card back, or Retina backing scale changes.
    func cardAtlas(
        cardsetID: String,
        cardset: CardsetInfo?,
        classicDeckURL: URL?,
        art: CardArt,
        theme: FeltTheme,
        backingScale: CGFloat
    ) -> CardTextureAtlas? {
        let key = CardTextureAtlas.cacheKey(
            cardsetID: cardsetID,
            cardset: cardset,
            theme: theme,
            backingScale: backingScale
        )
        if let cachedAtlas {
            if cachedAtlas.key == key {
                return cachedAtlas
            }
            if cachedAtlas.key.cardsetID == key.cardsetID,
               cachedAtlas.key.backingScale == key.backingScale,
               let updated = cachedAtlas.updateBack(
                   commandQueue: commandQueue,
                   cardsetID: cardsetID,
                   cardset: cardset,
                   classicDeckURL: classicDeckURL,
                   art: art,
                   theme: theme,
                   backingScale: backingScale
               ) {
                self.cachedAtlas = updated
                backOnlyAtlasUpdateCount += 1
                return updated
            }
        }
        let built = CardTextureAtlas.build(
            device: device,
            commandQueue: commandQueue,
            cardsetID: cardsetID,
            cardset: cardset,
            classicDeckURL: classicDeckURL,
            art: art,
            theme: theme,
            backingScale: backingScale
        )
        if let built {
            cachedAtlas = built
            fullAtlasBuildCount += 1
        }
        return built
    }

    /// GPU texture for a table image, cached per NSImage instance with an LRU cap.
    func texture(for image: NSImage?) -> MTLTexture? {
        guard let image else { return nil }
        let key = ObjectIdentifier(image)
        if let cached = tileCache[key], cached.0 === image {
            if let idx = tileCacheOrder.firstIndex(of: key) {
                tileCacheOrder.remove(at: idx)
            }
            tileCacheOrder.append(key)
            return cached.1
        }
        var rect = CGRect(origin: .zero, size: image.size)
        guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let width = cg.width, height = cg.height
        guard width > 0, height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: width, height: height, mipmapped: true)
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let loaded = device.makeTexture(descriptor: d) else { return nil }
        loaded.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        if loaded.mipmapLevelCount > 1, let buffer = commandQueue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: loaded)
            blit.endEncoding()
            buffer.commit()
        }
        tileCache[key] = (image, loaded)
        if let idx = tileCacheOrder.firstIndex(of: key) {
            tileCacheOrder.remove(at: idx)
        }
        tileCacheOrder.append(key)
        while tileCacheOrder.count > Self.maxCachedTiles {
            let evicted = tileCacheOrder.removeFirst()
            tileCache.removeValue(forKey: evicted)
        }
        return loaded
    }

    /// Encodes felt, empty slots, and all visible cards in a single render pass.
    func encode(
        into target: MTLTexture,
        commandBuffer: MTLCommandBuffer,
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance] = [],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance] = [],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas? = nil,
        viewportPoints: CGSize,
        canvasOrigin: SIMD2<Float> = .zero,
        contentClipPixels: MTLScissorRect? = nil
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        // The felt covers every pixel, so the previous contents are never read.
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }

        var u = uniforms
        encoder.setRenderPipelineState(feltPipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<FeltUniforms>.stride, index: 0)
        encoder.setFragmentTexture(tile ?? emptyTexture, index: 0)
        encoder.setFragmentSamplerState(u.tileMode == FeltTileMode.tile.rawValue ? repeatSampler : clampSampler, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if let clip = clampedScissor(contentClipPixels, width: target.width, height: target.height) {
            encoder.setScissorRect(clip)
        }

        var xform = TableTransform(
            viewportSize: SIMD2(Float(viewportPoints.width), Float(viewportPoints.height)),
            canvasOrigin: canvasOrigin
        )

        if !slots.isEmpty {
            let slotBytes = MemoryLayout<SlotInstance>.stride * slots.count
            encoder.setRenderPipelineState(slotPipeline)
            if slotBytes <= 4096 {
                var list = slots
                encoder.setVertexBytes(&list, length: slotBytes, index: 0)
            } else if let buf = device.makeBuffer(bytes: slots, length: slotBytes, options: .storageModeShared) {
                encoder.setVertexBuffer(buf, offset: 0, index: 0)
            }
            encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: slots.count)
        }

        let backingScale = Int(max(u.pixelsPerPoint, 1).rounded())

        // Empty-slot glyphs sit on the felt and slots, under every card.
        drawDecorators(slotGlyphs, encoder: encoder, xform: &xform, backingScale: backingScale, canvasOrigin: canvasOrigin)

        // Stationary cards first, then badges, then dragged/flying cards. Partition in one pass
        // into reusable scratch arrays and upload both ranges into one ring-buffered MTLBuffer.
        stationaryScratch.removeAll(keepingCapacity: true)
        movingScratch.removeAll(keepingCapacity: true)
        for card in cards {
            if (card.flags & CardInstance.flagMoving) == 0 {
                stationaryScratch.append(card)
            } else {
                movingScratch.append(card)
            }
        }
        let stride = MemoryLayout<CardInstance>.stride
        let stationaryCount = stationaryScratch.count
        let movingCount = movingScratch.count
        let totalCount = stationaryCount + movingCount
        let totalBytes = totalCount * stride
        let frameBuffer: MTLBuffer? = (totalBytes > 0 && cardAtlas != nil) ? acquireCardInstanceBuffer(bytes: totalBytes) : nil
        if let frameBuffer {
            let base = frameBuffer.contents()
            if stationaryCount > 0 {
                stationaryScratch.withUnsafeBytes { raw in
                    if let src = raw.baseAddress {
                        memcpy(base, src, stationaryCount * stride)
                    }
                }
            }
            if movingCount > 0 {
                movingScratch.withUnsafeBytes { raw in
                    if let src = raw.baseAddress {
                        memcpy(base.advanced(by: stationaryCount * stride), src, movingCount * stride)
                    }
                }
            }
        }

        if let frameBuffer, stationaryCount > 0, let cardAtlas {
            drawCards(buffer: frameBuffer, offset: 0, count: stationaryCount, encoder: encoder, xform: &xform, cardAtlas: cardAtlas)
        }
        drawDecorators(pileBadges, encoder: encoder, xform: &xform, backingScale: backingScale, canvasOrigin: canvasOrigin)
        if let frameBuffer, movingCount > 0, let cardAtlas {
            drawCards(buffer: frameBuffer, offset: stationaryCount * stride, count: movingCount, encoder: encoder, xform: &xform, cardAtlas: cardAtlas)
        }

        encoder.endEncoding()
    }

    private func acquireCardInstanceBuffer(bytes: Int) -> MTLBuffer? {
        let slot = cardBufferSlot
        cardBufferSlot = (cardBufferSlot + 1) % cardInstanceBuffers.count
        if let existing = cardInstanceBuffers[slot], existing.length >= bytes {
            return existing
        }
        // Round up to at least 16 KB (enough for >140 cards) so growth happens at most once.
        let capacity = max(16_384, ((bytes + 4095) / 4096) * 4096)
        guard let created = device.makeBuffer(length: capacity, options: .storageModeShared) else {
            return nil
        }
        cardInstanceBuffers[slot] = created
        cardInstanceBufferAllocations += 1
        return created
    }

    private func drawCards(
        buffer: MTLBuffer,
        offset: Int,
        count: Int,
        encoder: MTLRenderCommandEncoder,
        xform: inout TableTransform,
        cardAtlas: CardTextureAtlas
    ) {
        encoder.setRenderPipelineState(cardPipeline)
        encoder.setVertexBuffer(buffer, offset: offset, index: 0)
        encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
        encoder.setFragmentTexture(cardAtlas.texture, index: 0)
        encoder.setFragmentSamplerState(cardSampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
    }

    private func drawDecorators(
        _ decorators: [TableDecorator],
        encoder: MTLRenderCommandEncoder,
        xform: inout TableTransform,
        backingScale: Int,
        canvasOrigin: SIMD2<Float>
    ) {
        guard let packed = decoratorAtlas.pack(decorators, backingScale: backingScale, canvasOrigin: canvasOrigin) else { return }
        let bytes = MemoryLayout<DecoratorInstance>.stride * packed.instances.count
        encoder.setRenderPipelineState(decoratorPipeline)
        if bytes <= 4096 {
            var list = packed.instances
            encoder.setVertexBytes(&list, length: bytes, index: 0)
        } else if let buf = device.makeBuffer(bytes: packed.instances, length: bytes, options: .storageModeShared) {
            encoder.setVertexBuffer(buf, offset: 0, index: 0)
        }
        encoder.setVertexBytes(&xform, length: MemoryLayout<TableTransform>.stride, index: 1)
        encoder.setFragmentTexture(packed.texture, index: 0)
        encoder.setFragmentSamplerState(clampSampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: packed.instances.count)
    }

    private func clampedScissor(_ rect: MTLScissorRect?, width: Int, height: Int) -> MTLScissorRect? {
        guard let rect, width > 0, height > 0 else { return nil }
        let x = min(max(rect.x, 0), width - 1)
        let y = min(max(rect.y, 0), height - 1)
        let w = min(max(rect.width, 0), width - x)
        let h = min(max(rect.height, 0), height - y)
        guard w > 0, h > 0 else { return nil }
        return MTLScissorRect(x: x, y: y, width: w, height: h)
    }

    /// Offscreen render used by tests and software snapshots. Returns BGRA8 bytes, sRGB-encoded.
    func renderOffscreen(
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance] = [],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance] = [],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas? = nil,
        canvasOrigin: SIMD2<Float> = .zero,
        contentClipPixels: MTLScissorRect? = nil,
        pixelWidth: Int,
        pixelHeight: Int
    ) -> [UInt8]? {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.pixelFormat, width: pixelWidth, height: pixelHeight, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]
        td.storageMode = .shared
        guard let target = device.makeTexture(descriptor: td),
              let buffer = commandQueue.makeCommandBuffer() else { return nil }
        let points = CGSize(
            width: CGFloat(pixelWidth) / CGFloat(max(uniforms.pixelsPerPoint, 1)),
            height: CGFloat(pixelHeight) / CGFloat(max(uniforms.pixelsPerPoint, 1))
        )
        encode(
            into: target,
            commandBuffer: buffer,
            uniforms: uniforms,
            tile: tile,
            slots: slots,
            slotGlyphs: slotGlyphs,
            cards: cards,
            pileBadges: pileBadges,
            cardAtlas: cardAtlas,
            viewportPoints: points,
            canvasOrigin: canvasOrigin,
            contentClipPixels: contentClipPixels
        )
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: pixelWidth * 4, from: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight), mipmapLevel: 0)
        }
        return bytes
    }

    /// Renders an offscreen Metal frame into a CGImage for AppKit cacheDisplay snapshots.
    func renderCGImage(
        uniforms: FeltUniforms,
        tile: MTLTexture?,
        slots: [SlotInstance],
        slotGlyphs: [TableDecorator] = [],
        cards: [CardInstance],
        pileBadges: [TableDecorator] = [],
        cardAtlas: CardTextureAtlas?,
        canvasOrigin: SIMD2<Float>,
        contentClipPixels: MTLScissorRect?,
        pixelWidth: Int,
        pixelHeight: Int
    ) -> CGImage? {
        guard pixelWidth > 0, pixelHeight > 0,
              let bytes = renderOffscreen(
                  uniforms: uniforms,
                  tile: tile,
                  slots: slots,
                  slotGlyphs: slotGlyphs,
                  cards: cards,
                  pileBadges: pileBadges,
                  cardAtlas: cardAtlas,
                  canvasOrigin: canvasOrigin,
                  contentClipPixels: contentClipPixels,
                  pixelWidth: pixelWidth,
                  pixelHeight: pixelHeight
              ),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData) else {
            return nil
        }
        let bitmapInfo = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)
        return CGImage(
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: pixelWidth * 4,
            space: space,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}

// MARK: - Uniform mapping

extension FeltUniforms {
    /// Builds the felt uniforms from the same inputs FeltBackground receives.
    static func make(theme: FeltTheme, tile: NSImage?, tileTexture: MTLTexture?, scale: TileScale, viewportPoints: CGSize, pixelsPerPoint: CGFloat) -> FeltUniforms {
        var u = FeltUniforms()
        u.viewportSize = SIMD2(Float(viewportPoints.width), Float(viewportPoints.height))
        u.highlight = srgbComponents(theme.highlight)
        u.base = srgbComponents(theme.base)
        u.pixelsPerPoint = Float(pixelsPerPoint)
        if let tile, let tileTexture {
            u.tilePixelSize = SIMD2(Float(tileTexture.width), Float(tileTexture.height))
            u.tilePointSize = SIMD2(Float(tile.size.width), Float(tile.size.height))
            switch scale {
            case .tile: u.tileMode = FeltTileMode.tile.rawValue
            case .stretch: u.tileMode = FeltTileMode.stretch.rawValue
            case .aspect: u.tileMode = FeltTileMode.aspectFill.rawValue
            }
        } else {
            u.tileMode = FeltTileMode.none.rawValue
        }
        return u
    }

    /// sRGB-encoded components, as SwiftUI stores Color(red:green:blue:).
    static func srgbComponents(_ color: Color) -> SIMD4<Float> {
        let ns = NSColor(color)
        let c = ns.usingColorSpace(.sRGB) ?? ns
        return SIMD4(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent), Float(c.alphaComponent))
    }
}

