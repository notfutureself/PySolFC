import SwiftUI
import PySolEngine

/// Vector playing card. Suits, indices, and court frames are drawn in the canvas so they stay sharp on Retina displays.
struct CardFace: View {
    var card: Card
    var theme: FeltTheme
    var language: CatalogLanguage

    var body: some View {
        Canvas { context, size in
            let shape = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: CardMetrics.corner)
            context.clip(to: shape)
            if card.faceUp {
                drawFace(context: context, size: size)
            } else {
                drawBack(context: context, size: size)
            }
        }
        .frame(width: CardMetrics.width, height: CardMetrics.height)
        .accessibilityLabel(card.faceUp ? card.named(language) : StringCatalog.text("card.faceDown", language))
    }

    private var ink: Color {
        card.suit.isRed
            ? Color(red: 0.76, green: 0.09, blue: 0.16)
            : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    private func drawFace(context: GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(Path(rect), with: .color(Color(red: 0.99, green: 0.98, blue: 0.96)))
        context.stroke(
            Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: CardMetrics.corner),
            with: .color(Color.black.opacity(0.28)),
            lineWidth: 1
        )
        drawCorners(context: context, size: size)
        switch card.rank {
        case .jack, .queen, .king:
            drawCourt(context: context, size: size)
        default:
            drawPips(context: context, size: size)
        }
    }

    private func drawBack(context: GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(Path(rect), with: .color(theme.cardBack))
        let inner = rect.insetBy(dx: 7, dy: 7)
        context.stroke(
            Path(roundedRect: inner, cornerRadius: 6),
            with: .color(theme.cardBackInk.opacity(0.9)),
            lineWidth: 1.4
        )
        var dots = Path()
        let step: CGFloat = 12
        var y = inner.minY + 8
        var row = 0
        while y < inner.maxY - 6 {
            var x = inner.minX + 8 + (row.isMultiple(of: 2) ? 0 : step / 2)
            while x < inner.maxX - 6 {
                dots.addEllipse(in: CGRect(x: x, y: y, width: 3.2, height: 3.2))
                x += step
            }
            y += step
            row += 1
        }
        context.fill(dots, with: .color(theme.cardBackInk.opacity(0.38)))
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        var diamond = Path()
        diamond.move(to: CGPoint(x: center.x, y: center.y - 16))
        diamond.addLine(to: CGPoint(x: center.x + 12, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + 16))
        diamond.addLine(to: CGPoint(x: center.x - 12, y: center.y))
        diamond.closeSubpath()
        context.stroke(diamond, with: .color(theme.cardBackInk), lineWidth: 1.3)
    }

    private func drawCorners(context: GraphicsContext, size: CGSize) {
        let rankSize: CGFloat = card.rank == .ten ? 12 : 15
        let rank = Text(card.rank.symbol)
            .font(.system(size: rankSize, weight: .bold, design: .rounded))
            .foregroundColor(ink)
        let suit = Text(card.suit.symbol)
            .font(.system(size: 12))
            .foregroundColor(ink)
        // The suit under the rank sits below the tableau fan, so the top-right pip stays in the visible strip.
        let cornerSuit = Text(card.suit.symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(ink)
        let inset: CGFloat = 7
        context.draw(rank, at: CGPoint(x: inset, y: 5), anchor: .topLeading)
        context.draw(suit, at: CGPoint(x: inset, y: 21), anchor: .topLeading)
        context.draw(cornerSuit, at: CGPoint(x: size.width - inset, y: 5), anchor: .topTrailing)
        context.drawLayer { layer in
            layer.translateBy(x: size.width - inset, y: size.height - 5)
            layer.rotate(by: .degrees(180))
            layer.draw(rank, at: .zero, anchor: .topLeading)
            layer.draw(suit, at: CGPoint(x: 0, y: 16), anchor: .topLeading)
        }
        context.drawLayer { layer in
            layer.translateBy(x: inset, y: size.height - 5)
            layer.rotate(by: .degrees(180))
            layer.draw(cornerSuit, at: .zero, anchor: .topTrailing)
        }
    }

    private func drawCourt(context: GraphicsContext, size: CGSize) {
        let panel = CGRect(x: 16, y: 28, width: size.width - 32, height: size.height - 48)
        context.stroke(Path(roundedRect: panel, cornerRadius: 8), with: .color(ink), lineWidth: 1.4)
        context.stroke(
            Path(roundedRect: panel.insetBy(dx: 4, dy: 4), cornerRadius: 6),
            with: .color(ink.opacity(0.65)),
            lineWidth: 0.8
        )
        let mid = CGPoint(x: panel.midX, y: panel.midY)
        var diamond = Path()
        diamond.move(to: CGPoint(x: mid.x, y: panel.minY + 10))
        diamond.addLine(to: CGPoint(x: panel.maxX - 8, y: mid.y))
        diamond.addLine(to: CGPoint(x: mid.x, y: panel.maxY - 10))
        diamond.addLine(to: CGPoint(x: panel.minX + 8, y: mid.y))
        diamond.closeSubpath()
        context.fill(diamond, with: .color(ink.opacity(0.08)))
        context.stroke(diamond, with: .color(ink.opacity(0.55)), lineWidth: 0.8)
        let letter = Text(card.rank.symbol)
            .font(.system(size: 40, weight: .semibold, design: .serif))
            .foregroundColor(ink)
        let suit = Text(card.suit.symbol)
            .font(.system(size: 14))
            .foregroundColor(ink)
        context.draw(suit, at: CGPoint(x: mid.x, y: mid.y - 24), anchor: .center)
        context.draw(letter, at: mid, anchor: .center)
        context.draw(suit, at: CGPoint(x: mid.x, y: mid.y + 24), anchor: .center)
    }

    private func drawPips(context: GraphicsContext, size: CGSize) {
        let font: CGFloat = card.rank == .ace ? 42 : (card.rank == .ten ? 13 : 16)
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
