import Foundation

/// Native Apple Silicon engine for a selection of PySolFC solitaire games.
/// Rules follow `pysollib/games`. Numbered deals use this package's own generator.
public enum PySolNative {
    public static let engineVersion = "1.0.0"
    public static let targetTriple = "arm64-apple-macos14.0"
}
