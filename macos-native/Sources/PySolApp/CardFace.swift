import SwiftUI
import PySolEngine

/// Vector playing card. Suits, indices, and court frames are drawn in the canvas so they stay sharp on Retina displays.
struct CardFace: View {
    var card: Card
    var theme: FeltTheme
    var language: CatalogLanguage
    var metrics: CardMetrics

    var body: some View {
        Canvas { context, size in
            let scale = size.width > 1 ? size.width / CardMetrics.design.width : 1
            let shape = Path(
                roundedRect: CGRect(origin: .zero, size: size),
                cornerRadius: CardMetrics.design.corner * scale
            )
            context.clip(to: shape)
            if card.faceUp {
                drawFace(context: context, size: size, scale: scale)
            } else {
                drawBack(context: context, size: size, scale: scale)
            }
        }
        .frame(width: metrics.width, height: metrics.height)
        .accessibilityLabel(card.faceUp ? card.named(language) : StringCatalog.text("card.faceDown", language))
    }

    private var ink: Color {
        card.suit.isRed
            ? Color(red: 0.76, green: 0.09, blue: 0.16)
            : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    private func drawFace(context: GraphicsContext, size: CGSize, scale: CGFloat) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(Path(rect), with: .color(Color(red: 0.99, green: 0.98, blue: 0.96)))
        context.stroke(
            Path(roundedRect: rect.insetBy(dx: 0.5 * scale, dy: 0.5 * scale), cornerRadius: CardMetrics.design.corner * scale),
            with: .color(Color.black.opacity(0.28)),
            lineWidth: scale
        )
        drawCorners(context: context, size: size, scale: scale)
        switch card.rank {
        case .jack, .queen, .king:
            drawCourt(context: context, size: size, scale: scale)
        default:
            drawPips(context: context, size: size, scale: scale)
        }
    }

