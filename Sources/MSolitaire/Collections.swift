// Collections.swift — 별 클럽 컬렉션(게임별 5개·혼합 8개)과 도전 목록, 진행도.

import Foundation
import MSolitaireKit

// MARK: - 컬렉션 분류

enum CollectionGroup: String, Codable, CaseIterable, Sendable {
    case game
    case mixed

    var titleKey: String {
        switch self {
        case .game: return "collection.group.game"
        case .mixed: return "collection.group.mixed"
        }
    }
}

// MARK: - 도전 정의

struct CollectionChallengeDef: Identifiable, Equatable, Sendable {
    /// `game.klondike#3` 처럼 컬렉션 id + 순번.
    let id: String
    let collectionID: String
    let index: Int
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let goals: [DailyGoal]
    let tier: Int

    var number: Int { index + 1 }

    var ruleKey: String {
        if kind == .klondike {
            return options.klondikeDraw == 3 ? "event.rule.klondike3" : "event.rule.klondike1"
        }
        if kind == .spider {
            switch options.spiderSuits {
            case 2: return "event.rule.spider2"
            case 4: return "event.rule.spider4"
            default: return "event.rule.standard"
            }
        }
        return "event.rule.standard"
    }

    var difficultyKey: String { "difficulty.\(tier)" }

    func evaluate(game: BaseGame, elapsed: Int,
                  usedUndo: Bool, usedHint: Bool) -> DailyResult {
        let totalMoves = game.movesMade
        let met = goals.map {
            $0.isMet(game: game, elapsed: elapsed, usedUndo: usedUndo,
                     usedHint: usedHint, sessionMoves: totalMoves)
        }
        let outcome: DailyOutcome = game.status == .won ? .won : .lost
        return DailyResult(outcome: outcome, score: game.score, time: elapsed,
                           moves: totalMoves, met: met)
    }
}

// MARK: - 컬렉션 정의

struct CollectionDef: Identifiable, Equatable, Sendable {
    let id: String
    let group: CollectionGroup
    let titleKey: String
    let subtitleKey: String
    let accentHex: String
    let symbol: String
    let unlockLevel: Int
    let challenges: [CollectionChallengeDef]

    var challengeCount: Int { challenges.count }
    /// 컬렉션 전체를 대표하는 난이도(도전 tier 평균). 0=쉬움 … 3=전문가.
    var difficultyTier: Int {
        guard !challenges.isEmpty else { return 0 }
        let total = challenges.reduce(0) { $0 + $1.tier }
        return min(3, max(0, Int((Double(total) / Double(challenges.count)).rounded())))
    }
    /// 도전마다 목표 3개 → 별 최대치.
    var starTarget: Int { challenges.reduce(0) { $0 + $1.goals.count } }
    var crownTarget: Int { challenges.count }
}

// MARK: - 목표 난이도

enum GoalTuning {
    /// 컬렉션 도전용 목표 3개. tier가 높을수록 점수는 높고 시간·이동은 빡빡하다.
    /// 이동 목표는 각 게임의 이론 최소 이동 수보다 넉넉하게 잡아 실제로 달성 가능하게 한다.
    static func make(kind: GameKind, seed: UInt64, tier: Int) -> [DailyGoal] {
        let level = min(max(tier, 0), 3)
        let variation = Int(seed % 3)

        let score: Int
        let time: Int
        let moves: Int
        switch kind {
        case .klondike:
            score = min(700, 450 + level * 80 + variation * 20)
            time = max(180, 420 - level * 50 - variation * 10)
            // 감사 실측 최대 183수(tier 1·variation 1)를 같은 tier 전 변형이 넘도록 잡는다.
            moves = max(85, 220 - level * 15 - variation * 5)
        case .freeCell:
            // 프리셀은 카드 52장을 모두 올리면 정확히 520점이 상한이다.
            score = min(500, 380 + level * 40 + variation * 10)
            time = max(180, 420 - level * 50 - variation * 10)
            // 감사 실측 경로 111수(+15% → 130수)를 tier 0 전 변형이 넘도록 잡는다.
            moves = max(60, 145 - level * 12 - variation * 4)
        case .spider:
            score = min(1_100, 800 + level * 80 + variation * 20)
            time = max(300, 600 - level * 60 - variation * 10)
            moves = max(150, 230 - level * 25 - variation * 8)
        case .pyramid:
            score = min(520, 300 + level * 70 + variation * 15)
            time = max(150, 300 - level * 40 - variation * 10)
            moves = max(22, 40 - level * 5 - variation)
        case .triPeaks:
            score = min(650, 380 + level * 70 + variation * 20)
            time = max(150, 300 - level * 40 - variation * 10)
            // 트라이픽스는 카드 52장을 한 장씩 걷으므로 52이동이 이론 최소다.
            moves = max(54, 82 - level * 8 - variation * 2)
        case .yukon:
            score = min(560, 420 + level * 35 + variation * 10)
            time = max(240, 480 - level * 50 - variation * 10)
            moves = max(90, 160 - level * 15 - variation * 5)
        }

        let third: DailyGoal
        let pick = Int((seed >> 16) % 4)
        switch level {
        case 0:
            third = pick % 2 == 0 ? .time(time) : .moves(moves)
        case 1:
            switch pick {
            case 0: third = .time(time)
            case 1: third = .moves(moves)
            case 2: third = .noUndo
            default: third = .noHint
            }
        case 2:
            switch pick {
            case 0, 1: third = .noUndo
            case 2: third = .noHint
            default: third = .time(time)
            }
        default:
            third = pick % 2 == 0 ? .noUndo : .noHint
        }
        return [.win, .score(score), third]
    }
}

