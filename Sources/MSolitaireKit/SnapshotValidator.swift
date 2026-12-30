// SnapshotValidator.swift — 저장 스냅숏이 실제 게임 구성과 맞는지 검증한다.

import Foundation

public enum GameSnapshotValidator {
    /// 저장된 스냅숏이 해당 시드·옵션의 실제 덱·더미 구성과 일치하는지 확인한다.
    /// 손상·수동 편집된 세이브로 비정상 판을 복원하거나 크래시하는 것을 막는다.
    public static func isValid(_ snapshot: GameSnapshot) -> Bool {
        guard snapshot.moves >= 0, snapshot.movesMade >= snapshot.moves,
              [1, 3].contains(snapshot.options.klondikeDraw),
              [1, 2, 4].contains(snapshot.options.spiderSuits) else { return false }
        let fresh = GameFactory.make(kind: snapshot.kind, seed: snapshot.seed,
                                     options: snapshot.options).snapshot()
        let expectedIDs = Set(fresh.piles.map(\.id))
        let actualIDs = snapshot.piles.map(\.id)
        guard actualIDs.count == expectedIDs.count,
              Set(actualIDs) == expectedIDs else { return false }
        let expectedCards = fresh.piles.flatMap(\.cards)
            .map { "\($0.id)|\($0.rank.rawValue)|\($0.suit.rawValue)" }.sorted()
        let actualCards = snapshot.piles.flatMap(\.cards)
            .map { "\($0.id)|\($0.rank.rawValue)|\($0.suit.rawValue)" }.sorted()
        return actualCards == expectedCards
    }
}
