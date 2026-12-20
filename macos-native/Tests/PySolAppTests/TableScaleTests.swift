import CoreGraphics
import Testing
import PySolEngine
@testable import PySolApp

@Test func largerAreaUsesLargerCards() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let windowed = TableGeometry.fitted(game: game, area: CGSize(width: 950, height: 700))
    let full = TableGeometry.fitted(game: game, area: CGSize(width: 1450, height: 900))
    #expect(full.metrics.width > windowed.metrics.width)
    #expect(full.metrics.height > windowed.metrics.height)
    #expect(full.metrics.fanUp > windowed.metrics.fanUp)
    #expect(full.metrics.gap > windowed.metrics.gap)
    #expect(full.metrics.width > CardMetrics.design.width)
}

@Test func narrowAreaFitsEveryColumn() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let area = CGSize(width: 860, height: 640)
    let fitted = TableGeometry.fitted(game: game, area: area)
    #expect(fitted.metrics.width < CardMetrics.design.width)
    #expect(fitted.metrics.width > CardMetrics.minimumWidth)
    #expect(fitted.size.width <= area.width)
    let rightEdge = try #require(fitted.cards.map(\.rect.maxX).max())
    #expect(rightEdge <= area.width)
    let columns = Set(fitted.cards.filter { game.layout.tableau.contains($0.pile) }.map(\.pile))
    #expect(columns.count == game.layout.tableau.count)
}

@Test func unreadablySmallScaleScrollsInstead() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let area = CGSize(width: 480, height: 360)
    let fitted = TableGeometry.fitted(game: game, area: area)
    #expect(abs(fitted.metrics.width - CardMetrics.minimumWidth) < 0.05)
    #expect(fitted.size.width > area.width)
}

@Test func cardAspectRatioAndCascadeStayProportional() throws {
    let game = try #require(GameCatalog.make(id: "double-russian-solitaire", dealNumber: 1))
    let fitted = TableGeometry.fitted(game: game, area: CGSize(width: 1450, height: 900))
    let designRatio = CardMetrics.design.width / CardMetrics.design.height
    #expect(abs(fitted.metrics.width / fitted.metrics.height - designRatio) < 0.000_1)
    #expect(abs(fitted.metrics.fanUp / fitted.metrics.width - CardMetrics.design.fanUp / CardMetrics.design.width) < 0.000_1)
    #expect(abs(fitted.metrics.fanDown / fitted.metrics.height - CardMetrics.design.fanDown / CardMetrics.design.height) < 0.000_1)
    #expect(abs(fitted.metrics.gap / fitted.metrics.width - CardMetrics.design.gap / CardMetrics.design.width) < 0.000_1)

    let design = TableGeometry.build(game: game, metrics: .design)
    let pile = try #require(game.layout.tableau.first { pile in
        design.cards.filter { $0.pile == pile }.count >= 3
    })
    let designStep = try cascadeStep(in: design, pile: pile)
    let fittedStep = try cascadeStep(in: fitted, pile: pile)
    #expect(abs(fittedStep / designStep - fitted.metrics.scale) < 0.01)
}