    private func drawBack(context: GraphicsContext, size: CGSize, scale: CGFloat) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(Path(rect), with: .color(theme.cardBack))
        let inner = rect.insetBy(dx: 7 * scale, dy: 7 * scale)
        context.stroke(
            Path(roundedRect: inner, cornerRadius: 6 * scale),
            with: .color(theme.cardBackInk.opacity(0.9)),
            lineWidth: 1.4 * scale
        )
        var dots = Path()
        let step: CGFloat = 12 * scale
        var y = inner.minY + 8 * scale
        var row = 0
        while y < inner.maxY - 6 * scale {
            var x = inner.minX + 8 * scale + (row.isMultiple(of: 2) ? 0 : step / 2)
            while x < inner.maxX - 6 * scale {
                dots.addEllipse(in: CGRect(x: x, y: y, width: 3.2 * scale, height: 3.2 * scale))
                x += step
            }
            y += step
            row += 1
        }
        context.fill(dots, with: .color(theme.cardBackInk.opacity(0.38)))
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        var diamond = Path()
        diamond.move(to: CGPoint(x: center.x, y: center.y - 16 * scale))
        diamond.addLine(to: CGPoint(x: center.x + 12 * scale, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + 16 * scale))
        diamond.addLine(to: CGPoint(x: center.x - 12 * scale, y: center.y))
        diamond.closeSubpath()
        context.stroke(diamond, with: .color(theme.cardBackInk), lineWidth: 1.3 * scale)
    }

    private func drawCorners(context: GraphicsContext, size: CGSize, scale: CGFloat) {
        let rankSize: CGFloat = (card.rank == .ten ? 12 : 15) * scale
        let rank = Text(card.rank.symbol)
            .font(.system(size: rankSize, weight: .bold, design: .rounded))
            .foregroundColor(ink)
        let suit = Text(card.suit.symbol)
            .font(.system(size: 12 * scale))
            .foregroundColor(ink)
        // The suit under the rank sits below the tableau fan, so the top-right pip stays in the visible strip.
        let cornerSuit = Text(card.suit.symbol)
            .font(.system(size: 15 * scale, weight: .bold))
            .foregroundColor(ink)
        let inset: CGFloat = 7 * scale
        context.draw(rank, at: CGPoint(x: inset, y: 5 * scale), anchor: .topLeading)
        context.draw(suit, at: CGPoint(x: inset, y: 21 * scale), anchor: .topLeading)
        context.draw(cornerSuit, at: CGPoint(x: size.width - inset, y: 5 * scale), anchor: .topTrailing)
        context.drawLayer { layer in
            layer.translateBy(x: size.width - inset, y: size.height - 5 * scale)
            layer.rotate(by: .degrees(180))
            layer.draw(rank, at: .zero, anchor: .topLeading)
            layer.draw(suit, at: CGPoint(x: 0, y: 16 * scale), anchor: .topLeading)
        }
        context.drawLayer { layer in
            layer.translateBy(x: inset, y: size.height - 5 * scale)
            layer.rotate(by: .degrees(180))
            layer.draw(cornerSuit, at: .zero, anchor: .topTrailing)
        }
    }

    private func drawCourt(context: GraphicsContext, size: CGSize, scale: CGFloat) {
        let panel = CGRect(x: 16 * scale, y: 28 * scale, width: size.width - 32 * scale, height: size.height - 48 * scale)
        context.stroke(Path(roundedRect: panel, cornerRadius: 8 * scale), with: .color(ink), lineWidth: 1.4 * scale)
        context.stroke(
            Path(roundedRect: panel.insetBy(dx: 4 * scale, dy: 4 * scale), cornerRadius: 6 * scale),
            with: .color(ink.opacity(0.65)),
            lineWidth: 0.8 * scale
        )
        let mid = CGPoint(x: panel.midX, y: panel.midY)
        var diamond = Path()
        diamond.move(to: CGPoint(x: mid.x, y: panel.minY + 10 * scale))
        diamond.addLine(to: CGPoint(x: panel.maxX - 8 * scale, y: mid.y))
        diamond.addLine(to: CGPoint(x: mid.x, y: panel.maxY - 10 * scale))
        diamond.addLine(to: CGPoint(x: panel.minX + 8 * scale, y: mid.y))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(ink.opacity(0.08)))
        context.stroke(diamond, with: .color(ink.opacity(0.55)), lineWidth: 0.8 * scale)
        let letter = Text(card.rank.symbol)
            .font(.system(size: 40 * scale, weight: .semibold, design: .serif))
            .foregroundColor(ink)
        let suit = Text(card.suit.symbol)
            .font(.system(size: 14 * scale))
            .foregroundColor(ink)
        context.draw(suit, at: CGPoint(x: mid.x, y: mid.y - 24 * scale), anchor: .center)
        context.draw(letter, at: mid, anchor: .center)
        context.draw(suit, at: CGPoint(x: mid.x, y: mid.y + 24 * scale), anchor: .center)
    }

    private func drawPips(context: GraphicsContext, size: CGSize, scale: CGFloat) {
        let font: CGFloat = (card.rank == .ace ? 42 : (card.rank == .ten ? 13 : 16)) * scale
        let symbol = Text(card.suit.symbol)
            .font(.system(size: font))
            .foregroundColor(ink)
        for pip in Self.pips(for: card.rank) {
            let point = CGPoint(x: pip.x * size.width, y: pip.y * size.height)
            if pip.inverted {
                context.drawLayer { layer in
                    layer.translateBy(x: point.x, y: point.y)
                    layer.rotate(by: .degrees(180))
                    layer.draw(symbol, at: .zero, anchor: .center)
                }
            } else {
                context.draw(symbol, at: point, anchor: .center)
            }
        }
    }

    private struct Pip {
        var x: CGFloat
        var y: CGFloat
        var inverted: Bool
    }

    private static func pips(for rank: Rank) -> [Pip] {
        func p(_ x: CGFloat, _ y: CGFloat, _ inverted: Bool = false) -> Pip {
            Pip(x: x, y: y, inverted: inverted)
        }
        switch rank {
        case .ace:
            return [p(0.50, 0.52)]
        case .two:
            return [p(0.50, 0.30), p(0.50, 0.74, true)]
        case .three:
            return [p(0.50, 0.30), p(0.50, 0.52), p(0.50, 0.74, true)]
        case .four:
            return [p(0.32, 0.30), p(0.68, 0.30), p(0.32, 0.74, true), p(0.68, 0.74, true)]
        case .five:
            return [p(0.32, 0.30), p(0.68, 0.30), p(0.50, 0.52), p(0.32, 0.74, true), p(0.68, 0.74, true)]
        case .six:
            return [p(0.32, 0.30), p(0.68, 0.30), p(0.32, 0.52), p(0.68, 0.52), p(0.32, 0.74, true), p(0.68, 0.74, true)]
        case .seven:
            return [
                p(0.32, 0.28), p(0.68, 0.28), p(0.50, 0.40),
                p(0.32, 0.52), p(0.68, 0.52), p(0.32, 0.74, true), p(0.68, 0.74, true)
            ]
        case .eight:
            return [
                p(0.32, 0.26), p(0.68, 0.26), p(0.32, 0.42), p(0.68, 0.42),
                p(0.32, 0.60, true), p(0.68, 0.60, true), p(0.32, 0.76, true), p(0.68, 0.76, true)
            ]
        case .nine:
            return [
                p(0.32, 0.26), p(0.68, 0.26), p(0.32, 0.40), p(0.68, 0.40), p(0.50, 0.52),
                p(0.32, 0.64, true), p(0.68, 0.64, true), p(0.32, 0.78, true), p(0.68, 0.78, true)
            ]
        case .ten:
            return [
                p(0.32, 0.24), p(0.68, 0.24), p(0.50, 0.34), p(0.32, 0.44), p(0.68, 0.44),
                p(0.32, 0.60, true), p(0.68, 0.60, true), p(0.50, 0.70, true),
                p(0.32, 0.80, true), p(0.68, 0.80, true)
            ]
        case .jack, .queen, .king:
            return []
        }
    }
}
