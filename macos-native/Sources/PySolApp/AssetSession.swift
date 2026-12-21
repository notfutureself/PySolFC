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
    private var lastPlayed: [String: URL] = [:]

    func use(_ bank: SoundBank) {
        var next: [String: URL] = [:]
        for (name, path) in bank.files {
            next[name] = URL(fileURLWithPath: path)
        }
        files = next
    }

    func useCasino(_ directory: URL?) {
        guard let directory else {
            variations = [:]
            return
        }
        variations = CasinoSounds.variations(in: directory)
    }

    func play(_ name: String) {
        guard enabled, let url = url(for: name) else { return }
        guard let next = try? AVAudioPlayer(contentsOf: url) else { return }
        player = next
        lastPlayed[name] = url
        next.play()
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
