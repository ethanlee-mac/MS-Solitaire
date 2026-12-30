// Journey.swift — 주간 원정대·시즌 트랙·카드 앨범·퍼즐 랩·게임별 랭크.
//
// 주간·앨범·퍼즐은 `ContentBook`에서 처음 만든 주/슬롯의 랜덤 시드를 저장한다.
// 한 번 만든 주간 계획·앨범 순서·퍼즐은 초기화 전까지 바뀌지 않는다.

import Foundation
import MSolitaireKit

// MARK: - 주(월요일 시작)

enum WeekClock {
    /// 해당 날짜가 속한 주의 월요일.
    static func start(day: String,
                      calendar: Calendar = DailyClock.contentCalendar) -> String {
        DailyClock.offset(day, by: -DailyClock.weekdayIndex(day, calendar: calendar),
                          calendar: calendar)
    }

    static func end(start weekStart: String,
                    calendar: Calendar = DailyClock.contentCalendar) -> String {
        DailyClock.offset(weekStart, by: 6, calendar: calendar)
    }

    static func days(start weekStart: String) -> [String] {
        (0..<7).map { DailyClock.offset(weekStart, by: $0) }
    }

    /// `11/16 – 11/22` / `11월 16일 – 11월 22일`.
    static func rangeDisplay(start weekStart: String,
                             code: String = L10n.shared.code) -> String {
        let end = end(start: weekStart)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: code == "ko" ? "ko_KR" : "en_US")
        formatter.calendar = DailyClock.contentCalendar
        formatter.timeZone = DailyClock.contentCalendar.timeZone
        formatter.dateFormat = code == "ko" ? "M월 d일" : "MMM d"
        guard let from = DailyClock.date(from: weekStart),
              let to = DailyClock.date(from: end) else { return weekStart }
        return "\(formatter.string(from: from)) – \(formatter.string(from: to))"
    }

    static func monthKey(_ weekStart: String) -> String {
        String(weekStart.prefix(7))
    }
}

// MARK: - 주간 원정대

struct WeeklyStage: Identifiable, Equatable, Sendable {
    let index: Int
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let goals: [DailyGoal]
    let tier: Int

    var id: Int { index }
    var isBoss: Bool { index == WeeklyPlan.stageCount - 1 }
    var number: Int { index + 1 }
    /// 목표 난이도와 실제 판 옵션(넘기기 장수·무늬 수) 중 높은 쪽.
    var difficulty: Int { max(tier, GameDifficulty.tier(for: kind, options: options)) }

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

struct WeeklyPlan: Equatable, Sendable {
    static let stageCount = 5
    static let startingLives = 2

    let weekStart: String
    let stages: [WeeklyStage]

    var weekEnd: String { WeekClock.end(start: weekStart) }

    static func stageID(weekStart: String, stage: Int) -> String {
        "\(weekStart)#\(stage)"
    }

    static func parseStageID(_ id: String) -> (weekStart: String, stage: Int)? {
        let parts = id.split(separator: "#", maxSplits: 1)
        guard parts.count == 2, let stage = Int(parts[1]) else { return nil }
        return (String(parts[0]), stage)
    }

    static func make(weekStart: String) -> WeeklyPlan {
        let base = ContentBook.shared.seed("weekly|\(weekStart)")
        var order = GameKind.core
        var rng = SeededRandom(seed: ContentBook.derive(base, salt: 1))
        order.shuffle(using: &rng)

        let stages = order.enumerated().map { index, kind -> WeeklyStage in
            let pick = Int(ContentBook.derive(base, salt: UInt64(10 + index)) % 8)
            let verified = CollectionCatalog.challenge(
                id: "game.\(kind.rawValue)#\(pick)")?.challenge
            let seed = verified?.seed
                ?? ContentBook.pickVerified(
                    ContentBook.derive(base, salt: UInt64(20 + index)),
                    kind: kind, options: .standard)
            let options = verified?.options ?? .standard
            let tier = min(3, (index + 1) / 2 + (index == stageCount - 1 ? 1 : 0))
            let goals = GoalTuning.make(
                kind: kind,
                seed: ContentBook.derive(base, salt: UInt64(30 + index)),
                tier: tier)
            return WeeklyStage(index: index, kind: kind, seed: seed,
                               options: options, goals: goals, tier: tier)
        }
        return WeeklyPlan(weekStart: weekStart, stages: stages)
    }
}

struct WeeklyRun: Codable, Equatable, Sendable {
    var weekStart: String
    var stage: Int = 0
    var lives: Int = WeeklyPlan.startingLives
    /// 단계 index → 결과. 이긴 단계만 별 1개로 센다.
    var results: [Int: DailyResult] = [:]
    var completed = false
    var failed = false
    /// 완료 시 지급한 상자 별(1~3). 주 1회만 지급한다.
    var chestStars = 0

