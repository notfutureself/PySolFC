import AppKit
import ImageIO
import AVFoundation
import PySolEngine

/// Loads card faces, backs, and table tiles the first time they are drawn, with a bounded LRU cache.
@MainActor
final class CardArt {
    static let defaultMaxCachedImages = 80
    let maxCachedImages: Int
    private var images: [String: NSImage] = [:]
    private var accessOrder: [String] = []
    private var missing: Set<String> = []

    init(maxCachedImages: Int = CardArt.defaultMaxCachedImages) {
        self.maxCachedImages = max(1, maxCachedImages)
    }

    var cachedCount: Int { images.count }

    func clear() {
        images.removeAll()
        accessOrder.removeAll()
        missing.removeAll()
    }

    /// External art above these limits is ignored instead of decoded, so a giant file dropped in a
    /// discovered data folder cannot exhaust memory. Real cardsets and tiles are far smaller.
    static let maxImageFileBytes = 50 * 1024 * 1024
    static let maxImagePixels = 8192

    static func isAcceptableImage(at url: URL) -> Bool {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
        guard size <= maxImageFileBytes else { return false }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
        guard CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int else { return false }
        return width <= maxImagePixels && height <= maxImagePixels
    }

    func image(at url: URL) -> NSImage? {
        let path = url.path
        if let cached = images[path] {
            if let idx = accessOrder.firstIndex(of: path) {
                accessOrder.remove(at: idx)
            }
            accessOrder.append(path)
            return cached
        }
        if missing.contains(path) { return nil }
        guard Self.isAcceptableImage(at: url) else {
            missing.insert(path)
            return nil
        }
        guard let image = NSImage(contentsOf: url), image.isValid, image.size.width > 0 else {
            missing.insert(path)
            return nil
        }
        images[path] = image
        accessOrder.append(path)
        while accessOrder.count > maxCachedImages {
            let evicted = accessOrder.removeFirst()
            images.removeValue(forKey: evicted)
        }
        return image
    }
}

/// Plays an optional sample from `data/sound`, or a Kenney card clip when the Casino set is selected.
/// Missing files and a disabled switch stay silent. Card events pick among a few variations.
/// The win clip stays on the original bank in both sets.
@MainActor
final class SoundBoard {
    var enabled = true
    /// Casino uses the Kenney variations. Classic uses the original files for every event.
    var usesCasino = true
    var files: [String: URL] = [:]
    var variations: [String: [URL]] = [:]
    private var player: AVAudioPlayer?
    private var cachedPlayers: [URL: AVAudioPlayer] = [:]
    private var lastPlayed: [String: URL] = [:]
    private var lastPlayTime: [String: CFAbsoluteTime] = [:]

    /// Stops the current clip and forgets the player that was playing it.
    func stopPlayback() {
        player?.stop()
        player = nil
    }

    func use(_ bank: SoundBank) {
        var next: [String: URL] = [:]
        for (name, path) in bank.files {
            next[name] = URL(fileURLWithPath: path)
        }
        files = next
        cachedPlayers.removeAll()
        stopPlayback()
    }

    func useCasino(_ directory: URL?) {
        guard let directory else {
            variations = [:]
            cachedPlayers.removeAll()
            stopPlayback()
            return
        }
        variations = CasinoSounds.variations(in: directory)
        cachedPlayers.removeAll()
        stopPlayback()
    }

    func play(_ name: String) {
        guard enabled, let url = url(for: name) else { return }
        let now = CFAbsoluteTimeGetCurrent()
        // Throttle rapid repeat bursts (e.g. holding Cmd+Z) so CoreAudio never stalls the main thread.
        if let prev = lastPlayTime[name], now - prev < 0.055 {
            lastPlayed[name] = url
            return
        }
        lastPlayTime[name] = now
        let next: AVAudioPlayer
        if let cached = cachedPlayers[url] {
            next = cached
            next.currentTime = 0
        } else if Self.isAcceptableSound(at: url), let created = try? AVAudioPlayer(contentsOf: url) {
            created.prepareToPlay()
            cachedPlayers[url] = created
            next = created
        } else {
            return
        }
        if player !== next {
            player?.stop()
        }
        player = next
        lastPlayed[name] = url
        next.play()
    }

    static let maxSoundFileBytes = 20 * 1024 * 1024

    static func isAcceptableSound(at url: URL) -> Bool {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
        return size <= maxSoundFileBytes
    }

    /// The clip that would play next, without starting it. Tests read this.
    func url(for name: String) -> URL? {
        if usesCasino, let choices = variations[name], !choices.isEmpty {
            if choices.count == 1 { return choices[0] }
            let previous = lastPlayed[name]
            let pool = choices.filter { $0 != previous }
            return (pool.isEmpty ? choices : pool).randomElement()
        }
        return files[name]
    }
}