// MARK: - 카탈로그

enum CollectionCatalog {
    private struct Snapshot {
        let all: [CollectionDef]
        let byID: [String: CollectionDef]
        let challenges: [String: (collection: CollectionDef,
                                  challenge: CollectionChallengeDef)]
    }

    /// ContentBook 세대(로드·전체 초기화)가 바뀔 때만 다시 만든다.
    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var generation = -1
        private var snapshot: Snapshot?

        func current() -> Snapshot {
            lock.lock()
            defer { lock.unlock() }
            let gen = ContentBook.shared.generation
            if let snapshot, generation == gen { return snapshot }
            let all = CollectionCatalog.build()
            var byID: [String: CollectionDef] = [:]
            var challenges: [String: (collection: CollectionDef,
                                      challenge: CollectionChallengeDef)] = [:]
            for collection in all {
                byID[collection.id] = collection
                for challenge in collection.challenges {
                    challenges[challenge.id] = (collection, challenge)
                }
            }
            let built = Snapshot(all: all, byID: byID, challenges: challenges)
            snapshot = built
            generation = gen
            return built
        }
    }

    private static let cache = Cache()

    static var all: [CollectionDef] { cache.current().all }

    static var gameCollections: [CollectionDef] { all.filter { $0.group == .game } }
    static var mixedCollections: [CollectionDef] { all.filter { $0.group == .mixed } }

    static func collection(id: String) -> CollectionDef? {
        cache.current().byID[id]
    }

    static func challenge(id: String) -> (collection: CollectionDef,
                                          challenge: CollectionChallengeDef)? {
        cache.current().challenges[id]
    }

    // MARK: 생성

    /// `game.<kind>#index` 감사 기준으로 쓰인 검증 시드.
    /// 퍼즐의 par 표·감사 도구가 같은 판을 가리키게 한다.
    static func auditedSeed(kind: GameKind, index: Int) -> UInt64 {
        let opts = options(kind: kind, index: index)
        let pool = VerifiedSeeds.pool(kind: kind, options: opts)
        guard !pool.isEmpty else {
            return VerifiedSeeds.seed(kind: kind, options: opts, index: UInt64(index))
        }
        let slot: Int
        switch kind {
        case .klondike:
            slot = index / 2
        case .spider:
            let cycle = index / 3
            let step = index % 3
            slot = step == 0 ? cycle : cycle * 2 + (step - 1)
        case .freeCell, .pyramid, .triPeaks, .yukon:
            slot = index
        }
        return pool[slot % pool.count]
    }

    struct GameSpec {
        let id: String
        let kind: GameKind
        let accent: String
        let symbol: String
    }

    private struct MixedSpec {
        let id: String
        let accent: String
        let symbol: String
        let unlock: Int
        let tier: Int
    }

    private static let gameSpecs: [GameSpec] = [
        GameSpec(id: "game.klondike", kind: .klondike, accent: "#2E7BB5", symbol: "suit.heart.fill"),
        GameSpec(id: "game.spider", kind: .spider, accent: "#6B3FA0", symbol: "circle.hexagongrid.fill"),
        GameSpec(id: "game.freeCell", kind: .freeCell, accent: "#B23A3A", symbol: "crown.fill"),
        GameSpec(id: "game.pyramid", kind: .pyramid, accent: "#C1741F", symbol: "triangle.fill"),
        GameSpec(id: "game.triPeaks", kind: .triPeaks, accent: "#4C8A34", symbol: "mountain.2.fill"),
    ]

    private static let mixedSpecs: [MixedSpec] = [
        MixedSpec(id: "mixed.classic", accent: "#1F6B42", symbol: "suit.club.fill", unlock: 1, tier: 1),
        MixedSpec(id: "mixed.easy", accent: "#3C8A5A", symbol: "leaf.fill", unlock: 1, tier: 0),
        MixedSpec(id: "mixed.anniversary31", accent: "#2B6B2B", symbol: "birthday.cake.fill", unlock: 2, tier: 2),
        MixedSpec(id: "mixed.retro", accent: "#2E7D32", symbol: "gamecontroller.fill", unlock: 3, tier: 1),
        MixedSpec(id: "mixed.dark", accent: "#1C1F26", symbol: "moon.fill", unlock: 4, tier: 2),
        MixedSpec(id: "mixed.autumn", accent: "#A4561C", symbol: "wind", unlock: 5, tier: 1),
        MixedSpec(id: "mixed.worldTour", accent: "#1D5F8A", symbol: "airplane", unlock: 6, tier: 2),
        MixedSpec(id: "mixed.xbox20", accent: "#2F5D3A", symbol: "xbox.logo", unlock: 8, tier: 3),
        MixedSpec(id: "mixed.dawn", accent: "#C96B2C", symbol: "sunrise.fill", unlock: 7, tier: 0),
        MixedSpec(id: "mixed.garden", accent: "#3F7D3A", symbol: "tree.fill", unlock: 9, tier: 1),
        MixedSpec(id: "mixed.cafe", accent: "#8B5E3C", symbol: "cup.and.saucer.fill", unlock: 10, tier: 1),
        MixedSpec(id: "mixed.jazz", accent: "#5B3E96", symbol: "music.note", unlock: 11, tier: 2),
        MixedSpec(id: "mixed.winter", accent: "#3E7EA6", symbol: "snowflake", unlock: 12, tier: 1),
        MixedSpec(id: "mixed.campfire", accent: "#B54A2A", symbol: "flame.fill", unlock: 13, tier: 2),
        MixedSpec(id: "mixed.cosmos", accent: "#2E2A6B", symbol: "sparkles", unlock: 14, tier: 3),
        MixedSpec(id: "mixed.celebration", accent: "#C23B72", symbol: "gift.fill", unlock: 15, tier: 3),
    ]

    /// 저장된 도전 id가 검증 시드 풀의 판을 쓰는지.
    static func hasVerifiedSeed(_ id: String) -> Bool {
        guard let challenge = challenge(id: id)?.challenge else { return false }
        return VerifiedSeeds.pool(kind: challenge.kind,
                                  options: challenge.options).contains(challenge.seed)
    }

    private static func build() -> [CollectionDef] {
        ContentBook.shared.transaction {
            gameSpecs.map { spec in
            let challenges = (0..<8).map { index -> CollectionChallengeDef in
                let tier = index / 3
                let id = "\(spec.id)#\(index)"
                let options = options(kind: spec.kind, index: index)
                let base = ContentBook.shared.seed("collection|\(id)")
                let seed = ContentBook.pickVerified(ContentBook.derive(base, salt: 1),
                                                    kind: spec.kind, options: options)
                let goals = GoalTuning.make(kind: spec.kind,
                                            seed: ContentBook.derive(base, salt: 2),
                                            tier: tier)
                return CollectionChallengeDef(
                    id: id,
                    collectionID: spec.id,
                    index: index,
                    kind: spec.kind,
                    seed: seed,
                    options: options,
                    goals: goals,
                    tier: tier)
            }
            return CollectionDef(id: spec.id,
                                 group: .game,
                                 titleKey: "collection.\(spec.id)",
                                 subtitleKey: "collection.\(spec.id).sub",
                                 accentHex: spec.accent,
                                 symbol: spec.symbol,
                                 unlockLevel: 1,
                                 challenges: challenges)
            } + mixedSpecs.map { spec in
            // 회전 시작점은 6게임 전체에서 고르게 뽑는다(5로 나누면 첫 게임이 편향된다).
            let offset = ContentBook.shared.pick("mix|\(spec.id)",
                                                 count: GameKind.allCases.count)
            let challenges = (0..<5).map { index -> CollectionChallengeDef in
                let kind = GameKind.allCases[(offset + index) % GameKind.allCases.count]
                let tier = min(3, spec.tier + (index >= 3 ? 1 : 0))
                let id = "\(spec.id)#\(index)"
                let options = options(kind: kind, index: index)
                let base = ContentBook.shared.seed("collection|\(id)")
                let seed = ContentBook.pickVerified(ContentBook.derive(base, salt: 1),
                                                    kind: kind, options: options)
                let goals = GoalTuning.make(kind: kind,
                                            seed: ContentBook.derive(base, salt: 2),
                                            tier: tier)
                return CollectionChallengeDef(
                    id: id,
                    collectionID: spec.id,
                    index: index,
                    kind: kind,
                    seed: seed,
                    options: options,
                    goals: goals,
                    tier: tier)
            }
            return CollectionDef(id: spec.id,
                                 group: .mixed,
                                 titleKey: "collection.\(spec.id)",
                                 subtitleKey: "collection.\(spec.id).sub",
                                 accentHex: spec.accent,
                                 symbol: spec.symbol,
                             unlockLevel: spec.unlock,
                             challenges: challenges)
            }
        }
    }

    static func options(kind: GameKind, index: Int) -> GameOptions {
        switch kind {
        case .klondike:
            return GameOptions(klondikeDraw: index % 2 == 0 ? 1 : 3, spiderSuits: 1)
        case .spider:
            // 4무늬 판은 경계 안의 탐색으로 승리를 보장하지 못해 컬렉션에서는 1·2무늬만 쓴다.
            // 자유 플레이에서는 설정에서 4무늬를 그대로 고를 수 있다.
            return GameOptions(klondikeDraw: 1, spiderSuits: [1, 2, 2][index % 3])
        default:
            return .standard
        }
    }
}