    init(weekStart: String) {
        self.weekStart = weekStart
    }

    private enum CodingKeys: String, CodingKey {
        case weekStart, stage, lives, results, completed, failed, chestStars
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekStart = try c.decodeIfPresent(String.self, forKey: .weekStart) ?? ""
        stage = try c.decodeIfPresent(Int.self, forKey: .stage) ?? 0
        lives = try c.decodeIfPresent(Int.self, forKey: .lives)
            ?? WeeklyPlan.startingLives
        results = try c.decodeIfPresent([Int: DailyResult].self,
                                        forKey: .results) ?? [:]
        completed = try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false
        failed = try c.decodeIfPresent(Bool.self, forKey: .failed) ?? false
        chestStars = try c.decodeIfPresent(Int.self, forKey: .chestStars) ?? 0
    }

    var stageStars: Int { results.values.filter { $0.outcome == .won }.count }
    var stars: Int { stageStars + chestStars }
    var finishedStages: Int { completed ? WeeklyPlan.stageCount : stage }
    var currentStage: Int? {
        guard !completed, !failed, stage < WeeklyPlan.stageCount else { return nil }
        return stage
    }
}

struct WeeklyState: Codable, Equatable, Sendable {
    /// 키: 주 시작일(`yyyy-MM-dd`).
    var runs: [String: WeeklyRun] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case runs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        runs = try c.decodeIfPresent([String: WeeklyRun].self, forKey: .runs) ?? [:]
    }

    func run(weekStart: String) -> WeeklyRun? { runs[weekStart] }

    mutating func ensureRun(weekStart: String) -> WeeklyRun {
        if let run = runs[weekStart] { return run }
        let run = WeeklyRun(weekStart: weekStart)
        runs[weekStart] = run
        return run
    }

    /// 단계 결과를 반영한다. 이기면 다음 단계, 지면 목숨 1 감소.
    @discardableResult
    mutating func record(weekStart: String, stage: Int,
                         result: DailyResult) -> WeeklyRun {
        var run = runs[weekStart] ?? WeeklyRun(weekStart: weekStart)
        guard !run.completed, !run.failed, run.stage == stage else {
            runs[weekStart] = run
            return run
        }
        run.results[stage] = result
        if result.outcome == .won {
            run.stage = stage + 1
            if run.stage >= WeeklyPlan.stageCount {
                run.completed = true
                run.chestStars = 1 + max(0, run.lives)
            }
        } else {
            run.lives = max(0, run.lives - 1)
            if run.lives == 0 { run.failed = true }
        }
        runs[weekStart] = run
        return run
    }

    /// 실패한 주를 1단계부터 다시 시작한다. 완료한 주는 되돌리지 않는다.
    @discardableResult
    mutating func restart(weekStart: String) -> WeeklyRun {
        var run = runs[weekStart] ?? WeeklyRun(weekStart: weekStart)
        guard !run.completed else {
            runs[weekStart] = run
            return run
        }
        run.stage = 0
        run.lives = WeeklyPlan.startingLives
        run.results = [:]
        run.failed = false
        runs[weekStart] = run
        return run
    }

    var totalStars: Int { runs.values.reduce(0) { $0 + $1.stars } }

    /// 주 시작일이 속한 달의 주간 별. 달을 걸친 주는 시작 달로 센다.
    func stars(inMonthOf day: String) -> Int {
        let month = String(day.prefix(7))
        return runs.reduce(0) { total, entry in
            entry.key.hasPrefix(month) ? total + entry.value.stars : total
        }
    }
}

