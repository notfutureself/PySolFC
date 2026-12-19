import AppKit
import AVFoundation
import PySolEngine

/// Loads card faces, backs, and table tiles the first time they are drawn.
@MainActor
final class CardArt {
    private var images: [String: NSImage] = [:]
    private var missing: Set<String> = []

    func image(at url: URL) -> NSImage? {
        let path = url.path
        if let cached = images[path] { return cached }
        if missing.contains(path) { return nil }
        guard let image = NSImage(contentsOf: url), image.isValid, image.size.width > 0 else {
            missing.insert(path)
            return nil
        }
        images[path] = image
        return image
    }
}

/// Plays an optional sample from `data/sound`. Missing files and a disabled switch stay silent.
@MainActor
final class SoundBoard {
    var enabled = true
    var files: [String: URL] = [:]
    private var player: AVAudioPlayer?

    func use(_ bank: SoundBank) {
        var next: [String: URL] = [:]
        for (name, path) in bank.files {
            next[name] = URL(fileURLWithPath: path)
        }
        files = next
    }

    func play(_ name: String) {
        guard enabled, let url = files[name] else { return }
        guard let next = try? AVAudioPlayer(contentsOf: url) else { return }
        player = next
        next.play()
    }
}
