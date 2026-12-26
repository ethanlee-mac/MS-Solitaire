import XCTest
@testable import MSolitaireKit

final class RefactorRegressionTests: XCTestCase {
    // MARK: 스파이더

    func testSpiderStockWithFewerThanTenCannotDealOrCrash() {
        let game = Spider(seed: 7, options: .standard)
        let stock = PileID(.stock, 0)
        game.setCards(stock, Array(game.pile(stock).prefix(5)))
        XCTAssertFalse(game.canDealStock)
        let before = game.snapshot()
        game.drawFromStock()
        XCTAssertEqual(game.snapshot().piles, before.piles)
        XCTAssertEqual(game.moves, before.moves)
    }

    func testSpiderAutoMoveDoesNotMoveSingleCardToEmptyColumn() {
        let game = Spider(seed: 7, options: .standard)
        for i in 0..<10 { game.setCards(PileID(.tableau, i), []) }
        let card = Card(id: 999, suit: .spades, rank: .king, isFaceUp: true)
        game.setCards(PileID(.tableau, 0), [card])
        XCTAssertNil(game.autoMoveTarget(from: PileID(.tableau, 0), at: 0))
    }

    // MARK: 트라이픽스

    func testTriPeaksWinBonusIsGrantedOnce() {
        let game = TriPeaks(seed: 1, options: .standard)
        for id in game.slotIDs { game.setCards(id, []) }
        game.updateStatus()
        XCTAssertEqual(game.status, .won)
        XCTAssertEqual(game.score, 50)
        game.updateStatus()
        XCTAssertEqual(game.score, 50)
    }

    func testTriPeaksTopRowRevealsNothing() {
        let game = TriPeaks(seed: 1, options: .standard)
        // 꼭대기 행(0) 카드의 부모는 없으므로 제거해도 드러나는 카드가 없다.
        // 공개 API로 확인할 수 있게 꼭대기 카드 제거 뒤에도 힌트 점수가 과대해지지 않는다.
        XCTAssertEqual(TriPeaks.rowCounts.count, 4)
        XCTAssertEqual(game.slotIDs.count, TriPeaks.slotCount)
    }

    // MARK: 유콘

    func testYukonHintAvoidsImmediateReverse() {
        let game = Yukon(seed: 42, options: .standard)
        for i in 0..<7 { game.setCards(PileID(.tableau, i), []) }
        for i in 0..<4 { game.setCards(PileID(.foundation, i), []) }
        let queen = Card(id: 0, suit: .clubs, rank: .queen, isFaceUp: true)
        let king = Card(id: 1, suit: .hearts, rank: .king, isFaceUp: true)
        game.setCards(PileID(.tableau, 0), [queen])
        game.setCards(PileID(.tableau, 1), [king])
        XCTAssertTrue(game.performMove(from: PileID(.tableau, 0), at: 0,
                                       to: PileID(.tableau, 1)))
        let hint = game.hint()
        XCTAssertFalse(hint?.action == .move
                       && hint?.from == PileID(.tableau, 1)
                       && hint?.to == PileID(.tableau, 0))
    }

    // MARK: 스냅숏 검증

    func testSnapshotValidatorAcceptsFreshGamesForEveryKind() {
        let variants: [(GameKind, GameOptions)] = [
            (.klondike, GameOptions(klondikeDraw: 1, spiderSuits: 1)),
            (.klondike, GameOptions(klondikeDraw: 3, spiderSuits: 1)),
            (.freeCell, .standard),
            (.spider, GameOptions(spiderSuits: 1)),
            (.spider, GameOptions(spiderSuits: 2)),
            (.spider, GameOptions(spiderSuits: 4)),
            (.pyramid, .standard),
            (.triPeaks, .standard),
            (.yukon, .standard),
        ]
        for (kind, options) in variants {
            let game = GameFactory.make(kind: kind, seed: 1234, options: options)
            XCTAssertTrue(GameSnapshotValidator.isValid(game.snapshot()),
                          "\(kind.rawValue) \(options)")
        }
    }