// MARK: - 시즌(월간 트랙)

struct SeasonTier: Identifiable, Equatable, Sendable {
    let index: Int
    let xp: Int
    let stars: Int

    var id: Int { index }
    var number: Int { index + 1 }
}

enum SeasonPlan {
    static let tiers: [SeasonTier] = [
        SeasonTier(index: 0, xp: 40, stars: 2),
        SeasonTier(index: 1, xp: 100, stars: 3),
        SeasonTier(index: 2, xp: 180, stars: 3),
        SeasonTier(index: 3, xp: 280, stars: 4),
        SeasonTier(index: 4, xp: 400, stars: 5),
        SeasonTier(index: 5, xp: 550, stars: 6),
    ]

    static func tier(_ index: Int) -> SeasonTier? {
        tiers.first { $0.index == index }
    }

    static func reached(_ xp: Int) -> Int {
        tiers.filter { xp >= $0.xp }.count
    }

    static func next(after xp: Int) -> SeasonTier? {
        tiers.first { xp < $0.xp }
    }
}

struct SeasonState: Codable, Equatable, Sendable {
    /// 키: 달 시작일(`yyyy-MM-01`) → 수령한 tier index.
    var claimed: [String: Set<Int>] = [:]

    init() {}

    private enum CodingKeys: String, CodingKey {
        case claimed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        claimed = try c.decodeIfPresent([String: Set<Int>].self,
                                        forKey: .claimed) ?? [:]
    }

    func isClaimed(month: String, tier: Int) -> Bool {
        claimed[month]?.contains(tier) == true
    }

    func claimedCount(month: String) -> Int {
        claimed[month]?.count ?? 0
    }

    @discardableResult
    mutating func claim(month: String, tier: Int) -> Bool {
        guard SeasonPlan.tier(tier) != nil,
              !isClaimed(month: month, tier: tier) else { return false }
        claimed[month, default: []].insert(tier)
        return true
    }

    /// 이번 달 수령한 보너스 별.
    func bonusStars(month: String) -> Int {
        (claimed[month] ?? []).reduce(0) { total, index in
            total + (SeasonPlan.tier(index)?.stars ?? 0)
        }
    }

    /// 모든 달에서 수령한 보너스 별(별 클럽 합산용).
    var totalStars: Int {
        claimed.values.reduce(0) { total, set in
            total + set.reduce(0) { $0 + (SeasonPlan.tier($1)?.stars ?? 0) }
        }
    }
}

// MARK: - 카드 앨범

struct AlbumCard: Codable, Hashable, Sendable, Identifiable, CustomStringConvertible {
    let suit: Suit
    let rank: Rank

    var id: String { "\(suit.rawValue)|\(rank.rawValue)" }
    var description: String { "\(rank.label)\(suit.symbol)" }

    init(suit: Suit, rank: Rank) {
        self.suit = suit
        self.rank = rank
    }

    init?(id: String) {
        let parts = id.split(separator: "|").compactMap { Int($0) }
        guard parts.count == 2,
              let suit = Suit(rawValue: parts[0]),
              let rank = Rank(rawValue: parts[1]) else { return nil }
        self.suit = suit
        self.rank = rank
    }
}

enum AlbumCatalog {
    static let total = 52
    static let perSuit = 13

    private final class OrderCache: @unchecked Sendable {
        private let lock = NSLock()
        private var generation = -1
        private var cached: [AlbumCard] = []

        func current() -> [AlbumCard] {
            lock.lock()
            defer { lock.unlock() }
            let gen = ContentBook.shared.generation
            if generation == gen, !cached.isEmpty { return cached }
            var list = Suit.allCases.flatMap { suit in
                Rank.allCases.map { AlbumCard(suit: suit, rank: $0) }
            }
            var rng = SeededRandom(seed: ContentBook.shared.seed("album-order"))
            list.shuffle(using: &rng)
            cached = list
            generation = gen
            return list
        }
    }

    private static let orderCache = OrderCache()

    /// 승리할 때마다 앞에서부터 한 장씩 채운다. 순서는 초기화 전까지 고정이다.
    static var order: [AlbumCard] { orderCache.current() }