// MARK: - 진행도·저장

struct CollectionProgress: Equatable, Sendable {
    let stars: Int
    let starTarget: Int
    let crowns: Int
    let crownTarget: Int
    let cleared: Int
    let total: Int

    var xp: Double {
        crownTarget == 0 ? 0 : min(1, Double(crowns) / Double(crownTarget))
    }

    var complete: Bool { crownTarget > 0 && crowns >= crownTarget }
}

struct CollectionState: Codable, Equatable, Sendable {
    /// 키: 도전 id(`game.klondike#3`).
    var results: [String: DailyResult] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case results
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        results = try container.decodeIfPresent([String: DailyResult].self,
                                                forKey: .results) ?? [:]
    }

    func result(challengeID: String) -> DailyResult? {
        results[challengeID]
    }

    /// 컬렉션은 재도전을 허용하므로 더 좋은 기록만 남긴다.
    mutating func record(challengeID: String, result: DailyResult) {
        guard let old = results[challengeID] else {
            results[challengeID] = result
            return
        }
        results[challengeID] = Self.better(old, result)
    }

    private static func better(_ a: DailyResult, _ b: DailyResult) -> DailyResult {
        if a.stars != b.stars { return a.stars > b.stars ? a : b }
        let aWon = a.outcome == .won
        let bWon = b.outcome == .won
        if aWon != bWon { return aWon ? a : b }
        return a.score >= b.score ? a : b
    }

    func progress(for collection: CollectionDef) -> CollectionProgress {
        var stars = 0
        var crowns = 0
        var cleared = 0
        for challenge in collection.challenges {
            guard let result = results[challenge.id] else { continue }
            stars += result.stars
            cleared += 1
            if result.outcome == .won { crowns += 1 }
        }
        return CollectionProgress(stars: stars,
                                  starTarget: collection.starTarget,
                                  crowns: crowns,
                                  crownTarget: collection.crownTarget,
                                  cleared: cleared,
                                  total: collection.challengeCount)
    }

    var totalStars: Int { results.values.reduce(0) { $0 + $1.stars } }
    var totalCrowns: Int { results.values.filter { $0.outcome == .won }.count }
    var clearedCount: Int { results.count }
}
