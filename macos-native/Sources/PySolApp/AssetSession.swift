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
    private var cachedPlayers: [URL: AVAudioPlayer] = [:]
    private var lastPlayed: [String: URL] = [:]
    private var lastPlayTime: [String: CFAbsoluteTime] = [:]

    func use(_ bank: SoundBank) {
        var next: [String: URL] = [:]
        for (name, path) in bank.files {
            next[name] = URL(fileURLWithPath: path)
        }
        files = next
        cachedPlayers.removeAll()
    }

    func useCasino(_ directory: URL?) {
        guard let directory else {
            variations = [:]
            cachedPlayers.removeAll()
            return
        }
        variations = CasinoSounds.variations(in: directory)
        cachedPlayers.removeAll()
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
        } else if let created = try? AVAudioPlayer(contentsOf: url) {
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