    static func cards(for suit: Suit) -> [AlbumCard] {
        order.filter { $0.suit == suit }.sorted { $0.rank.rawValue < $1.rank.rawValue }
    }
}

struct AlbumState: Codable, Equatable, Sendable {
    var cards: Set<String> = []
    /// 13장을 모두 모아 별을 받은 무늬(무늬 rawValue 문자열).
    var rewardedSuits: Set<String> = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case cards, rewardedSuits
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cards = try c.decodeIfPresent(Set<String>.self, forKey: .cards) ?? []
        rewardedSuits = try c.decodeIfPresent(Set<String>.self,
                                              forKey: .rewardedSuits) ?? []
    }

    func isCollected(_ card: AlbumCard) -> Bool { cards.contains(card.id) }

    func count(for suit: Suit) -> Int {
        cards.filter { $0.hasPrefix("\(suit.rawValue)|") }.count
    }

    var collected: Int { cards.count }
    var complete: Bool { collected >= AlbumCatalog.total }

    /// 다음 카드 한 장을 연다. 52장을 다 모았으면 nil.
    @discardableResult
    mutating func unlockNext() -> AlbumCard? {
        guard let next = AlbumCatalog.order.first(where: { !cards.contains($0.id) })
        else { return nil }
        cards.insert(next.id)
        if count(for: next.suit) >= AlbumCatalog.perSuit {
            rewardedSuits.insert(String(next.suit.rawValue))
        }
        return next
    }

    /// 세트 완성 별(무늬당 1) + 전체 완성 별(3).
    var stars: Int {
        rewardedSuits.count + (complete ? 3 : 0)
    }
}

// MARK: - 퍼즐 랩

struct PuzzleDef: Identifiable, Equatable, Sendable {
    let id: String
    let kind: GameKind
    let seed: UInt64
    let options: GameOptions
    let parMoves: Int
    let tier: Int
    let number: Int

    /// 승리·기준 이동 수·힌트 없이 → 별 3개.
    var goals: [DailyGoal] { [.win, .moves(parMoves), .noHint] }
    var titleKey: String { "puzzle.title" }
    /// 표시 난이도는 목표 단계와 실제 판 옵션 중 높은 쪽.
    var difficulty: Int { max(tier, GameDifficulty.tier(for: kind, options: options)) }
    var name: String { LF("puzzle.name", L(kind.titleKey), number) }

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

enum PuzzleCatalog {
    static let perGame = 3
    static let seedsPerGame = 8

    /// 기준 이동 수(par). `swift run MS-Solitaire --audit-puzzles --depth-penalty 100`로
    /// 실제 엔진 재생 승리를 확인한 경로에 15% 이상 여유를 더해 5단위로 올림했다.
    /// 노드 한도에 걸린 klondike#3/#4는 depthPenalty 0 재시도 경로로 실측했다.
    /// 표는 게임별 검증 시드 `game.<kind>#0..#7` 순서다(컬렉션이 없는 유콘은
    /// `puzzle|yukon|0..#7` 고정 시드). 시드·옵션을 바꾸면 감사로 다시 맞춘다.
    private static let pars: [GameKind: [Int]] = [
        .klondike: [155, 165, 210, 175, 190, 145, 190, 175],
        .freeCell: [160, 125, 225, 390, 140, 125, 155, 145],
        .spider: [165, 205, 265, 165, 200, 395, 160, 265],
        .pyramid: [60, 65, 65, 45, 75, 50, 60, 70],
        .triPeaks: [60, 60, 50, 60, 60, 60, 55, 55],
        .yukon: [125, 130, 120, 120, 115, 115, 120, 115],
    ]

    /// 주차·게임·슬롯(0..<3)마다 8개 감사 시드 중 하나를 처음 한 번 랜덤으로 고른다.
    /// 같은 게임의 슬롯끼리 시드가 겹치면 앞 슬롯이 쓰지 않은 인덱스 중에서
    /// 키의 파생 시드로 결정적으로 다시 고른다(같은 주차·게임 3슬롯은 서로 다른 시드).
    static func seedIndex(kind: GameKind, slot: Int, weekStart: String) -> Int {
        var used: [Int] = []
        var picked = 0
        for current in 0...max(0, slot) {
            picked = uniqueSeedIndex(kind: kind, slot: current, weekStart: weekStart,
                                     excluding: used)
            if current < slot { used.append(picked) }
        }
        return picked
    }