@Test func scaledLayoutsMatchTheDesignProportions() throws {
    let area = CGSize(width: 1280, height: 820)
    for id in ["klondike", "freecell", "spider-4", "double-russian-solitaire", "pyramid", "tripeaks", "clock", "accordion", "montana", "royal-marriage"] {
        let game = try #require(GameCatalog.make(id: id, dealNumber: 1))
        let design = TableGeometry.build(game: game, metrics: .design)
        let fitted = TableGeometry.fitted(game: game, area: area)
        let scale = fitted.metrics.scale
        #expect(abs(fitted.metrics.width / fitted.metrics.height - CardMetrics.design.width / CardMetrics.design.height) < 0.000_1)
        #expect(abs(fitted.size.width - design.size.width * scale) < 0.75, "board width \(id)")
        #expect(abs(fitted.size.height - design.size.height * scale) < 0.75, "board height \(id)")
        for card in design.cards {
            let scaled = try #require(fitted.cards.first { $0.cardID == card.cardID })
            #expect(abs(scaled.rect.minX - card.rect.minX * scale) < 0.75, "x \(id) card \(card.cardID)")
            #expect(abs(scaled.rect.minY - card.rect.minY * scale) < 0.75, "y \(id) card \(card.cardID)")
            #expect(abs(scaled.rect.width - card.rect.width * scale) < 0.75, "w \(id)")
            #expect(abs(scaled.rect.height - card.rect.height * scale) < 0.75, "h \(id)")
        }
        if fitted.metrics.width > CardMetrics.minimumWidth + 0.5 {
            #expect(fitted.size.width <= area.width + 0.5, "fit width \(id)")
            #expect(fitted.size.height <= area.height + 0.5, "fit height \(id)")
        }
    }
}

@Test func tallerBasisKeepsCardsFromGrowingWithoutBound() throws {
    let game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
    let area = CGSize(width: 2000, height: 700)
    let low = TableGeometry.fitted(game: game, area: area, basisHeight: 400)
    let high = TableGeometry.fitted(game: game, area: area, basisHeight: 800)
    #expect(low.metrics.width > high.metrics.width)
    #expect(abs(low.metrics.width / low.metrics.height - high.metrics.width / high.metrics.height) < 0.000_1)
}

@Test func openingSidebarUsesTheVisibleColumnWhileItStillOverhangs() {
    let wide = TableColumnSpan(visibleWidth: 1200, columnWidth: 1200)
    #expect(wide.layoutWidth(proposed: 1200) == 1200)

    // The column keeps its old width and slides right. SwiftUI still proposes 1200.
    let mid = TableColumnSpan(visibleWidth: 980, columnWidth: 1200)
    #expect(mid.layoutWidth(proposed: 1200) == 980)
    let almost = TableColumnSpan(visibleWidth: 960, columnWidth: 1200)
    #expect(almost.layoutWidth(proposed: 1200) == 960)

    // Once the column frame catches up, the proposal wins again.
    let settled = TableColumnSpan(visibleWidth: 949, columnWidth: 949)
    #expect(settled.layoutWidth(proposed: 949) == 949)
    #expect(settled.layoutWidth(proposed: 1200) == 1200)
}

@Test func closingSidebarAndResizeKeepTheProposedWidth() {
    let growing = TableColumnSpan(visibleWidth: 1130, columnWidth: 1130)
    #expect(growing.layoutWidth(proposed: 1130) == 1130)
    let resized = TableColumnSpan(visibleWidth: 1600, columnWidth: 1600)
    #expect(resized.layoutWidth(proposed: 1600) == 1600)
    let closed = TableColumnSpan(visibleWidth: 1200, columnWidth: 1200)
    #expect(closed.layoutWidth(proposed: 1200) == 1200)
}

@Test func layoutAnchorIgnoresCascadeGrowthUntilTheNextDeal() {
    var anchor = LayoutAnchor()
    anchor.note(gameID: "double-russian-solitaire", dealNumber: 3, designHeight: 524)
    anchor.note(gameID: "double-russian-solitaire", dealNumber: 3, designHeight: 860)
    #expect(anchor.height == 524)
    anchor.note(gameID: "double-russian-solitaire", dealNumber: 4, designHeight: 530)
    #expect(anchor.height == 530)
    anchor.note(gameID: "klondike", dealNumber: 4, designHeight: 380, reset: true)
    #expect(anchor.height == 380)
}

private func cascadeStep(in geometry: TableGeometry, pile: Int) throws -> CGFloat {
    let cards = geometry.cards.filter { $0.pile == pile }.sorted { $0.index < $1.index }
    let upper = try #require(cards.first)
    let lower = try #require(cards.dropFirst().first)
    return lower.rect.minY - upper.rect.minY
}
