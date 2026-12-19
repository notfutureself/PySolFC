import SwiftUI

enum FeltTheme: String, CaseIterable, Identifiable, Sendable {
    case classicGreen
    case royalBlue
    case burgundy
    case slate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .classicGreen: "Classic Green"
        case .royalBlue: "Royal Blue"
        case .burgundy: "Burgundy"
        case .slate: "Slate"
        }
    }

    var localizationKey: String {
        switch self {
        case .classicGreen: "felt.classicGreen"
        case .royalBlue: "felt.royalBlue"
        case .burgundy: "felt.burgundy"
        case .slate: "felt.slate"
        }
    }

    var base: Color {
        switch self {
        case .classicGreen: Color(red: 0.04, green: 0.33, blue: 0.22)
        case .royalBlue: Color(red: 0.06, green: 0.16, blue: 0.36)
        case .burgundy: Color(red: 0.36, green: 0.07, blue: 0.12)
        case .slate: Color(red: 0.16, green: 0.18, blue: 0.22)
        }
    }

    var highlight: Color {
        switch self {
        case .classicGreen: Color(red: 0.13, green: 0.48, blue: 0.32)
        case .royalBlue: Color(red: 0.16, green: 0.34, blue: 0.60)
        case .burgundy: Color(red: 0.52, green: 0.14, blue: 0.20)
        case .slate: Color(red: 0.30, green: 0.34, blue: 0.40)
        }
    }

    var cardBack: Color {
        switch self {
        case .classicGreen: Color(red: 0.08, green: 0.20, blue: 0.40)
        case .royalBlue: Color(red: 0.42, green: 0.08, blue: 0.14)
        case .burgundy: Color(red: 0.08, green: 0.22, blue: 0.18)
        case .slate: Color(red: 0.05, green: 0.28, blue: 0.34)
        }
    }

    var cardBackInk: Color {
        Color.white
    }
}

enum CardMetrics {
    static let width: CGFloat = 86
    static let height: CGFloat = 120
    static let gap: CGFloat = 12
    static let margin: CGFloat = 20
    static let fanUp: CGFloat = 24
    static let fanDown: CGFloat = 12
    static let corner: CGFloat = 8
    static var size: CGSize { CGSize(width: width, height: height) }
    static var step: CGFloat { width + gap }
}

enum ClockFormat {
    static func string(seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