    private static func uniqueSeedIndex(kind: GameKind, slot: Int, weekStart: String,
                                        excluding used: [Int]) -> Int {
        let key = "puzzle|\(weekStart)|\(kind.rawValue)|\(slot)"
        let base = ContentBook.shared.pick(key, count: seedsPerGame)
        guard used.contains(base) else { return base }
        let remaining = (0..<seedsPerGame).filter { !used.contains($0) }
        guard !remaining.isEmpty else { return base }
        let choice = ContentBook.shared.pick(key, count: remaining.count,
                                             salt: UInt64(slot + 1))
        return remaining[choice]
    }

    /// 주차별 퍼즐 목록은 한 주 동안 고정이므로 마지막 주차 결과를 재사용한다.
    /// 화면을 다시 그릴 때마다 18개 시드를 새로 검증하지 않게 한다.
    private final class WeekCache: @unchecked Sendable {
        private let lock = NSLock()
        private var weekStart: String?
        private var generation = -1
        private var defs: [PuzzleDef] = []
        private var byID: [String: PuzzleDef] = [:]

        private func reloadIfNeeded(weekStart: String) {
            let gen = ContentBook.shared.generation
            guard self.weekStart != weekStart || generation != gen else { return }
            let built = PuzzleCatalog.buildAll(weekStart: weekStart)
            self.weekStart = weekStart
            generation = gen
            defs = built
            byID = Dictionary(uniqueKeysWithValues: built.map { ($0.id, $0) })
        }

        func all(weekStart: String) -> [PuzzleDef] {
            lock.lock()
            defer { lock.unlock() }
            reloadIfNeeded(weekStart: weekStart)
            return defs
        }

        func puzzle(id: String, weekStart: String) -> PuzzleDef? {
            lock.lock()
            defer { lock.unlock() }
            reloadIfNeeded(weekStart: weekStart)
            return byID[id]
        }
    }

    private static let weekCache = WeekCache()

    private static func buildAll(weekStart: String) -> [PuzzleDef] {
        ContentBook.shared.transaction {
            GameKind.allCases.flatMap { kind -> [PuzzleDef] in
                let par = pars[kind] ?? []
                return (0..<perGame).map { slot in
                    let seedIndex = seedIndex(kind: kind, slot: slot,
                                              weekStart: weekStart)
                    let seed = CollectionCatalog.auditedSeed(kind: kind, index: seedIndex)
                    let options = CollectionCatalog.options(kind: kind, index: seedIndex)
                    return PuzzleDef(id: "puzzle.\(kind.rawValue)#\(slot)",
                                     kind: kind,
                                     seed: seed,
                                     options: options,
                                     parMoves: par.indices.contains(seedIndex)
                                         ? par[seedIndex] : (par.last ?? 100),
                                     tier: min(3, slot),
                                     number: slot + 1)
                }
            }
        }
    }

    static func all(weekStart: String) -> [PuzzleDef] {
        weekCache.all(weekStart: weekStart)
    }

    static func puzzle(id: String, weekStart: String) -> PuzzleDef? {
        weekCache.puzzle(id: id, weekStart: weekStart)
    }

    static func puzzles(for kind: GameKind, weekStart: String) -> [PuzzleDef] {
        all(weekStart: weekStart).filter { $0.kind == kind }
    }

    /// `--audit-puzzles`: 게임별 검증 시드 8개 전부의 par를 실측하기 위한 목록.
    static var auditDefs: [PuzzleDef] {
        GameKind.allCases.flatMap { kind -> [PuzzleDef] in
            let par = pars[kind] ?? []
            return (0..<seedsPerGame).map { seedIndex in
                let seed = CollectionCatalog.auditedSeed(kind: kind, index: seedIndex)
                let options = CollectionCatalog.options(kind: kind, index: seedIndex)
                return PuzzleDef(id: "audit.\(kind.rawValue)#\(seedIndex)",
                                 kind: kind,
                                 seed: seed,
                                 options: options,
                                 parMoves: par.indices.contains(seedIndex)
                                     ? par[seedIndex] : (par.last ?? 100),
                                 tier: 0,
                                 number: seedIndex + 1)
            }
        }
    }
}

struct PuzzleState: Codable, Equatable, Sendable {
    var results: [String: DailyResult] = [:]
    /// 결과가 속한 주의 월요일. 주가 바뀌면 결과를 비운다.
    var weekStart: String?