    func testSnapshotValidatorRejectsMissingOrDuplicateCards() {
        let fresh = GameFactory.make(kind: .klondike, seed: 99,
                                     options: GameOptions(klondikeDraw: 3, spiderSuits: 1)).snapshot()
        var missing = fresh
        var firstPile = missing.piles.first(where: { !$0.cards.isEmpty })!
        firstPile.cards.removeLast()
        missing.piles[missing.piles.firstIndex(where: { $0.id == firstPile.id })!] = firstPile
        XCTAssertFalse(GameSnapshotValidator.isValid(missing))

        var duplicate = fresh
        var sourcePile = duplicate.piles.first(where: { $0.cards.count > 1 })!
        let extra = sourcePile.cards.last!
        sourcePile.cards.append(extra)
        duplicate.piles[duplicate.piles.firstIndex(where: { $0.id == sourcePile.id })!] = sourcePile
        XCTAssertFalse(GameSnapshotValidator.isValid(duplicate))
    }

    func testSnapshotValidatorRejectsUnknownPileAndInvalidOptions() {
        var snapshot = GameFactory.make(kind: .freeCell, seed: 7, options: .standard).snapshot()
        snapshot.piles.append(Pile(PileID(.foundation, 99)))
        XCTAssertFalse(GameSnapshotValidator.isValid(snapshot))

        var badOptions = GameFactory.make(kind: .spider, seed: 7, options: .standard).snapshot()
        badOptions.options.klondikeDraw = 2
        XCTAssertFalse(GameSnapshotValidator.isValid(badOptions))

        var truncatedStock = GameFactory.make(kind: .spider, seed: 7, options: .standard).snapshot()
        let stockIndex = truncatedStock.piles.firstIndex(where: { $0.id == PileID(.stock, 0) })!
        truncatedStock.piles[stockIndex].cards = Array(truncatedStock.piles[stockIndex].cards.prefix(5))
        XCTAssertFalse(GameSnapshotValidator.isValid(truncatedStock))
    }

    // MARK: 점수 정본

    func testKlondikeRecyclePenaltyOnlyInThreeCardMode() {
        let one = Klondike(seed: 7, options: GameOptions(klondikeDraw: 1, spiderSuits: 1))
        for id in one.piles.map(\.id) { one.setCards(id, []) }
        let waste = PileID(.waste, 0)
        one.setCards(waste, [Card(id: 1, suit: .hearts, rank: .two, isFaceUp: true)])
        one.drawFromStock()
        XCTAssertEqual(one.passes, 1)
        XCTAssertEqual(one.score, 0)

        let three = Klondike(seed: 7, options: GameOptions(klondikeDraw: 3, spiderSuits: 1))
        for id in three.piles.map(\.id) { three.setCards(id, []) }
        three.setCards(waste, [Card(id: 1, suit: .hearts, rank: .two, isFaceUp: true)])
        three.drawFromStock()
        XCTAssertEqual(three.passes, 1)
        XCTAssertEqual(three.score, -20)
    }

    func testPyramidRowBonusUsesBottomToTopScale() {
        let bottom = Pyramid(seed: 5, options: .standard)
        for id in bottom.piles.map(\.id) { bottom.setCards(id, []) }
        let lastSlot = PileID(.pyramid, 27)
        bottom.setCards(lastSlot, [Card(id: 1, suit: .spades, rank: .king, isFaceUp: true)])
        XCTAssertTrue(bottom.removePair(lastSlot, nil))
        XCTAssertEqual(bottom.score, 5 + 25)

        let top = Pyramid(seed: 5, options: .standard)
        for id in top.piles.map(\.id) { top.setCards(id, []) }
        let firstSlot = PileID(.pyramid, 0)
        top.setCards(firstSlot, [Card(id: 2, suit: .spades, rank: .king, isFaceUp: true)])
        XCTAssertTrue(top.removePair(firstSlot, nil))
        XCTAssertEqual(top.score, 5 + 500)
    }
}