    init(weekStart: String? = nil) {
        self.weekStart = weekStart
    }

    private enum CodingKeys: String, CodingKey {
        case results
        case weekStart
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        results = try c.decodeIfPresent([String: DailyResult].self,
                                        forKey: .results) ?? [:]
        weekStart = try c.decodeIfPresent(String.self, forKey: .weekStart)
    }

    /// 현재 주차로 맞춘다. 이전 주차(또는 주차 기록이 없는 구버전) 결과는 버린다.
    mutating func sync(weekStart: String) {
        guard self.weekStart != weekStart else { return }
        results = [:]
        self.weekStart = weekStart
    }

    func result(id: String) -> DailyResult? { results[id] }

    mutating func record(puzzleID: String, result: DailyResult) {
        guard let old = results[puzzleID] else {
            results[puzzleID] = result
            return
        }
        results[puzzleID] = Self.better(old, result)
    }

    private static func better(_ a: DailyResult, _ b: DailyResult) -> DailyResult {
        if a.stars != b.stars { return a.stars > b.stars ? a : b }
        let aWon = a.outcome == .won
        let bWon = b.outcome == .won
        if aWon != bWon { return aWon ? a : b }
        if aWon && bWon && a.moves != b.moves { return a.moves < b.moves ? a : b }
        return a.score >= b.score ? a : b
    }

    var solvedCount: Int { results.values.filter { $0.outcome == .won }.count }
    var parCount: Int {
        results.values.filter { $0.outcome == .won && $0.met.count > 1 && $0.met[1] }.count
    }
    var totalStars: Int { results.values.reduce(0) { $0 + $1.stars } }
}

// MARK: - 게임별 랭크

enum GameRank {
    static let thresholds = [0, 3, 8, 15, 30, 50]
    static let maxLevel = thresholds.count - 1

    static func level(wins: Int) -> Int {
        var result = 0
        for (index, need) in thresholds.enumerated() where wins >= need {
            result = index
        }
        return result
    }

    static func titleKey(_ level: Int) -> String {
        "rank.\(min(max(level, 0), maxLevel))"
    }

    static func icon(_ level: Int) -> String {
        switch level {
        case 0: return "person.fill"
        case 1: return "shield.fill"
        case 2: return "shield.lefthalf.filled"
        case 3: return "medal.fill"
        case 4: return "star.circle.fill"
        default: return "diamond.fill"
        }
    }

    /// 다음 랭크까지 남은 승리 수. 최고면 nil.
    static func winsToNext(_ wins: Int) -> (remaining: Int, level: Int)? {
        let level = level(wins: wins)
        guard level < maxLevel else { return nil }
        return (thresholds[level + 1] - wins, level + 1)
    }
}

// MARK: - 화면 탭

enum JourneyTab: String, CaseIterable, Identifiable, Sendable {
    case climb
    case weekly
    case season
    case album
    case puzzles
    case retry

    var id: String { rawValue }
    var titleKey: String { "journey.tab.\(rawValue)" }

    var icon: String {
        switch self {
        case .climb: return "figure.stairs"
        case .weekly: return "flag.2.crossed"
        case .season: return "calendar.badge.clock"
        case .album: return "rectangle.stack.fill"
        case .puzzles: return "puzzlepiece.extension"
        case .retry: return "arrow.clockwise.circle"
        }
    }
}

extension Suit {
    /// 화면 표시용 무늬 이름 키.
    var nameKey: String {
        switch self {
        case .clubs: return "suit.clubs"
        case .diamonds: return "suit.diamonds"
        case .hearts: return "suit.hearts"
        case .spades: return "suit.spades"
        }
    }
}
