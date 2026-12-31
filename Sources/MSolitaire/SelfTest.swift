// SelfTest.swift — 창을 띄우지 않고 화면·상태·저장을 검증한다.
// 실행: swift run MS-Solitaire --selftest

import SwiftUI
import AppKit
import QuartzCore
import MSolitaireKit

@MainActor
enum SelfTest {
    private static var passed = 0
    private static var failed = 0
    private static var failures: [String] = []

    // MARK: - PNG 렌더 (눈으로 확인용)

    static func shots(_ directory: String) -> Int32 {
        let temp = NSTemporaryDirectory() + "ms-solitaire-shots-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        setenv("MS_SOLITAIRE_DATA_DIR", temp, 1)
        setenv("MS_SOLITAIRE_DISABLE_SOUND", "1", 1)
        GameController.dataDirectoryOverride = URL(fileURLWithPath: temp, isDirectory: true)
        defer {
            GameController.dataDirectoryOverride = nil
            unsetenv("MS_SOLITAIRE_DATA_DIR")
            unsetenv("MS_SOLITAIRE_DISABLE_SOUND")
            try? FileManager.default.removeItem(atPath: temp)
        }

        let dir = URL(fileURLWithPath: directory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // 이전에 만든 참고 PNG(01-….png)만 지우고 새로 만든다.
        if let existing = try? FileManager.default.contentsOfDirectory(at: dir,
                                                                     includingPropertiesForKeys: nil) {
            for file in existing where file.pathExtension == "png"
                && file.lastPathComponent.range(of: #"^\d\d-.*\.png$"#,
                                                options: .regularExpression) != nil {
                try? FileManager.default.removeItem(at: file)
            }
        }

        let controller = GameController()
        controller.settings.language = .ko
        var index = 1

        // 보드는 벡터 뒷면을 그리지 않는다. `ImageRenderer` 표본에서도 실제
        // 비트맵 뒷면이 보이도록 미리 구워 둔다(없으면 단색 폴백이 찍힌다).
        for key in backKeys {
            if let theme = backThemes[key] {
                _ = CardBackImage.image(style: key, theme: theme, size: Metrics.cardSize,
                                        displayScale: 2)
            }
        }

        func emit<V: View>(_ name: String, _ view: V) {
            let file = String(format: "%02d-%@.png", index, name)
            write(view: view, to: dir.appendingPathComponent(file))
            index += 1
        }

        func board(_ kind: GameKind) {
            emit("\(kind.rawValue)-\(controller.settings.table)",
                 RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH))
        }

        for kind in GameKind.allCases {
            controller.newGame(kind: kind)
            for (theme, back) in [("green", "lattice"), ("blue", "rays"), ("dark", "dots")] {
                controller.settings.table = theme
                controller.settings.back = back
                board(kind)
            }
        }

        // 창 크기 조절 표본: 최소·확대 창에서 판이 비율을 지키고 가운데 놓인다.
        controller.newGame(kind: .klondike)
        controller.settings.table = "green"
        controller.settings.back = "lattice"
        for (label, width, height) in [("min-960x680", CGFloat(960), CGFloat(680)),
                                       ("wide-1440x900", CGFloat(1440), CGFloat(900))] {
            emit("resize-\(label)", RootView(controller: controller)
                    .frame(width: width, height: height))
        }

        // 스파이더 런 선택: 선택 테두리가 카드마다 겹쳐 그려지지 않고 런 전체를
        // 한 번에 감싸는지 눈으로 확인하는 표본(K·Q 위, J~8 선택).
        controller.newGame(kind: .spider)
        clear(controller.game)
        put(controller.game, .tableau, 0,
            [card(.king, .hearts), card(.queen, .spades), card(.jack, .spades),
             card(.ten, .spades), card(.nine, .spades), card(.eight, .spades)])
        put(controller.game, .tableau, 1, [card(.two, .clubs), card(.seven, .hearts)])
        put(controller.game, .tableau, 2, [card(.three, .diamonds), card(.six, .clubs)])
        controller.selection = Selection(pile: PileID(.tableau, 0), index: 2)
        controller.bump()
        emit("spider-selection-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        // 클론다이크·프리셀도 같은 런 선택 경로를 쓴다. 카드마다 테두리가 겹치지
        // 않는지 함께 확인하는 표본(두 게임 모두 K·Q 위, J~8 선택).
        for kind in [GameKind.klondike, .freeCell] {
            controller.newGame(kind: kind)
            clear(controller.game)
            put(controller.game, .tableau, 0,
                [card(.king, .hearts), card(.queen, .spades), card(.jack, .hearts),
                 card(.ten, .spades), card(.nine, .hearts), card(.eight, .spades)])
            controller.selection = Selection(pile: PileID(.tableau, 0), index: 2)
            controller.bump()
            emit("\(kind.rawValue)-selection-ko", RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH))
        }

        // 피라미드는 더미당 카드 한 장이라 선택이 겹치지 않는다. 한 장 선택
        // 테두리가 그대로 그려지는지 확인하는 표본.
        // 보물 카드는 금색 고리가 함께 그려져 선택 테두리와 구분이 어려우므로
        // 아래 줄부터 보물이 아닌 카드를 골라 선택 테두리만 보이게 한다.
        // 트라이픽스는 선택 상태 없이 누르는 즉시 카드를 걷으므로 해당 없음.
        controller.newGame(kind: .pyramid)
        let pyramidTarget = (0..<Pyramid.slotCount).reversed()
            .map { PileID(.pyramid, $0) }
            .first { id in
                guard let card = controller.game.pile(id).first else { return false }
                return !controller.isTreasure(card)
            }
        if let pile = pyramidTarget {
            controller.selection = Selection(pile: pile, index: 0)
        }
        controller.bump()
        emit("pyramid-selection-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        controller.newGame(kind: .klondike)
        for (theme, back) in [("wine", "chevron"), ("ocean", "stars"), ("plum", "waves")] {
            controller.settings.table = theme
            controller.settings.back = back
            board(.klondike)
        }

        // 카드 앞면 확대 — 모서리 인덱스와 첫 핍의 간격, 스페이드/클럽 한 붓 경로 확인용.
        emit("card-probe",
             VStack(spacing: 18) {
                 HStack(spacing: 18) {
                     CardFaceProbe(rank: .eight, suit: .spades, scale: 2.4)
                     CardFaceProbe(rank: .four, suit: .spades, scale: 2.4)
                     CardFaceProbe(rank: .ten, suit: .spades, scale: 2.4)
                     CardFaceProbe(rank: .nine, suit: .spades, scale: 2.4)
                 }
                 HStack(spacing: 18) {
                     CardFaceProbe(rank: .seven, suit: .hearts, scale: 2.4)
                     CardFaceProbe(rank: .ten, suit: .diamonds, scale: 2.4)
                     CardFaceProbe(rank: .three, suit: .clubs, scale: 2.4)
                     CardFaceProbe(rank: .ace, suit: .spades, scale: 2.4)
                 }
             }
             .padding(18)
             .background(Color(hex: "#1E5B3A")))

        // 카드 앞면 3종 비교 — 클래식 · 레터프레스 세로(A) · 레터프레스 가로(B).
        emit("card-faces",
             VStack(alignment: .leading, spacing: 14) {
                 ForEach(CardFaceStyle.allCases, id: \.self) { style in
                     VStack(alignment: .leading, spacing: 6) {
                         Text(L(style.titleKey))
                             .font(.system(size: 12, weight: .semibold))
                             .foregroundStyle(.white)
                         HStack(spacing: 14) {
                             CardFaceProbe(rank: .ace, suit: .spades, scale: 1.4, style: style)
                             CardFaceProbe(rank: .king, suit: .hearts, scale: 1.4, style: style)
                             CardFaceProbe(rank: .seven, suit: .diamonds, scale: 1.4, style: style)
                             CardFaceProbe(rank: .ten, suit: .clubs, scale: 1.4, style: style)
                         }
                     }
                 }
             }
             .padding(18)
             .background(Color(hex: "#1E5B3A")))

        // 카드 앞면 v3 Atelier — 대표 4장 + 뒷면, 52장 그리드, 코트, 핍, 8개 탁자.
        emit("atelier-hero",
             HStack(spacing: 18) {
                 CardFaceProbe(rank: .ace, suit: .hearts, scale: 2.4, style: .atelier)
                 CardFaceProbe(rank: .ten, suit: .clubs, scale: 2.4, style: .atelier)
                 CardFaceProbe(rank: .king, suit: .spades, scale: 2.4, style: .atelier)
                 CardFaceProbe(rank: .queen, suit: .hearts, scale: 2.4, style: .atelier)
                 CardBackProbe(key: "lattice", scale: 2.4)
             }
             .padding(18)
             .background(Color(hex: "#1E5B3A")))
        emit("atelier-grid", AtelierGridProbe())
        emit("atelier-court", AtelierCourtProbe())
        emit("atelier-pips", CardSheetProbe(style: .atelier))
        emit("atelier-tables", AtelierTablesProbe())
        emit("backs-8x8", BacksGridProbe())

        controller.settings.table = "green"
        controller.settings.back = "lattice"
        emit("settings-ko", SettingsView(controller: controller).frame(width: 540))
        emit("help-ko", HelpView(controller: controller)
                .environment(\.snapshotRender, true))

        // 별 클럽·도전 화면용 진행 데이터.
        let today = DailyClock.todayKey()
        var daily = DailyState()
        for offset in 0..<14 {
            let day = DailyClock.offset(today, by: -offset)
            for (position, kind) in GameKind.allCases.enumerated() {
                let stars = (offset + position) % 4
                let outcome: DailyOutcome
                if offset == 0 && position == 4 {
                    outcome = .lost
                } else if offset == 1 && position >= 3 {
                    outcome = .lost
                } else if offset == 2 && position == 2 {
                    outcome = .abandoned
                } else {
                    outcome = .won
                }
                let met = (0..<3).map { $0 < (outcome == .won ? stars : 0) }
                daily.recordDaily(day: day, kind: kind,
                                  result: DailyResult(outcome: outcome, score: 900,
                                                      time: 200, moves: 40, met: met))
            }
            let eventStars = (offset + 2) % 4
            let eventOutcome: DailyOutcome = offset == 3 ? .lost : .won
            daily.recordEvent(day: day,
                              result: DailyResult(outcome: eventOutcome, score: 1_200,
                                                  time: 180, moves: 35,
                                                  met: (0..<3).map {
                                                      $0 < (eventOutcome == .won
                                                            ? eventStars : 0)
                                                  }))
            // v0.5 보물·변형 표본: 오늘은 클론다이크 보물 완성, 어제는 스파이더.
            if offset < 3 {
                let treasureKind = offset == 0 ? GameKind.spider : GameKind.freeCell
                daily.recordTreasure(day: day, kind: treasureKind)
                daily.recordTwist(day: day)
            }
        }
        var missionDay = MissionDay()
        missionDay.finished = 2
        missionDay.wins = 1
        missionDay.cleanWins = 1
        missionDay.noHintWins = 1
        missionDay.score = 1_400
        missionDay.dailyWins = 1
        daily.setMissionDay(missionDay, for: today)
        var stats = Stats()
        for (position, kind) in GameKind.allCases.enumerated() {
            let variants = StatVariants.all(for: kind)
            for win in 0..<(12 + position * 7) {
                let variant = variants[win % variants.count]
                stats.recordWin(kind, options: variant.options,
                                score: 800 + win * 10, time: 300 - position * 10)
            }
        }
        // v0.7.4 이전 기록 표본: 클론다이크에 난이도를 알 수 없는 3판이 남아 있다.
        var legacyKlondike = stats.games[GameKind.klondike.rawValue] ?? GameStat()
        legacyKlondike.played += 3
        legacyKlondike.won += 2
        stats.games[GameKind.klondike.rawValue] = legacyKlondike
        var achievements = AchievementState()
        achievements.cleanWins = 8
        controller.restoreProgress(stats: stats, daily: daily, achievements: achievements)

        emit("stats-ko", StatsView(controller: controller))
        emit("daily-ko", DailyView(controller: controller)
                .environment(\.snapshotRender, true))
        emit("daily-past-ko",
             DailyView(controller: controller,
                       initialDay: controller.dailyWindowStart)
                .environment(\.snapshotRender, true))

        // 보물 금테 표본: 오늘의 보물 3장을 앞면으로 펼치고 일반 카드와 나란히 둔다.
        controller.newGame(kind: .klondike)
        let treasureHunt = TreasureHunt.make(day: today, kind: .klondike,
                                             options: controller.game.options)
        clear(controller.game)
        put(controller.game, .tableau, 0,
            treasureHunt.keys.map { card($0.rank, $0.suit) })
        put(controller.game, .tableau, 1,
            [card(.ace, .hearts), card(.king, .clubs), card(.seven, .diamonds)])
        put(controller.game, .foundation, 0, [card(.ace, .spades)])
        controller.bump()
        emit("daily-treasure-ko",
             RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        emit("daily-calendar-ko",
             DailyCalendarView(controller: controller,
                               selectedDay: .constant(today),
                               isPresented: .constant(true))
                .environment(\.colorScheme, .light)
                .background(Color.white)
                .frame(width: 340))
        emit("starclub-ko", StarClubView(controller: controller))

        // 컬렉션 진행 데이터(게임별 3판, 혼합 2판) + 미해결 표본.
        var collections = CollectionState()
        for (position, collection) in CollectionCatalog.gameCollections.enumerated() {
            for index in 0..<3 {
                let stars = 1 + (position + index) % 3
                collections.record(challengeID: collection.challenges[index].id,
                                   result: DailyResult(outcome: .won, score: 900,
                                                       time: 180, moves: 45,
                                                       met: (0..<3).map { $0 < stars }))
            }
            if position == 0 {
                collections.record(challengeID: collection.challenges[3].id,
                                   result: DailyResult(outcome: .lost, score: 120,
                                                       time: 240, moves: 70,
                                                       met: [false, false, false]))
            } else if position == 1 {
                collections.record(challengeID: collection.challenges[3].id,
                                   result: DailyResult(outcome: .won, score: 810,
                                                       time: 260, moves: 66,
                                                       met: [true, false, false]))
            }
        }
        for (position, collection) in CollectionCatalog.mixedCollections.prefix(3).enumerated() {
            for index in 0..<2 {
                let stars = 1 + (position + index) % 3
                collections.record(challengeID: collection.challenges[index].id,
                                   result: DailyResult(outcome: .won, score: 750,
                                                       time: 210, moves: 52,
                                                       met: (0..<3).map { $0 < stars }))
            }
            if position == 0 {
                collections.record(challengeID: collection.challenges[2].id,
                                   result: DailyResult(outcome: .lost, score: 90,
                                                       time: 200, moves: 60,
                                                       met: [false, false, false]))
            }
        }
        controller.restoreProgress(stats: stats, daily: daily,
                                   collections: collections, achievements: achievements)

        emit("collections-ko", CollectionsView(controller: controller)
                .environment(\.snapshotRender, true))
        if let detail = CollectionCatalog.collection(id: "game.klondike") {
            emit("collection-detail-ko",
                 CollectionDetailView(controller: controller,
                                      collection: detail,
                                      onBack: {}, onClose: {})
                    .frame(width: 920, height: 720)
                    .background(Color(nsColor: .windowBackgroundColor)))
        }

        controller.settings.language = .en
        emit("daily-en", DailyView(controller: controller)
                .environment(\.snapshotRender, true))
        emit("daily-calendar-en",
             DailyCalendarView(controller: controller,
                               selectedDay: .constant(today),
                               isPresented: .constant(true))
                .environment(\.colorScheme, .light)
                .background(Color.white)
                .frame(width: 340))
        emit("starclub-en", StarClubView(controller: controller))
        emit("collections-en", CollectionsView(controller: controller)
                .environment(\.snapshotRender, true))

        // v0.6·v0.7 여정 화면 표본.
        controller.settings.language = .ko
        var weekly = WeeklyState()
        let weekStart = WeekClock.start(day: today)
        for index in 0..<2 {
            _ = weekly.record(weekStart: weekStart, stage: index,
                              result: DailyResult(outcome: .won, score: 900,
                                                  time: 240, moves: 60,
                                                  met: [true, true, index == 0]))
        }
        var season = SeasonState()
        _ = season.claim(month: DailyClock.startOfMonth(today), tier: 0)
        var album = AlbumState()
        for _ in 0..<31 { _ = album.unlockNext() }
        var puzzles = PuzzleState()
        puzzles.record(puzzleID: "puzzle.klondike#0",
                       result: DailyResult(outcome: .won, score: 520, time: 210,
                                           moves: 92, met: [true, true, true]))
        puzzles.record(puzzleID: "puzzle.freeCell#0",
                       result: DailyResult(outcome: .won, score: 500, time: 240,
                                           moves: 96, met: [true, false, true]))
        puzzles.record(puzzleID: "puzzle.spider#0",
                       result: DailyResult(outcome: .lost, score: 210, time: 300,
                                           moves: 120, met: [false, false, false]))
        controller.restoreProgress(stats: stats, daily: daily,
                                   collections: collections, achievements: achievements,
                                   weekly: weekly, season: season,
                                   album: album, puzzles: puzzles)
        for tab in JourneyTab.allCases where tab != .retry {
            emit("journey-\(tab.rawValue)-ko",
                 JourneyView(controller: controller, tab: .constant(tab))
                    .environment(\.snapshotRender, true))
        }

        // 재도전 표본: 이번 주 원정대를 실패 상태로 만들고 목록을 그린다.
        _ = weekly.record(weekStart: weekStart, stage: 2,
                          result: DailyResult(outcome: .lost, score: 300,
                                              time: 320, moves: 90,
                                              met: [true, false, false]))
        _ = weekly.record(weekStart: weekStart, stage: 2,
                          result: DailyResult(outcome: .lost, score: 240,
                                              time: 340, moves: 96,
                                              met: [true, false, false]))
        controller.restoreProgress(stats: stats, daily: daily,
                                   collections: collections, achievements: achievements,
                                   weekly: weekly, season: season,
                                   album: album, puzzles: puzzles)
        emit("journey-retry-ko",
             JourneyView(controller: controller, tab: .constant(.retry))
                .environment(\.snapshotRender, true))
        controller.settings.language = .en
        emit("journey-retry-en",
             JourneyView(controller: controller, tab: .constant(.retry))
                .environment(\.snapshotRender, true))
        emit("journey-weekly-en",
             JourneyView(controller: controller, tab: .constant(.weekly))
                .environment(\.snapshotRender, true))
        controller.settings.language = .ko

        // 진행 중 도전 배너.
        controller.settings.language = .ko
        controller.settings.table = "green"
        controller.settings.back = "lattice"
        controller.startDaily(kind: .freeCell, day: DailyClock.offset(today, by: -15))
        emit("banner-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        // 도전 결과 패널(별 3개 중 달성한 만큼 표시).
        controller.startDaily(kind: .klondike, day: DailyClock.offset(today, by: -16))
        clear(controller.game)
        for (position, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, position,
                Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        emit("challenge-win-ko", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        controller.settings.language = .en
        controller.newGame(kind: .klondike)
        emit("klondike-en", RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH))

        // 난이도 선택 상자 표본: 스파이더 4무늬(전문가)가 체크된 상태.
        controller.settings.language = .ko
        controller.newGame(kind: .spider, options: GameOptions(spiderSuits: 4))
        emit("difficulty-picker-ko",
             DifficultyPickerView(controller: controller,
                                  variants: controller.difficultyVariants,
                                  onPick: { _ in })
                .padding(10)
                .background(Color(nsColor: .windowBackgroundColor)))

        emit("cards-ko", CardSheetProbe())

        print("PNG \(index - 1)장 → \(dir.path)")
        return 0
    }

    static func bench() -> Int32 {
        let temp = NSTemporaryDirectory() + "ms-solitaire-bench-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        setenv("MS_SOLITAIRE_DATA_DIR", temp, 1)
        setenv("MS_SOLITAIRE_DISABLE_SOUND", "1", 1)
        GameController.dataDirectoryOverride = URL(fileURLWithPath: temp, isDirectory: true)
        defer {
            GameController.dataDirectoryOverride = nil
            unsetenv("MS_SOLITAIRE_DATA_DIR")
            unsetenv("MS_SOLITAIRE_DISABLE_SOUND")
            try? FileManager.default.removeItem(atPath: temp)
        }

        let coldStart = CACurrentMediaTime()
        let controller = GameController()
        let coldStartMs = (CACurrentMediaTime() - coldStart) * 1_000
        controller.newGame(kind: .spider)
        let count = controller.game.piles.reduce(0) { $0 + $1.cards.count }

        let layoutLoops = 200
        var start = CACurrentMediaTime()
        for _ in 0..<layoutLoops {
            _ = BoardLayout.make(game: controller.game, kind: .spider)
        }
        let layoutMs = (CACurrentMediaTime() - start) * 1_000 / Double(layoutLoops)

        // ImageRenderer는 같은 content를 캐시하므로, 매 회 새 렌더러와 미세하게 다른
        // content를 만들어 실제 래스터화 비용을 측정한다.
        func measure<V: View>(_ view: (Int) -> V, loops: Int) -> Double {
            let warmup = ImageRenderer(content: view(-1))
            warmup.scale = 1
            _ = warmup.cgImage
            let begin = CACurrentMediaTime()
            for i in 0..<loops {
                let renderer = ImageRenderer(content: view(i))
                renderer.scale = 1
                _ = renderer.cgImage
            }
            return (CACurrentMediaTime() - begin) * 1_000 / Double(loops)
        }

        let boardMs = measure({ i in
            BoardView(controller: controller)
                .frame(width: BoardLayout.designWidth, height: BoardLayout.designHeight)
                .offset(x: CGFloat(i % 2) * 0.01)
        }, loops: 20)
        let rootMs = measure({ i in
            RootView(controller: controller)
                .frame(width: Metrics.windowW, height: Metrics.windowH)
                .offset(x: CGFloat(i % 2) * 0.01)
        }, loops: 10)

        let snapshot = controller.game.snapshot()
        let encodeLoops = 100
        start = CACurrentMediaTime()
        for _ in 0..<encodeLoops {
            _ = try? JSONEncoder().encode(snapshot)
        }
        let encodeMs = (CACurrentMediaTime() - start) * 1_000 / Double(encodeLoops)

        // 재도전 목록은 최근 기록이 아무리 많아도 오늘 것만 훑는다.
        var retryDaily = DailyState()
        let benchToday = DailyClock.todayKey()
        for offset in 0..<60 {
            let day = DailyClock.offset(benchToday, by: -offset)
            for kind in GameKind.allCases {
                retryDaily.recordDaily(
                    day: day, kind: kind,
                    result: DailyResult(outcome: .lost, score: 100, time: 60,
                                        moves: 20, met: [false, false, false]))
            }
        }
        let retryLoops = 100
        start = CACurrentMediaTime()
        for _ in 0..<retryLoops {
            _ = RetryCatalog.items(daily: retryDaily,
                                   collections: CollectionState(),
                                   puzzles: PuzzleState(),
                                   weeklyRun: nil,
                                   weekStart: WeekClock.start(day: benchToday),
                                   today: benchToday)
        }
        let retryMs = (CACurrentMediaTime() - start) * 1_000 / Double(retryLoops)

        let memoryMB = footprintMB()
        print(String(format: "BENCH spider %d장 · layout %.2f ms · board %.2f ms · root %.2f ms · encode %.2f ms · retry %.2f ms · memory %.1f MB · cold %.2f ms",
                     count, layoutMs, boardMs, rootMs, encodeMs, retryMs,
                     memoryMB, coldStartMs))
        return 0
    }

    /// 이 프로세스의 실제 메모리 사용량(phys_footprint, MB). 성능 예산 300MB 판정에 쓴다.
    private static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1_048_576
    }

    private static func write<V: View>(view: V, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else {
            print("렌더 실패: \(url.lastPathComponent)")
            return
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }

    static func run() -> Int32 {
        let temp = NSTemporaryDirectory() + "ms-solitaire-selftest-\(UUID().uuidString)"
        try? FileManager.default.createDirectory(atPath: temp, withIntermediateDirectories: true)
        setenv("MS_SOLITAIRE_DATA_DIR", temp, 1)
        setenv("MS_SOLITAIRE_DISABLE_SOUND", "1", 1)
        GameController.dataDirectoryOverride = URL(fileURLWithPath: temp, isDirectory: true)
        defer {
            GameController.dataDirectoryOverride = nil
            unsetenv("MS_SOLITAIRE_DATA_DIR")
            unsetenv("MS_SOLITAIRE_DISABLE_SOUND")
            try? FileManager.default.removeItem(atPath: temp)
        }

        installDeterministicContentGenerator()
        print("MS-Solitaire — 자체 검사 시작")
        checkLocalization()
        checkSettings()
        checkGameDifficulty()
        checkSound()
        checkLayouts()
        checkResizableWindow()
        checkAccessibility()
        checkShortcuts()
        checkSheetSizing()
        checkHitTest()
        checkFactory()
        checkKlondike()
        checkFreeCell()
        checkSpider()
        checkPyramid()
        checkTriPeaks()
        checkYukon()
        checkMotion()
        checkUndo()
        checkLossUndo()
        checkSaveRestore()
        checkSaveAll()
        checkConfirmFlow()
        checkDifficultySwitch()
        checkWinFlow()
        checkStatsModel()
        checkChallenges()
        checkContentClock()
        checkVerifiedSeeds()
        checkStarClub()
        checkAchievements()
        checkDailyFlow()
        checkDailyWin()
        checkDailyCalendar()
        checkDailyExtras()
        checkRetry()
        checkCollections()
        checkCollectionFlow()
        checkCollectionPersistence()
        checkWeekly()
        checkSeason()
        checkAlbum()
        checkPuzzles()
        checkRanks()
        checkJourneyFlow()
        checkClimbFlow()
        checkChallengePersistence()
        checkAutoPlay()
        checkRestart()
        checkClock()
        checkTimeoutUndo()
        checkCardArt()
        checkAtelierCardArt()
        checkCardFaceBitmap()
        checkCardBackBitmap()
        checkRender()
        checkResetAllData()
        checkContentBook()

        print("")
        if failures.isEmpty {
            print("검사 \(passed)/\(passed) 통과")
            return 0
        }
        for line in failures { print("실패: \(line)") }
        print("검사 \(passed)/\(passed + failed) 통과 · 실패 \(failed)")
        return 1
    }

    // MARK: 도우미

    /// 자체 검사는 결정적 의사 난수로 콘텐츠 시드를 만들어 실행마다 같은 결과를 낸다.
    /// 실제 앱은 `ContentBook.generator` 기본값(시스템 난수)을 그대로 쓴다.
    private static func installDeterministicContentGenerator() {
        var state: UInt64 = 0x5EED_2026_0C0F_FFEE
        ContentBook.shared.generator = {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private static func expect(_ condition: Bool, _ name: String, _ detail: String = "") {
        if condition {
            passed += 1
            print("  · \(name)")
        } else {
            failed += 1
            failures.append("\(name) \(detail)")
            print("  × \(name) \(detail)")
        }
    }

    private static func clear(_ game: BaseGame) {
        for i in game.piles.indices {
            game.piles[i].cards.removeAll()
        }
    }

    private static func put(_ game: BaseGame, _ kind: PileKind, _ index: Int, _ cards: [Card]) {
        game.setCards(PileID(kind, index), cards)
    }

    private static func card(_ rank: Rank, _ suit: Suit, up: Bool = true) -> Card {
        Card(id: rank.rawValue * 4 + suit.rawValue, suit: suit, rank: rank, isFaceUp: up)
    }

    // MARK: 카드 그림 검사용

    /// 카드 앞면 하나를 확대해 그리는 검사용 뷰. 실제 `drawCardFace`를 그대로 쓴다.
    struct CardFaceProbe: View {
        let rank: Rank
        let suit: Suit
        let scale: CGFloat
        /// 기본은 레터프레스 세로(A안) — 기존 확대·간격 검사의 기준.
        var style: CardFaceStyle = .letterpress

        var body: some View {
            Canvas { context, _ in
                var ctx = context
                ctx.scaleBy(x: scale, y: scale)
                drawCardFace(&ctx, card: Card(id: 0, suit: suit, rank: rank),
                             rect: CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH),
                             style: style)
            }
            .frame(width: Metrics.cardW * scale, height: Metrics.cardH * scale)
            .background(Color.white)
        }
    }

    /// 1~10 핍 배치를 한 장에 모아 겹침·이음매를 눈으로 확인하는 표본.
    struct CardSheetProbe: View {
        var style: CardFaceStyle = .letterpress

        var body: some View {
            VStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(1...10, id: \.self) { value in
                            CardFaceProbe(rank: Rank(rawValue: value)!,
                                          suit: row == 0 ? .spades : .hearts,
                                          scale: 1, style: style)
                        }
                    }
                }
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// 카드 뒷면 하나를 확대해 그리는 표본(Atelier 대비 확인용).
    struct CardBackProbe: View {
        let key: String
        let scale: CGFloat

        var body: some View {
            let theme = backThemes[key] ?? backThemes["lattice"]!
            Canvas { context, _ in
                var ctx = context
                ctx.scaleBy(x: scale, y: scale)
                let rect = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)
                if let image = CardBackImage.image(style: key, theme: theme,
                                                   size: Metrics.cardSize, displayScale: 2) {
                    drawCardBack(&ctx, rect: rect, style: key, theme: theme, image: image)
                }
            }
            .frame(width: Metrics.cardW * scale, height: Metrics.cardH * scale)
            .background(Color.white)
        }
    }

    /// Atelier 52장 그리드 표본(4행 × 13열).
    struct AtelierGridProbe: View {
        var body: some View {
            VStack(spacing: 6) {
                ForEach([Suit.spades, .hearts, .clubs, .diamonds], id: \.self) { suit in
                    HStack(spacing: 6) {
                        ForEach(Rank.allCases, id: \.self) { rank in
                            CardFaceProbe(rank: rank, suit: suit, scale: 0.72,
                                          style: .atelier)
                        }
                    }
                }
            }
            .padding(12)
            .background(Color(hex: "#1E5B3A"))
        }
    }

    /// Atelier 코트 12장(K/Q/J × 4무늬) 확대 표본.
    struct AtelierCourtProbe: View {
        var body: some View {
            VStack(spacing: 10) {
                ForEach([Rank.king, .queen, .jack], id: \.self) { rank in
                    HStack(spacing: 10) {
                        ForEach([Suit.spades, .hearts, .clubs, .diamonds], id: \.self) { suit in
                            CardFaceProbe(rank: rank, suit: suit, scale: 1.2,
                                          style: .atelier)
                        }
                    }
                }
            }
            .padding(14)
            .background(Color(hex: "#1E5B3A"))
        }
    }

    /// 8개 탁자 위 대표 4장(A♥·10♣·K♠·Q♥) + 뒷면 1장 표본.
    struct AtelierTablesProbe: View {
        private let rows = [["green", "blue", "dark", "wine"],
                            ["ocean", "plum", "royal", "ember"]]

        var body: some View {
            VStack(spacing: 12) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 12) {
                        ForEach(rows[row], id: \.self) { key in
                            AtelierTableTile(key: key)
                        }
                    }
                }
            }
            .padding(14)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    struct AtelierTableTile: View {
        let key: String

        var body: some View {
            let theme = tableThemes[key] ?? tableThemes["green"]!
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    CardFaceProbe(rank: .ace, suit: .hearts, scale: 0.6, style: .atelier)
                    CardFaceProbe(rank: .ten, suit: .clubs, scale: 0.6, style: .atelier)
                    CardFaceProbe(rank: .king, suit: .spades, scale: 0.6, style: .atelier)
                    CardFaceProbe(rank: .queen, suit: .hearts, scale: 0.6, style: .atelier)
                    CardBackProbe(key: "lattice", scale: 0.6)
                }
                Text(key)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(10)
            .background(LinearGradient(colors: [theme.top, theme.bottom],
                                       startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    /// 8개 탁자 × 8개 뒷면 조합 표본.
    struct BacksGridProbe: View {
        var body: some View {
            VStack(spacing: 6) {
                ForEach(tableKeys, id: \.self) { table in
                    let theme = tableThemes[table] ?? tableThemes["green"]!
                    VStack(alignment: .leading, spacing: 4) {
                        Text(table)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                        HStack(spacing: 5) {
                            ForEach(backKeys, id: \.self) { key in
                                CardBackProbe(key: key, scale: 0.55)
                            }
                        }
                    }
                    .padding(8)
                    .background(LinearGradient(colors: [theme.top, theme.bottom],
                                               startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// 탁자 배경 위에 뒷면 하나를 그리는 8×8 검사용 조각.
    struct BackTileProbe: View {
        let table: String
        let back: String

        var body: some View {
            let theme = tableThemes[table] ?? tableThemes["green"]!
            ZStack {
                LinearGradient(colors: [theme.top, theme.bottom],
                               startPoint: .top, endPoint: .bottom)
                CardBackProbe(key: back, scale: 0.6)
            }
            .frame(width: 68, height: 87)
        }
    }

    /// Atelier 무늬 하나만 확대해 한 덩어리·구멍 없음 검사에 쓰는 뷰.
    struct AtelierSuitProbe: View {
        let suit: Suit
        let size: CGFloat
        var frameSize: CGFloat = 160

        var body: some View {
            Canvas { context, canvasSize in
                let ctx = context
                if let path = AtelierSuitArt.path(suit, cx: canvasSize.width / 2,
                                                  cy: canvasSize.height / 2,
                                                  size: size) {
                    ctx.fill(path, with: .color(.black))
                }
            }
            .frame(width: frameSize, height: frameSize)
            .background(Color.white)
        }
    }

    /// 무늬 하나만 확대해 그리는 검사용 뷰(핍 크기별 이음매 확인).
    struct SuitProbe: View {
        let suit: Suit
        let size: CGFloat
        let scale: CGFloat

        var body: some View {
            Canvas { context, _ in
                var ctx = context
                ctx.scaleBy(x: scale, y: scale)
                drawSuit(&ctx, suit: suit, cx: size, cy: size, size: size, color: .black)
            }
            .frame(width: size * 2 * scale, height: size * 2 * scale)
            .background(Color.white)
        }
    }

    /// CGImage를 위→아래 순서의 회색 픽셀로 읽는다.
    private static func grayPixels(_ image: CGImage) -> (w: Int, h: Int, data: [UInt8])? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var data = [UInt8](repeating: 255, count: w * h)
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h,
                                      bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            // 투명 배경 이미지를 회색 문맥에 그리면 바깥이 검게 남아 카드와 붙는다.
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // CGBitmapContext의 메모리는 위→아래 순서다(좌표계만 아래→위). 그대로 그린다.
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? (w, h, data) : nil
    }

    /// 영역 안의 어두운 픽셀 덩어리(4방향 연결) 수와 각 덩어리의 x 범위.
    private static func darkBlobs(_ px: (w: Int, h: Int, data: [UInt8]),
                                  x0: Int, y0: Int, x1: Int, y1: Int)
        -> [(minX: Int, maxX: Int, minY: Int, maxY: Int, count: Int)] {
        let w = px.w
        let width = max(0, x1 - x0), height = max(0, y1 - y0)
        guard width > 0, height > 0 else { return [] }
        var seen = [Bool](repeating: false, count: width * height)
        func dark(_ x: Int, _ y: Int) -> Bool {
            guard x >= x0, x < x1, y >= y0, y < y1 else { return false }
            return px.data[y * w + x] < 100
        }
        var blobs: [(Int, Int, Int, Int, Int)] = []
        for y in 0..<height {
            for x in 0..<width where dark(x0 + x, y0 + y) && !seen[y * width + x] {
                var stack = [(x, y)]
                seen[y * width + x] = true
                var minX = x, maxX = x, minY = y, maxY = y, count = 0
                while let (cx, cy) = stack.popLast() {
                    count += 1
                    minX = min(minX, cx); maxX = max(maxX, cx)
                    minY = min(minY, cy); maxY = max(maxY, cy)
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let nx = cx + dx, ny = cy + dy
                        if dark(x0 + nx, y0 + ny) && !seen[ny * width + nx] {
                            seen[ny * width + nx] = true
                            stack.append((nx, ny))
                        }
                    }
                }
                if count > 20 { blobs.append((minX, maxX, minY, maxY, count)) }
            }
        }
        return blobs.map { (minX: x0 + $0.0, maxX: x0 + $0.1,
                            minY: y0 + $0.2, maxY: y0 + $0.3, count: $0.4) }
    }

    // MARK: 검사

    private static func checkLocalization() {
        let en = L10n.shared.table("en")
        let ko = L10n.shared.table("ko")
        expect(en.count > 100, "영어 문자열 로드", "\(en.count)개")
        expect(ko.count > 100, "한국어 문자열 로드", "\(ko.count)개")
        let enKeys = Set(en.keys)
        let koKeys = Set(ko.keys)
        expect(enKeys == koKeys, "en/ko 키 일치",
               "en만 \(enKeys.subtracting(koKeys).sorted()) / ko만 \(koKeys.subtracting(enKeys).sorted())")
        expect(en.count == 697 && ko.count == 697, "문자열 키 수 697:697",
               "en \(en.count) / ko \(ko.count)")
        expect(en["face.atelier"] == "Atelier" && ko["face.atelier"] == "아틀리에",
               "face.atelier 번역",
               "\(en["face.atelier"] ?? "nil") / \(ko["face.atelier"] ?? "nil")")

        var missing: [String] = []
        for key in en.keys where ko[key] == nil || ko[key]!.isEmpty {
            missing.append(key)
        }
        expect(missing.isEmpty, "번역 누락 없음", missing.sorted().joined(separator: ","))

        let controller = GameController()
        controller.settings.language = .ko
        expect(L10n.shared.code == "ko", "한국어 전환")
        expect(L("action.new") == "새 게임", "한국어 문구", L("action.new"))
        controller.settings.language = .en
        expect(L10n.shared.code == "en", "영어 복귀")
        expect(L("action.new") == "New Game", "영어 문구", L("action.new"))
    }

    private static func checkSettings() {
        // v0.1.0 설정 파일(soundEnabled 키 없음)을 읽어도 기존 값이 살아 있어야 한다.
        let legacy = #"{"table":"blue","back":"rays","language":"ko","klondikeDraw":3,"spiderSuits":2}"#
        if let data = legacy.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(decoded.table == "blue", "기존 설정 테이블 유지", decoded.table)
            expect(decoded.back == "rays", "기존 설정 카드 뒷면 유지", decoded.back)
            expect(decoded.language == .ko, "기존 설정 언어 유지", decoded.language.rawValue)
            expect(decoded.klondikeDraw == 3 && decoded.spiderSuits == 2,
                   "기존 설정 난이도 유지")
            expect(decoded.soundEnabled, "효과음 기본 켜짐")
            expect(decoded.face == CardFaceStyle.atelier.rawValue,
                   "face 키 없는 레거시 설정은 아틀리에 기본", decoded.face)
        } else {
            expect(false, "기존 설정 디코딩", legacy)
        }

        expect(AppSettings().face == CardFaceStyle.atelier.rawValue,
               "새 설정 기본 앞면은 아틀리에", AppSettings().face)
        expect(CardFaceStyle.allCases.count == 4 &&
               Set(CardFaceStyle.allCases.map(\.rawValue)) ==
               ["classic", "letterpress", "letterpressHorizontal", "atelier"],
               "카드 앞면 스타일 4종", CardFaceStyle.allCases.map(\.rawValue).joined(separator: ","))

        var faceSettings = AppSettings()
        faceSettings.face = CardFaceStyle.letterpressHorizontal.rawValue
        if let data = try? JSONEncoder().encode(faceSettings),
           let back = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(back.face == CardFaceStyle.letterpressHorizontal.rawValue,
                   "카드 앞면 설정 저장·복원", back.face)
        } else {
            expect(false, "카드 앞면 설정 인코딩")
        }
        if let data = #"{"face":"classic"}"#.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(decoded.face == CardFaceStyle.classic.rawValue,
                   "저장된 클래식 앞면 설정 존중", decoded.face)
        } else {
            expect(false, "명시적 앞면 설정 디코딩")
        }
        expect(CardFaceStyle(setting: "atelier") == .atelier, "아틀리에 설정값 해석")
        for style in CardFaceStyle.allCases {
            expect(L(style.titleKey) != style.titleKey, "카드 앞면 이름 번역 \(style.rawValue)",
                   L(style.titleKey))
        }
        expect(CardFaceStyle(setting: "unknown") == .classic, "알 수 없는 앞면 값은 클래식")

        let controller = GameController()
        controller.settings.soundEnabled = false
        expect(!controller.settings.soundEnabled, "효과음 끄기")
        controller.settings.soundEnabled = true
        expect(controller.settings.soundEnabled, "효과음 켜기")
    }

    private static func checkGameDifficulty() {
        func tier(_ kind: GameKind, draw: Int = 1, suits: Int = 1) -> Int {
            GameDifficulty.tier(for: kind,
                                options: GameOptions(klondikeDraw: draw, spiderSuits: suits))
        }

        expect(tier(.klondike, draw: 1) == 1 && tier(.klondike, draw: 3) == 2,
               "클론다이크 1장 보통·3장 어려움")
        expect(tier(.freeCell) == 1, "프리셀 보통")
        expect(tier(.pyramid) == 1, "피라미드 보통")
        expect(tier(.triPeaks) == 0, "트라이픽스 쉬움")
        expect(tier(.spider, suits: 1) == 1 && tier(.spider, suits: 2) == 2
               && tier(.spider, suits: 4) == 3, "스파이더 무늬별 난이도")

        let all = GameKind.allCases.flatMap { kind -> [Int] in
            switch kind {
            case .klondike: return [1, 3].map { tier(kind, draw: $0) }
            case .spider: return [1, 2, 4].map { tier(kind, suits: $0) }
            default: return [tier(kind)]
            }
        }
        expect(all.allSatisfy { (0...3).contains($0) }, "게임 난이도 0~3")
        expect((0...3).allSatisfy {
            L(DifficultyScale.titleKey($0)) != DifficultyScale.titleKey($0)
        }, "게임 난이도 이름 번역")
    }

    private static func checkSound() {
        let effects: [SoundEffect] = [.select, .place, .draw, .deal, .undo,
                                      .invalid, .hint, .win, .lose]
        let available = effects.filter { SoundPlayer.shared.isAvailable($0) }
        expect(available.count == effects.count, "효과음 9종 WAV 준비",
               "\(available.count)/\(effects.count)")
    }

    private static func checkLayouts() {
        for kind in GameKind.allCases {
            let game = GameFactory.make(kind: kind, seed: 2026)
            let layout = BoardLayout.make(game: game, kind: kind)
            expect(!layout.cards.isEmpty, "\(kind.rawValue) 레이아웃 카드", "\(layout.cards.count)장")

            let bounds = CGRect(x: 0, y: 0,
                                width: BoardLayout.designWidth,
                                height: BoardLayout.designHeight)
            let outside = layout.cards.filter { !bounds.contains($0.rect.insetBy(dx: -0.5, dy: -0.5)) }
            expect(outside.isEmpty, "\(kind.rawValue) 카드가 판 안에 있음",
                   outside.prefix(2).map(\.pile.description).joined(separator: ","))

            expect(layout.stockRect != .zero || kind == .freeCell || kind == .yukon,
                   "\(kind.rawValue) 스톡 위치")

            if kind == .pyramid {
                let xs = layout.cards.filter { $0.pile.kind == .pyramid }.map(\.rect)
                let width = (xs.map(\.maxX).max() ?? 0) - (xs.map(\.minX).min() ?? 0)
                expect(width >= 780, "피라미드 가로로 넓게 펼침", "\(Int(width))")
                let bottom = layout.cards
                    .filter { $0.pile.kind == .pyramid && Pyramid.row(of: $0.pile.index) == 6 }
                    .sorted { $0.pile.index < $1.pile.index }
                let separated = zip(bottom, bottom.dropFirst())
                    .allSatisfy { $0.rect.maxX <= $1.rect.minX + 0.5 }
                expect(separated, "피라미드 아래 행 카드가 서로 겹치지 않음")
            }

            let expected: Int
            switch kind {
            case .klondike: expected = 28
            case .freeCell: expected = 52
            case .spider: expected = 54
            case .pyramid: expected = 29 // 28 + 앞면 스톡 맨 위 1장
            case .triPeaks: expected = 29 // 28 + 웨이스트 1장
            case .yukon: expected = 52
            }
            expect(layout.cards.count == expected, "\(kind.rawValue) 표시 카드 수",
                   "\(layout.cards.count) / \(expected)")

            // 선택 테두리는 카드별이 아니라 런 전체를 한 번에 감싼다.
            if let last = layout.cards.last {
                expect(layout.selectionRect(pile: last.pile, index: last.index) == last.rect,
                       "\(kind.rawValue) 한 장 선택 테두리")
            }
            let piles = Dictionary(grouping: layout.cards, by: \.pile)
            if let (pile, spots) = piles.first(where: { $0.value.count >= 3 }) {
                let run = spots.sorted { $0.index < $1.index }
                let rect = layout.selectionRect(pile: pile, index: run[1].index)
                expect(rect == CGRect(x: run[1].rect.minX, y: run[1].rect.minY,
                                      width: run[1].rect.width,
                                      height: run.last!.rect.maxY - run[1].rect.minY),
                       "\(kind.rawValue) 런 선택 테두리가 카드마다가 아니라 한 번",
                       "\(rect.map { "\(Int($0.minY))~\(Int($0.maxY))" } ?? "nil")")
            }
        }
    }

    /// 창 크기 조절: 최소 960×680·기본 1080×760·확대에서 판이 비율을 지켜 들어간다.
    private static func checkResizableWindow() {
        expect(Metrics.windowW == 1080 && Metrics.windowH == 760,
               "기본 창 크기 1080×760 유지")
        expect(Metrics.windowMinW == 960 && Metrics.windowMinH == 680,
               "최소 창 크기 960×680")
        let game = GameFactory.make(kind: .spider, seed: 2026)
        let layout = BoardLayout.make(game: game, kind: .spider)
        let chrome = Metrics.topBar + Metrics.bottomBar
        let sizes: [(String, CGSize)] = [
            ("최소", CGSize(width: Metrics.windowMinW, height: Metrics.windowMinH - chrome)),
            ("기본", CGSize(width: Metrics.windowW, height: Metrics.windowH - chrome)),
            ("확대", CGSize(width: 1500, height: 1100 - chrome)),
            ("초대형", CGSize(width: 3000, height: 1800)),
        ]
        var scales: [CGFloat] = []
        for (name, size) in sizes {
            let viewport = BoardViewport.fit(size: size)
            expect(viewport.scale > 0 && viewport.scale <= BoardViewport.maxScale + 0.001,
                   "\(name) 판 배율 유효", "\(viewport.scale)")
            let design = CGRect(x: 0, y: 0, width: BoardLayout.designWidth,
                                height: BoardLayout.designHeight)
            let view = viewport.viewRect(design)
            expect(view.minX >= -0.5 && view.minY >= -0.5
                   && view.maxX <= size.width + 0.5 && view.maxY <= size.height + 0.5,
                   "\(name) 판이 창 안에 맞음", "\(view) / \(size)")
            let cardsInside = layout.cards.allSatisfy { spot in
                let mapped = viewport.viewRect(spot.rect)
                return mapped.minX >= view.minX - 0.5 && mapped.maxX <= view.maxX + 0.5
                    && mapped.minY >= view.minY - 0.5 && mapped.maxY <= view.maxY + 0.5
            }
            expect(cardsInside, "\(name) 카드가 판 안에 있음")
            let probe = CGPoint(x: 432, y: 321)
            let back = viewport.logicalPoint(viewport.viewPoint(probe))
            expect(abs(back.x - probe.x) < 0.001 && abs(back.y - probe.y) < 0.001,
                   "\(name) 화면·논리 좌표 왕복")
            scales.append(viewport.scale)
        }
        expect(scales[0] < scales[1] && scales[1] < scales[2] && scales[2] <= scales[3],
               "창을 키우면 판도 비례해 커짐", "\(scales)")
        expect(abs(scales[3] - BoardViewport.maxScale) < 0.001,
               "아주 큰 창은 최대 배율 제한", "\(scales[3])")
        let capped = BoardViewport.fit(size: sizes[3].1)
        expect(capped.offset.x > 0 && capped.offset.y > 0,
               "최대 배율에서 판을 가운데 정렬")
        let minViewport = BoardViewport.fit(size: sizes[0].1)
        expect(Metrics.cardW * minViewport.scale >= 64
               && Metrics.cardH * minViewport.scale >= 90,
               "최소 창에서도 카드를 읽을 만한 크기",
               "\(Metrics.cardW * minViewport.scale)×\(Metrics.cardH * minViewport.scale)")
    }

    /// VoiceOver 문구: 카드·자리·판 라벨과 힌트가 두 언어 모두 비어 있지 않다.
    private static func checkAccessibility() {
        let original = L10n.shared.code
        defer { L10n.shared.set(code: original) }
        for code in ["en", "ko"] {
            L10n.shared.set(code: code)
            let pile = PileID(.tableau, 0)
            let card = Card(id: 0, suit: .hearts, rank: .queen)
            let faceUp = AccessibilityText.cardLabel(card: card, pile: pile, faceUp: true)
            let faceDown = AccessibilityText.cardLabel(card: card, pile: pile, faceUp: false)
            expect(faceUp.contains(AccessibilityText.pileName(pile))
                   && faceUp.contains(AccessibilityText.rankName(.queen))
                   && faceUp.contains(AccessibilityText.suitName(.hearts))
                   && faceUp != "a11y.card.faceUp",
                   "\(code) 앞면 카드 접근성 라벨", faceUp)
            expect(faceDown.contains(AccessibilityText.pileName(pile))
                   && faceDown != faceUp,
                   "\(code) 뒷면 카드 접근성 라벨", faceDown)
            expect(!AccessibilityText.boardHint.isEmpty
                   && AccessibilityText.boardHint != "a11y.board.hint",
                   "\(code) 판 접근성 힌트", AccessibilityText.boardHint)
            expect(!AccessibilityText.cardHint.isEmpty
                   && AccessibilityText.cardHint != "a11y.card.hint",
                   "\(code) 카드 접근성 힌트")
            for pileKind in PileKind.allCases {
                let name = AccessibilityText.pileName(PileID(pileKind, 0))
                expect(!name.isEmpty && !name.hasPrefix("a11y."),
                       "\(code) 자리 이름 \(pileKind.rawValue)", name)
            }
            for rank in [Rank.ace, .jack, .queen, .king] {
                let name = AccessibilityText.rankName(rank)
                expect(!name.isEmpty && !name.hasPrefix("a11y."),
                       "\(code) 랭크 이름 \(rank.label)", name)
            }
        }
        L10n.shared.set(code: original)
    }

    /// 키보드 단축키 매핑: 모든 동작에 단축키가 있고 조합이 겹치지 않는다.
    private static func checkShortcuts() {
        let all = GameShortcuts.all
        let displays = all.map(\.display)
        expect(Set(displays).count == displays.count, "단축키 조합 중복 없음",
               displays.joined(separator: " "))
        for action in ShortcutAction.allCases where action != .switchGame {
            expect(GameShortcuts.menu.contains { $0.action == action },
                   "메뉴 동작 단축키 \(action.rawValue)")
        }
        expect(GameShortcuts.undo.display == "⌘Z", "실행 취소 단축키")
        expect(GameShortcuts.redo.display == "⇧⌘Z", "다시 실행 단축키")
        expect(GameShortcuts.newGame.display == "⌘N", "새 게임 단축키")
        expect(GameShortcuts.hint.display == "⇧⌘H", "힌트 단축키")
        expect(GameShortcuts.autoFinish.display == "⇧⌘F", "자동 완성 단축키")
        expect(GameShortcuts.switchGameShortcuts.count == GameKind.allCases.count,
               "게임 전환 단축키가 게임 수와 같음")
        for (index, kind) in GameKind.allCases.enumerated() {
            let shortcut = GameShortcuts.switchGameShortcut(at: index)
            expect(shortcut.key == Character("\(index + 1)"),
                   "\(kind.rawValue) 전환 단축키 ⌘\(index + 1)")
        }
    }

    private static func checkSheetSizing() {
        expect(Metrics.sheetHeight(720, available: 900) == 720,
               "넉넉하면 원래 높이 유지")
        expect(Metrics.sheetHeight(720, available: 660) == 660,
               "창이 작으면 그만큼 줄임")
        expect(Metrics.sheetHeight(720, available: 400) == 480,
               "너무 작아지지 않게 최소 높이")
        expect(Metrics.sheetHeight(580, available: 900) == 580,
               "낮은 시트는 그대로")
        expect(Metrics.sheetHeight(740, available: 900) == 740,
               "도움말 시트도 화면에 들어가면 그대로")
        expect(Metrics.sheetHeight(740, available: 700) == 700,
               "도움말 시트는 창에 맞춰 줄임")
    }

    private static func checkHitTest() {
        let game = GameFactory.make(kind: .klondike, seed: 42)
        let layout = BoardLayout.make(game: game, kind: .klondike)
        let top = game.pile(PileID(.tableau, 6)).last!
        let spot = layout.spot(at: CGPoint(x: layout.cards.last!.rect.midX,
                                           y: layout.cards.last!.rect.midY))
        expect(spot?.card.id == top.id, "히트테스트 최상단 카드")
        expect(layout.pile(at: layout.stockRect.origin) == nil ||
               layout.pile(at: layout.stockRect.origin) == PileID(.stock, 0),
               "스톡 히트")
    }

    private static func checkFactory() {
        let counts: [GameKind: Int] = [
            .klondike: 52, .freeCell: 52, .spider: 104, .pyramid: 52, .triPeaks: 52,
            .yukon: 52,
        ]
        for kind in GameKind.allCases {
            let game = GameFactory.make(kind: kind, seed: 7)
            let total = game.piles.reduce(0) { $0 + $1.cards.count }
            expect(total == counts[kind], "\(kind.rawValue) 카드 \(counts[kind]!)장", "\(total)")
        }
    }

    private static func checkKlondike() {
        let controller = GameController()
        // 자동 올리기가 켜져 있으면 뽑은 A·2가 곧바로 파운데이션으로 가
        // 웨이스트 장수가 시드에 따라 달라진다. 이 검사는 손패 이동만 본다.
        controller.settings.autoMoveEnabled = false
        controller.settings.autoFinishEnabled = false
        controller.newGame(kind: .klondike)
        let stock = PileID(.stock, 0)
        let waste = PileID(.waste, 0)
        controller.tapStock()
        expect(controller.game.pile(stock).count == 23, "클론다이크 스톡 1장 넘김",
               "\(controller.game.pile(stock).count)")
        expect(controller.game.pile(waste).count == 1, "클론다이크 웨이스트 1장",
               "\(controller.game.pile(waste).count)")
        var layout = BoardLayout.make(game: controller.game, kind: .klondike)
        expect(layout.cards.filter { $0.pile == waste }.count == 1,
               "1장 모드는 웨이스트 1장만 표시")

        controller.game.options.klondikeDraw = 3
        controller.tapStock()
        controller.bump()
        layout = BoardLayout.make(game: controller.game, kind: .klondike)
        let shown = layout.cards.filter { $0.pile == waste }.sorted { $0.index < $1.index }
        let gaps = zip(shown, shown.dropFirst()).map { $1.rect.minX - $0.rect.minX }
        expect(shown.count == 3, "3장 모드는 웨이스트 3장 표시", "\(shown.count)")
        expect(gaps.allSatisfy { abs($0 - 20) < 0.5 },
               "웨이스트 간격이 일정함", gaps.map { "\(Int($0))" }.joined(separator: ","))

        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.seven, .hearts)])
        put(controller.game, .tableau, 1, [card(.eight, .spades)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.tableau, 1), index: 1)
        expect(controller.game.pile(PileID(.tableau, 1)).count == 2, "클론다이크 7♥ → 8♠")
        expect(controller.canUndo, "클론다이크 실행 취소 가능")
        controller.undo()
        expect(controller.game.pile(PileID(.tableau, 1)).count == 1, "클론다이크 실행 취소 복원")
    }

    private static func checkFreeCell() {
        let controller = GameController()
        controller.newGame(kind: .freeCell)
        clear(controller.game)
        put(controller.game, .tableau, 0,
            [card(.nine, .spades), card(.eight, .hearts), card(.seven, .clubs)])
        put(controller.game, .tableau, 1, [card(.ten, .diamonds)])
        for i in 2..<8 { put(controller.game, .tableau, i, [card(.ace, .spades)]) }
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        expect(controller.game.pile(PileID(.tableau, 1)).count == 4, "프리셀 슈퍼무브 3장")
    }

    private static func checkSpider() {
        let controller = GameController()
        controller.newGame(kind: .spider)
        let stock = PileID(.stock, 0)
        let before = controller.game.pile(stock).count
        controller.tapStock()
        expect(controller.game.pile(stock).count == before - 10, "스파이더 스톡 10장 배분")
        controller.undo()
        expect(controller.game.pile(stock).count == before, "스파이더 스톡 되돌리기")

        // 스톡이 잠겨도 탁자 이동이 남아 있으면 패배가 아니다(MS Solitaire Collection 동작).
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.king, .hearts)])
        put(controller.game, .tableau, 1, [card(.queen, .hearts)])
        put(controller.game, .stock, 0, [card(.two, .clubs, up: false)])
        controller.game.refreshStatus()
        expect(controller.game.status == .playing,
               "스파이더: 스톡 잠김+탁자 이동 있음 → 패배 아님")
        expect(controller.game.hint()?.action == .move,
               "스파이더: 이동이 남아 있으면 힌트 제공")

        // 더블클릭 판정은 시스템 설정을 따른다.
        expect(BoardView.doubleTapInterval == NSEvent.doubleClickInterval
               && BoardView.doubleTapInterval > 0,
               "더블클릭 간격은 macOS 시스템 설정", "\(BoardView.doubleTapInterval)")

        // 더블탭 자동 이동: 같은 무늬 시퀀스 전체를 같은 무늬 윗랭크로 옮긴다.
        let auto = GameController()
        auto.newGame(kind: .spider)
        clear(auto.game)
        put(auto.game, .tableau, 0,
            [card(.nine, .spades), card(.eight, .spades), card(.seven, .spades)])
        put(auto.game, .tableau, 1, [card(.ten, .hearts)])
        put(auto.game, .tableau, 2, [card(.ten, .spades)])
        auto.bump()
        auto.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(auto.game.pile(PileID(.tableau, 2)).count == 4
               && auto.game.pile(PileID(.tableau, 0)).isEmpty,
               "스파이더 더블탭: 같은 무늬 시퀀스 전체 자동 이동")
        auto.undo()
        expect(auto.game.pile(PileID(.tableau, 0)).count == 3
               && auto.game.pile(PileID(.tableau, 2)).count == 1,
               "스파이더 자동 이동 실행 취소")

        // 빈 열로는 카드가 남는 이동만 허용하고, 열 전체 자리바꿈은 하지 않는다.
        clear(auto.game)
        put(auto.game, .tableau, 0, [card(.nine, .spades), card(.eight, .spades)])
        put(auto.game, .tableau, 1, [])
        auto.bump()
        auto.doubleTap(pile: PileID(.tableau, 0), index: 1)
        expect(auto.game.pile(PileID(.tableau, 1)).count == 1
               && auto.game.pile(PileID(.tableau, 0)).count == 1,
               "스파이더 더블탭: 빈 열로 단일 카드 이동")
        clear(auto.game)
        put(auto.game, .tableau, 0, [card(.eight, .spades)])
        put(auto.game, .tableau, 1, [])
        auto.bump()
        auto.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(auto.game.pile(PileID(.tableau, 0)).count == 1
               && auto.game.pile(PileID(.tableau, 1)).isEmpty,
               "스파이더 더블탭: 열 전체 빈 열 자리바꿈은 안 함")
    }

    private static func checkPyramid() {
        let controller = GameController()
        controller.newGame(kind: .pyramid)
        clear(controller.game)
        put(controller.game, .pyramid, 0, [card(.ace, .diamonds)])
        put(controller.game, .pyramid, 21, [card(.six, .hearts)])
        put(controller.game, .pyramid, 22, [card(.seven, .spades)])
        controller.bump()
        controller.tap(pile: PileID(.pyramid, 21), index: 0)
        controller.tap(pile: PileID(.pyramid, 22), index: 0)
        expect(controller.game.pile(PileID(.pyramid, 21)).isEmpty, "피라미드 6+7 제거")
        expect(controller.score == 30, "피라미드 점수 30", "\(controller.score)")

        // MS처럼 스톡 맨 위끼리도 짝지을 수 있고, 앞면으로 보인다.
        controller.newGame(kind: .pyramid)
        clear(controller.game)
        put(controller.game, .stock, 0, [card(.six, .clubs)])
        put(controller.game, .waste, 0, [card(.seven, .spades)])
        controller.bump()
        let layout = BoardLayout.make(game: controller.game, kind: .pyramid)
        expect(layout.cards.contains { $0.pile.kind == .stock && $0.card.isFaceUp },
               "피라미드 스톡 맨 위 앞면 표시")
        controller.tap(pile: PileID(.waste, 0), index: 0)
        controller.tapStock()
        expect(controller.game.pile(PileID(.stock, 0)).isEmpty
               && controller.game.pile(PileID(.waste, 0)).isEmpty,
               "피라미드 스톡+웨이스트 짝 제거")
        expect(controller.score == 5, "피라미드 스톡 짝 점수 5", "\(controller.score)")
    }

    private static func checkTriPeaks() {
        let controller = GameController()
        controller.newGame(kind: .triPeaks)
        clear(controller.game)
        put(controller.game, .peak, 18, [card(.six, .spades)])
        put(controller.game, .peak, 20, [card(.two, .hearts)])
        put(controller.game, .waste, 0, [card(.five, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.peak, 18), index: 0)
        expect(controller.game.pile(PileID(.peak, 18)).isEmpty, "트라이픽스 6 제거")
        expect(controller.score == 1, "트라이픽스 연속 점수 1", "\(controller.score)")
    }

    private static func checkYukon() {
        let controller = GameController()
        controller.newGame(kind: .yukon)
        let total = controller.game.piles.reduce(0) { $0 + $1.cards.count }
        expect(total == 52, "유콘 52장", "\(total)")
        expect(controller.game.pile(PileID(.tableau, 0)).count == 1, "유콘 1열 1장")
        expect(controller.game.pile(PileID(.tableau, 6)).count == 11, "유콘 7열 11장")
        expect(controller.game.pile(PileID(.tableau, 6)).filter { !$0.isFaceUp }.count == 6,
               "유콘 7열 뒷면 6장")

        // 앞면 카드와 위 카드를 한 끗 높고 반대색인 카드 위로 옮긴다.
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.nine, .hearts), card(.eight, .spades)])
        put(controller.game, .tableau, 1, [card(.ten, .clubs)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        expect(controller.game.pile(PileID(.tableau, 1)).count == 3, "유콘 묶음 이동")
        expect(controller.game.pile(PileID(.tableau, 0)).isEmpty, "유콘 원래 열 비움")

        // 소스에 뒷면 카드가 남으면 자동으로 뒤집는다.
        clear(controller.game)
        put(controller.game, .tableau, 0,
            [card(.seven, .diamonds, up: false), card(.nine, .hearts), card(.eight, .spades)])
        put(controller.game, .tableau, 1, [card(.ten, .clubs)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 0), index: 1)
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        expect(controller.game.pile(PileID(.tableau, 0)).last?.isFaceUp == true,
               "유콘 소스 뒷면 자동 뒤집기")

        // 에이스는 더블탭으로 기초에 올라간다.
        controller.newGame(kind: .yukon)
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.ace, .hearts)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.pile(PileID(.foundation, 0)).count == 1, "유콘 에이스 자동 기초")
        expect(controller.score == 10, "유콘 기초 점수 10", "\(controller.score)")

        // 네 기초가 A→K로 차면 승리.
        clear(controller.game)
        for (i, suit) in Suit.allCases.enumerated() {
            put(controller.game, .foundation, i,
                Rank.allCases.map { card($0, suit) })
        }
        controller.game.refreshStatus()
        expect(controller.game.status == .won, "유콘 기초 완성 승리")
    }

    private static func checkMotion() {
        func live(_ game: BaseGame) -> Set<Int> {
            Set(game.piles.flatMap { $0.cards.map(\.id) })
        }

        // 1) 클론다이크: 웨이스트 맨 위를 치우면 뒤 카드는 제자리에서 바로 보인다.
        let klondike = Klondike(seed: 7, options: GameOptions(klondikeDraw: 1))
        clear(klondike)
        put(klondike, .waste, 0, [card(.nine, .hearts), card(.queen, .clubs)])
        put(klondike, .tableau, 3, [card(.king, .diamonds)])
        put(klondike, .stock, 0, [card(.five, .spades, up: false)])
        let kOld = BoardLayout.make(game: klondike, kind: .klondike)
        _ = klondike.performMove(from: PileID(.waste, 0), at: 1, to: PileID(.tableau, 3))
        let kNew = BoardLayout.make(game: klondike, kind: .klondike)
        let kPlan = MotionItem.plan(old: kOld, new: kNew, kind: .klondike,
                                    liveIDs: live(klondike))
        expect(!kPlan.contains { $0.card.rank == .nine && $0.kind == .move },
               "클론다이크: 드러난 카드는 스톡에서 날아오지 않음")
        expect(kPlan.contains { $0.card.rank == .queen && $0.kind == .move },
               "클론다이크: 옮긴 카드는 이동 애니메이션")

        // 2) 스톡에서 새로 넘긴 카드는 스톡 위치에서 출발해야 한다(정상 동작 보존).
        let dealer = Klondike(seed: 11, options: GameOptions(klondikeDraw: 3))
        clear(dealer)
        put(dealer, .stock, 0,
            [card(.five, .spades, up: false), card(.six, .spades, up: false),
             card(.seven, .spades, up: false)])
        put(dealer, .waste, 0, [card(.nine, .hearts)])
        let dOld = BoardLayout.make(game: dealer, kind: .klondike)
        dealer.drawFromStock()
        let dNew = BoardLayout.make(game: dealer, kind: .klondike)
        let dPlan = MotionItem.plan(old: dOld, new: dNew, kind: .klondike,
                                    liveIDs: live(dealer))
        expect(dPlan.filter { $0.kind == .move && $0.from == dOld.stockRect }.count == 3,
               "클론다이크: 넘긴 3장은 스톡 위치에서 출발")
        expect(!dPlan.contains { $0.card.rank == .nine && $0.kind == .remove },
               "클론다이크: 가려졌을 뿐인 카드는 페이드하지 않음")

        // 3) 피라미드: 웨이스트 K 를 치우면 뒤 J 는 제자리에서 바로 보인다.
        let pyramid = Pyramid(seed: 3, options: GameOptions())
        clear(pyramid)
        put(pyramid, .waste, 0, [card(.jack, .hearts), card(.king, .hearts)])
        put(pyramid, .stock, 0, [card(.eight, .spades), card(.four, .clubs)])
        put(pyramid, .pyramid, 0, [card(.six, .diamonds)])
        let pOld = BoardLayout.make(game: pyramid, kind: .pyramid)
        _ = pyramid.removePair(PileID(.waste, 0), nil)
        let pNew = BoardLayout.make(game: pyramid, kind: .pyramid)
        let pPlan = MotionItem.plan(old: pOld, new: pNew, kind: .pyramid,
                                    liveIDs: live(pyramid))
        expect(!pPlan.contains { $0.card.rank == .jack },
               "피라미드: 드러난 J 는 애니메이션 없음")
        expect(pPlan.contains { $0.card.rank == .king && $0.kind == .remove },
               "피라미드: 치운 K 는 축소·페이드")

        // 4) 피라미드: 스톡 맨 위 K 를 치우면 다음 카드는 제자리에서 나타난다.
        let stockPyramid = Pyramid(seed: 5, options: GameOptions())
        clear(stockPyramid)
        put(stockPyramid, .stock, 0, [card(.four, .clubs), card(.king, .spades)])
        put(stockPyramid, .pyramid, 0, [card(.six, .diamonds)])
        let sOld = BoardLayout.make(game: stockPyramid, kind: .pyramid)
        _ = stockPyramid.removePair(PileID(.stock, 0), nil)
        let sNew = BoardLayout.make(game: stockPyramid, kind: .pyramid)
        let sPlan = MotionItem.plan(old: sOld, new: sNew, kind: .pyramid,
                                    liveIDs: live(stockPyramid))
        expect(!sPlan.contains { $0.card.rank == .four },
               "피라미드: 스톡 다음 카드는 제자리에서 나타남")

        // 5) 트라이픽스: 봉우리 카드를 웨이스트로 옮기면 이동 애니메이션만.
        let tri = TriPeaks(seed: 13, options: GameOptions())
        clear(tri)
        put(tri, .waste, 0, [card(.five, .clubs)])
        put(tri, .peak, 0, [card(.six, .diamonds)])
        let tOld = BoardLayout.make(game: tri, kind: .triPeaks)
        expect(tri.play(slot: 0), "트라이픽스: 6♦ 를 5♣ 위에 놓기")
        let tNew = BoardLayout.make(game: tri, kind: .triPeaks)
        let tPlan = MotionItem.plan(old: tOld, new: tNew, kind: .triPeaks,
                                    liveIDs: live(tri))
        expect(tPlan.contains { $0.card.rank == .six && $0.kind == .move },
               "트라이픽스: 놓은 카드는 봉우리 → 웨이스트 이동")
        expect(!tPlan.contains { $0.kind == .remove },
               "트라이픽스: 가려진 웨이스트 카드는 페이드하지 않음")

        // 6) 드래그로 놓은 카드는 놓은 자리에서 이어져야 한다.
        let dropOrigin = CGRect(x: 400, y: 300, width: Metrics.cardW, height: Metrics.cardH)
        let dragged = MotionItem.plan(old: kOld, new: kNew, kind: .klondike,
                                      origins: [card(.queen, .clubs).id: dropOrigin],
                                      liveIDs: live(klondike))
        expect(dragged.first { $0.card.rank == .queen }?.from == dropOrigin,
               "드래그로 놓은 카드는 놓은 자리에서 이어짐")
    }

    private static func checkUndo() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        let stock = PileID(.stock, 0)
        let before = controller.game.pile(stock).count
        controller.tapStock()
        controller.undo()
        controller.undo()
        expect(controller.game.pile(stock).count == before, "실행 취소 후 원상 복구")
        expect(!controller.canUndo, "더 취소할 것이 없음")

        // Redo: 되돌린 이동을 다시 실행하고, 새 이동을 두면 Redo 스택이 비워진다.
        let redoController = GameController()
        redoController.newGame(kind: .freeCell)
        clear(redoController.game)
        put(redoController.game, .tableau, 0, [card(.king, .spades)])
        redoController.bump()
        redoController.move(from: PileID(.tableau, 0), index: 0, to: PileID(.tableau, 1))
        let firstMove = redoController.game.lastMove
        expect(redoController.game.pile(PileID(.tableau, 1)).count == 1,
               "이동 뒤 카드 위치")
        redoController.move(from: PileID(.tableau, 1), index: 0, to: PileID(.tableau, 2))
        let secondMove = redoController.game.lastMove
        expect(firstMove != nil && secondMove != nil && firstMove != secondMove,
               "이동마다 lastMove 기록")
        expect(redoController.game.lastMove == secondMove, "최근 이동 기록")
        redoController.undo()
        expect(redoController.game.pile(PileID(.tableau, 1)).count == 1,
               "실행 취소로 이전 열로 복귀")
        expect(redoController.canRedo, "실행 취소 뒤 다시 실행 가능")
        expect(redoController.game.lastMove == firstMove,
               "실행 취소 뒤 직전 이동 기록 복원")
        redoController.redo()
        expect(redoController.game.pile(PileID(.tableau, 2)).count == 1,
               "다시 실행으로 원래 열로 복귀")
        expect(!redoController.canRedo, "다시 실행 뒤 남은 Redo 없음")
        expect(redoController.game.lastMove == secondMove,
               "다시 실행 뒤 직전 이동 기록 복원")
        redoController.undo()
        redoController.move(from: PileID(.tableau, 1), index: 0, to: PileID(.tableau, 3))
        expect(!redoController.canRedo, "새 이동을 두면 Redo 스택 비움")

        // 실행 취소 깊이 상한 50.
        let capped = GameController()
        capped.newGame(kind: .freeCell)
        clear(capped.game)
        put(capped.game, .tableau, 0, [card(.king, .spades)])
        capped.bump()
        for step in 0..<60 {
            let from = step % 2 == 0 ? 0 : 1
            let to = step % 2 == 0 ? 1 : 0
            capped.move(from: PileID(.tableau, from), index: 0,
                        to: PileID(.tableau, to))
        }
        expect(capped.game.pile(PileID(.tableau, 0)).count == 1,
               "60회 왕복 이동 뒤 위치")
        var undoCount = 0
        while capped.canUndo && undoCount < 100 {
            capped.undo()
            undoCount += 1
        }
        expect(undoCount == 50, "실행 취소 상한 50", "\(undoCount)")

        // 실행 취소·다시 실행은 판만 되돌리고 누적 이동 수는 줄이지 않는다.
        let audit = GameController()
        audit.newGame(kind: .freeCell)
        clear(audit.game)
        put(audit.game, .tableau, 0, [card(.king, .spades)])
        audit.bump()
        audit.move(from: PileID(.tableau, 0), index: 0, to: PileID(.tableau, 1))
        audit.move(from: PileID(.tableau, 1), index: 0, to: PileID(.tableau, 2))
        expect(audit.moves == 2 && audit.game.moves == 2 && audit.game.movesMade == 2,
               "이동 두 번 기록", "\(audit.moves)/\(audit.game.moves)/\(audit.game.movesMade)")
        audit.undo()
        expect(audit.game.moves == 1 && audit.game.movesMade == 2 && audit.moves == 2,
               "실행 취소 뒤 누적 이동 유지",
               "\(audit.game.moves)/\(audit.game.movesMade)/\(audit.moves)")
        expect(!DailyGoal.moves(1).isMet(game: audit.game, elapsed: 5,
                                         usedUndo: true, usedHint: false),
               "실행 취소로 이동 목표 우회 불가")
        audit.redo()
        expect(audit.game.moves == 2 && audit.game.movesMade == 2 && audit.moves == 2,
               "다시 실행은 이동을 중복 누적하지 않음",
               "\(audit.game.moves)/\(audit.game.movesMade)/\(audit.moves)")
        audit.undo()
        audit.move(from: PileID(.tableau, 1), index: 0, to: PileID(.tableau, 3))
        expect(audit.game.moves == 2 && audit.game.movesMade == 3 && audit.moves == 3,
               "취소 뒤 새 이동도 누적", "\(audit.game.moves)/\(audit.game.movesMade)")

        // 실행 취소로 초기 상태가 되어도 진행 판으로 보고 다시 시작 확인을 받는다.
        expect(audit.hasProgress, "이동 후 모두 취소해도 진행 있음")
        audit.undo()
        audit.undo()
        audit.undo()
        expect(!audit.canUndo && audit.game.moves == 0 && audit.game.movesMade == 3,
               "모든 이동 취소 뒤에도 누적 유지", "\(audit.game.movesMade)")
        expect(audit.hasProgress, "초기 상태로 되돌려도 누적 이동이 있으면 진행 있음")
    }

    private static func checkLossUndo() {
        let controller = GameController()
        controller.newGame(kind: .pyramid)
        clear(controller.game)
        let a = PileID(.pyramid, 21)
        let b = PileID(.pyramid, 22)
        put(controller.game, .pyramid, 21, [card(.six, .hearts)])
        put(controller.game, .pyramid, 22, [card(.seven, .spades)])
        put(controller.game, .pyramid, 23, [card(.two, .clubs)])
        controller.bump()

        let before = controller.stats.stat(.pyramid)
        controller.tap(pile: a, index: 0)
        controller.tap(pile: b, index: 0)
        expect(controller.game.status == .lost, "피라미드 패배 판정")
        expect(controller.showLost, "패배 패널 표시")
        expect(controller.stats.stat(.pyramid).played == before.played,
               "패배는 패널을 닫을 때까지 기록하지 않음")
        expect(controller.canUndo, "패배 직후 실행 취소 가능")

        controller.undo()
        expect(controller.game.status == .playing, "실행 취소로 판 복귀")
        expect(!controller.showLost, "실행 취소 시 패배 패널 닫힘")
        expect(controller.game.pile(a).count == 1 && controller.game.pile(b).count == 1,
               "실행 취소로 카드 복원")
        expect(controller.stats.stat(.pyramid).played == before.played,
               "되돌린 패배는 전적에 남지 않음")

        controller.tap(pile: a, index: 0)
        controller.tap(pile: b, index: 0)
        expect(controller.game.status == .lost, "다시 패배 판정")
        controller.closeResultPanel()
        expect(controller.stats.stat(.pyramid).played == before.played + 1,
               "패널을 닫으면 패배 기록")
        expect(!controller.showLost, "패배 패널 닫힘")
        expect(!controller.canUndo, "확정된 패배는 실행 취소 불가")
    }

    /// 통합 저장 경로(saveAll): 쓰기 실패 시 스냅숏을 유지하고 다음 저장에서 다시 쓰며,
    /// 성공하면 변경 상태를 모두 파일로 반영한다.
    private static func checkSaveAll() {
        guard let mainDir = GameController.dataDirectoryOverride else {
            expect(false, "통합 저장 검사 폴더 준비")
            return
        }
        let root = mainDir.appendingPathComponent("saveall-\(UUID().uuidString)", isDirectory: true)
        let good = root.appendingPathComponent("good", isDirectory: true)
        let blocker = root.appendingPathComponent("blocked", isDirectory: false)
        try? FileManager.default.createDirectory(at: good, withIntermediateDirectories: true)
        try? Data("x".utf8).write(to: blocker)
        defer {
            GameController.dataDirectoryOverride = mainDir
            _ = ContentBook.shared.flush(to: mainDir.appendingPathComponent("content.json"))
            try? FileManager.default.removeItem(at: root)
        }

        let controller = GameController()
        controller.newGame(kind: .freeCell)
        GameController.dataDirectoryOverride = blocker
        controller.settings.table = "violet"
        controller.saveNow()
        expect(!FileManager.default.fileExists(atPath: good.appendingPathComponent("settings.json").path),
               "쓰기 실패 시 설정 파일 미생성")
        GameController.dataDirectoryOverride = good
        controller.saveNow()
        if let data = try? Data(contentsOf: good.appendingPathComponent("settings.json")),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(decoded.table == "violet", "실패 뒤 재저장이 변경 설정을 반영")
        } else {
            expect(false, "통합 저장 settings.json 읽기")
        }
        expect(FileManager.default.fileExists(atPath: good.appendingPathComponent("save.json").path)
               && FileManager.default.fileExists(atPath: good.appendingPathComponent("content.json").path),
               "통합 저장이 판·콘텐츠 파일도 함께 기록")
    }

    private static func checkSaveRestore() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        controller.tapStock()
        expect(controller.game.moves > 0, "저장 전 실제 이동")
        controller.saveNow()

        let restored = GameController()
        expect(restored.kind == .klondike, "저장된 게임 종류 복원", restored.kind.rawValue)
        expect(restored.game.snapshot().piles == controller.game.snapshot().piles
               && restored.game.moves == controller.game.moves,
               "저장된 판 복원")

        // 실행 취소 뒤 저장해도 누적 이동 수가 이어진다(이동 제한 목표 우회 방지).
        controller.newGame(kind: .klondike)
        controller.tapStock()
        controller.tapStock()
        controller.undo()
        expect(controller.game.moves == 1 && controller.game.movesMade == 2,
               "저장 전 실행 취소 상태", "\(controller.game.moves)/\(controller.game.movesMade)")
        controller.saveNow()
        let restoredUndo = GameController()
        expect(restoredUndo.game.moves == 1 && restoredUndo.game.movesMade == 2
               && restoredUndo.moves == 2,
               "저장·복원 뒤 누적 이동 유지",
               "\(restoredUndo.game.moves)/\(restoredUndo.game.movesMade)")
        expect(!DailyGoal.moves(1).isMet(game: restoredUndo.game, elapsed: 5,
                                         usedUndo: true, usedHint: false),
               "복원된 판도 실행 취소 이동을 목표에 반영")

        // 감사로 시드가 바뀐 도전은 아직 둔 수가 없으면 새 시드로 다시 배분한다.
        let catalogID = "game.pyramid#3"
        guard let catalogSeed = CollectionCatalog.challenge(id: catalogID)?.challenge.seed,
              let saveURL = GameController.dataDirectoryOverride?
                  .appendingPathComponent("save.json") else {
            expect(false, "감사 시드 재배분 준비")
            return
        }
        controller.startCollectionChallenge(id: catalogID)
        controller.saveNow()
        if let data = try? Data(contentsOf: saveURL),
           var saved = try? JSONDecoder().decode(SavedGame.self, from: data) {
            saved.snapshot.seed = catalogSeed &+ 1
            if let encoded = try? JSONEncoder().encode(saved) {
                try? encoded.write(to: saveURL, options: [.atomic])
            }
            let redealt = GameController()
            expect(redealt.game.seed == catalogSeed, "감사 시드가 바뀐 판은 새로 배분",
                   "\(redealt.game.seed)")
            expect(redealt.activeChallenge?.id == catalogID, "다시 배분해도 도전 유지")
            redealt.newGame(kind: .klondike)
        } else {
            expect(false, "저장 파일 읽기")
        }

        // 손상 JSON과 구조가 틀린 세이브는 백업하고 새 판으로 시작한다.
        let dataDir = saveURL.deletingLastPathComponent()
        let backupNames: () -> [String] = {
            ((try? FileManager.default.contentsOfDirectory(
                at: dataDir, includingPropertiesForKeys: nil))?
                .map(\.lastPathComponent).filter { $0.hasPrefix("save.json.corrupt-") }) ?? []
        }
        try? Data("{not json".utf8).write(to: saveURL, options: [.atomic])
        let afterCorrupt = GameController()
        expect(afterCorrupt.kind == .klondike && afterCorrupt.game.status == .playing,
               "손상 save.json이면 새 판으로 시작")
        let afterCorruptBackups = backupNames().count
        expect(afterCorruptBackups > 0, "손상 save.json 백업 보존")
        afterCorrupt.newGame(kind: .klondike)
        if let data = try? Data(contentsOf: saveURL),
           var saved = try? JSONDecoder().decode(SavedGame.self, from: data),
           let index = saved.snapshot.piles.firstIndex(where: { !$0.cards.isEmpty }) {
            saved.snapshot.piles[index].cards.removeLast()
            if let encoded = try? JSONEncoder().encode(saved) {
                try? encoded.write(to: saveURL, options: [.atomic])
            }
            let rejected = GameController()
            expect(backupNames().count > afterCorruptBackups, "구조가 틀린 세이브도 백업")
            expect(rejected.game.status == .playing, "잘못된 세이브는 복원하지 않음")
        } else {
            expect(false, "세이브 구조 검증 준비")
        }
    }

    private static func checkConfirmFlow() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        controller.tapStock()
        expect(controller.hasProgress, "진행 중 판 인식")
        controller.requestNewGame(kind: .pyramid)
        expect(controller.showNewConfirm, "새 게임 확인 요청")
        expect(controller.pendingNewKind == .pyramid, "전환할 게임 기억")
        controller.cancelPendingNewGame()
        expect(controller.kind == .klondike, "취소하면 판 유지")
        controller.requestNewGame()
        expect(controller.showNewConfirm, "새 게임 확인(같은 게임)")
        controller.confirmPendingNewGame()
        expect(controller.kind == .klondike && !controller.showNewConfirm, "확인 후 새 판")
    }

    private static func checkDifficultySwitch() {
        let controller = GameController()
        controller.settings.klondikeDraw = 1
        controller.settings.spiderSuits = 1
        controller.newGame(kind: .klondike)

        // 진행이 없으면 확인 없이 바로 새 난이도로 시작한다.
        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 3))
        expect(!controller.showNewConfirm, "진행 없으면 난이도 확인 생략")
        expect(controller.game.options.klondikeDraw == 3, "난이도 메뉴로 3장 시작")
        expect(controller.settings.klondikeDraw == 3, "고른 난이도를 설정에 반영")
        expect(controller.settings.spiderSuits == 1, "다른 게임 설정은 그대로")

        // 이미 같은 난이도면 새 판을 만들지 않는다.
        let seed = controller.game.seed
        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 3))
        expect(!controller.showNewConfirm, "같은 난이도는 확인 없음")
        expect(controller.game.seed == seed, "같은 난이도는 새 판 없음")

        // 진행 중이면 확인을 받고, 취소하면 난이도가 유지된다.
        controller.tapStock()
        expect(controller.hasProgress, "난이도 변경 전 진행 중")
        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 1))
        expect(controller.showNewConfirm, "진행 중 난이도 변경 확인")
        expect(controller.pendingOptions?.klondikeDraw == 1, "바꿀 난이도 기억")
        controller.cancelPendingNewGame()
        expect(controller.game.options.klondikeDraw == 3, "취소하면 난이도 유지")

        controller.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: 1))
        controller.confirmPendingNewGame()
        expect(controller.game.options.klondikeDraw == 1, "확인 후 새 난이도")
        expect(controller.settings.klondikeDraw == 1, "확인 후 설정도 1장")

        controller.newGame(kind: .spider, options: GameOptions(spiderSuits: 4))
        expect(controller.game.options.spiderSuits == 4, "스파이더 4무늬 시작")
        expect(controller.settings.spiderSuits == 4, "스파이더 무늬 설정 반영")
        expect(controller.settings.klondikeDraw == 1, "클론다이크 설정 유지")

        // 배지에서 여는 난이도 목록은 변형이 둘 이상인 게임에만 여러 줄이다.
        expect(controller.difficultyVariants.count == 3, "스파이더 난이도 3종")
        controller.newGame(kind: .klondike)
        expect(controller.difficultyVariants.count == 2, "클론다이크 난이도 2종")
        controller.newGame(kind: .freeCell)
        expect(controller.difficultyVariants.count == 1, "프리셀 난이도 1종")
        expect(controller.difficultyVariants.allSatisfy { variant in
            L(variant.titleKey) != variant.titleKey
        }, "난이도 목록 이름 번역")

        // 도전 중에는 진행이 없어도 난이도 변경 전에 확인을 받고, 같은 난이도는 기권하지 않는다.
        let daily = GameController()
        let day = DailyClock.todayKey()
        daily.startDaily(kind: .klondike, day: day)
        expect(daily.activeChallenge != nil, "도전 시작")
        let challengeOptions = daily.game.options
        daily.requestNewGame(kind: .klondike, options: challengeOptions)
        expect(daily.activeChallenge != nil && !daily.showNewConfirm,
               "도전 중 같은 난이도는 기권하지 않음")
        let otherDraw = challengeOptions.klondikeDraw == 3 ? 1 : 3
        daily.requestNewGame(kind: .klondike, options: GameOptions(klondikeDraw: otherDraw))
        expect(daily.showNewConfirm && daily.activeChallenge != nil,
               "도전 중 난이도 변경 확인")
        daily.cancelPendingNewGame()
        expect(daily.activeChallenge != nil, "도전 중 난이도 변경 취소")
    }

    private static func checkWinFlow() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        clear(controller.game)

        // 세 파운데이션은 완성, 마지막 파운데이션은 Q까지. 남은 K 하나만 올리면 승리.
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()

        let before = controller.stats.stat(.klondike)
        let beforeVariant = controller.stats.variantStat(.klondike,
                                                         options: controller.game.options)
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.status == .won, "클론다이크 승리 판정")
        expect(controller.showWin, "승리 패널 표시")
        expect(controller.stats.stat(.klondike).won == before.won + 1, "승리 전적 기록")
        expect(controller.stats.variantStat(.klondike,
                                            options: controller.game.options).won
                == beforeVariant.won + 1, "승리 난이도별 전적 기록")
    }

    private static func checkStatsModel() {
        let drawOne = GameOptions(klondikeDraw: 1)
        let drawThree = GameOptions(klondikeDraw: 3)
        var stats = Stats()
        stats.recordWin(.klondike, options: drawOne, score: 1200, time: 140)
        stats.recordWin(.klondike, options: drawThree, score: 900, time: 200)
        stats.recordLoss(.spider, options: GameOptions(spiderSuits: 4))
        expect(stats.stat(.klondike).played == 2, "전적 판 수")
        expect(stats.stat(.klondike).won == 2, "전적 승리 수")
        expect(stats.stat(.klondike).bestScore == 1200, "최고 점수")
        expect(stats.stat(.klondike).bestTime == 140, "최단 시간")
        expect(stats.stat(.spider).played == 1 && stats.stat(.spider).won == 0, "패배 기록")
        expect(abs(stats.stat(.klondike).winRate - 1.0) < 0.001, "승률")

        // 난이도·변형별 기록은 합계와 따로 쌓인다.
        let one = stats.variantStat(.klondike, options: drawOne)
        let three = stats.variantStat(.klondike, options: drawThree)
        expect(one.played == 1 && one.won == 1 && one.bestScore == 1200,
               "클론다이크 1장 난이도 기록")
        expect(three.played == 1 && three.won == 1 && three.bestScore == 900,
               "클론다이크 3장 난이도 기록")
        let expert = stats.variantStat(.spider, options: GameOptions(spiderSuits: 4))
        expect(expert.played == 1 && expert.won == 0, "스파이더 4무늬(전문가) 기록")
        expect(stats.variantPlayed == 3, "난이도별 합계")
        expect(stats.legacyPlayed == 0, "난이도 기록이 있으면 예전 기록 없음")
        expect(stats.legacyStat(.klondike) == nil, "난이도 기록이 모두 있으면 예전 행 없음")

        // 설정을 바꿔도 지난 기록은 그대로 남는다.
        expect(StatVariants.key(kind: .klondike, options: drawOne) == "klondike.1",
               "클론다이크 1장 키")
        expect(StatVariants.key(kind: .klondike, options: drawThree) == "klondike.3",
               "클론다이크 3장 키")
        expect(StatVariants.all(for: .spider).map(\.tier) == [1, 2, 3],
               "스파이더 난이도 3단계")
        expect(StatVariants.all(for: .klondike).map(\.tier) == [1, 2],
               "클론다이크 난이도 2단계")

        // v0.7.4 이전 stats.json에는 variants가 없다.
        let legacy = #"{"games":{"klondike":{"played":4,"won":3,"bestScore":900,"bestTime":80}}}"#
        if let decoded = try? JSONDecoder().decode(Stats.self, from: Data(legacy.utf8)) {
            expect(decoded.stat(.klondike).played == 4, "예전 통계 파일 읽기")
            expect(decoded.variants.isEmpty, "예전 통계 파일에 난이도 기록 없음")
            expect(decoded.legacyPlayed == 4, "예전 기록은 합계에만 포함")
            expect(decoded.legacyStat(.klondike)?.played == 4
                   && decoded.legacyStat(.klondike)?.won == 3,
                   "예전 기록 난이도 미상 행")
            expect(decoded.legacyStat(.klondike)?.bestScore == 900
                   && decoded.legacyStat(.klondike)?.bestTime == 80,
                   "예전 최고 점수·최단 시간 보존",
                   "\(decoded.legacyStat(.klondike)?.bestScore ?? -1)/\(decoded.legacyStat(.klondike)?.bestTime ?? -1)")

            // 예전 기록이 있는 파일에 새 판을 더하면 합계만 늘고, 예전 기록은 그대로 남는다.
            var migrated = decoded
            migrated.recordWin(.klondike, options: drawThree, score: 700, time: 90)
            expect(migrated.stat(.klondike).played == 5, "예전 기록+새 판 합계")
            expect(migrated.legacyStat(.klondike)?.played == 4, "새 판을 더해도 예전 기록 유지")
            expect(migrated.legacyStat(.klondike)?.bestScore == 900
                   && migrated.legacyStat(.klondike)?.bestTime == 80,
                   "새 판이 더 낮으면 예전 최고 기록 유지",
                   "\(migrated.legacyStat(.klondike)?.bestScore ?? -1)/\(migrated.legacyStat(.klondike)?.bestTime ?? -1)")
            expect(migrated.variantStat(.klondike, options: drawThree).won == 1,
                   "새 판은 3장 난이도에 기록")
        } else {
            expect(false, "예전 통계 파일 디코드")
        }

        // 새 형식은 그대로 다시 읽힌다.
        if let data = try? JSONEncoder().encode(stats),
           let back = try? JSONDecoder().decode(Stats.self, from: data) {
            expect(back == stats, "난이도별 통계 저장·복원")
        } else {
            expect(false, "난이도별 통계 인코딩")
        }
    }

    // MARK: v0.3 도전·별 클럽

    private static func result(stars: Int, outcome: DailyOutcome = .won) -> DailyResult {
        DailyResult(outcome: outcome, score: 800, time: 120, moves: 50,
                    met: (0..<3).map { $0 < stars })
    }

    private static func checkVerifiedSeeds() {
        for variant in VerifiedSeedVariant.allCases {
            let pool = VerifiedSeeds.pool(for: variant)
            expect(pool.count >= 50, "검증 시드 풀 50개 이상", "\(variant.rawValue) \(pool.count)")
            expect(Set(pool).count == pool.count, "검증 시드 중복 없음", variant.rawValue)
            expect(pool.contains(VerifiedSeeds.seed(for: variant,
                                                   index: UInt64(pool.count))),
                   "검증 시드 인덱스 순환", variant.rawValue)
            expect(VerifiedSeeds.seed(kind: variant.kind, options: variant.options,
                                      index: 0) == pool[0],
                   "게임·옵션으로 검증 시드 선택", variant.rawValue)
            expect(Set(pool).count == VerifiedSeeds.count(for: variant),
                   "검증 시드 개수 일치", variant.rawValue)
        }
        var dailyOK = true
        var eventOK = true
        for offset in 0..<120 {
            let day = DailyClock.offset("2026-01-01", by: offset)
            for kind in GameKind.allCases {
                let daily = DailyChallenge.make(day: day, kind: kind)
                dailyOK = dailyOK && VerifiedSeeds.pool(kind: kind,
                                                        options: daily.options)
                    .contains(daily.seed)
            }
            let event = DailyEvent.make(day: day)
            eventOK = eventOK && VerifiedSeeds.pool(kind: event.kind,
                                                    options: event.options)
                .contains(event.seed)
        }
        expect(dailyOK, "일일 도전은 검증 시드 풀 사용")
        expect(eventOK, "오늘의 이벤트는 검증 시드 풀 사용")
        var climbOK = true
        for lap in 1...6 {
            for stage in 0..<5 {
                let kind = ClimbPlan.kind(lap: lap, stage: stage)
                let options = ClimbPlan.options(lap: lap, kind: kind)
                for attempt in 0..<3 {
                    let seed = ClimbPlan.seed(runSeed: 42, lap: lap,
                                              stage: stage, attempt: attempt)
                    climbOK = climbOK && VerifiedSeeds.pool(kind: kind,
                                                            options: options).contains(seed)
                }
            }
        }
        expect(climbOK, "무한 등반은 검증 시드 풀 사용")
    }

    /// 콘텐츠 키 날짜는 기기 시간대와 무관하게 UTC 고정 달력을 쓴다.
    private static func checkContentClock() {
        let iso = ISO8601DateFormatter()
        guard let edge = iso.date(from: "2026-03-15T23:30:00Z") else {
            expect(false, "UTC 경계 시각 준비")
            return
        }
        var seoul = Calendar(identifier: .gregorian)
        seoul.timeZone = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600)!
        expect(DailyClock.dayKey(for: edge) == "2026-03-15",
               "UTC 자정 전은 같은 UTC 날짜")
        expect(DailyClock.dayKey(for: edge, calendar: seoul) == "2026-03-16",
               "서울 달력은 같은 순간이 다음 날")
        expect(DailyClock.date(from: "2026-03-15").map { DailyClock.dayKey(for: $0) } == "2026-03-15",
               "날짜 문자열 왕복이 UTC 기준")
        // 2026-03-15(일) 23:30 UTC = 서울 2026-03-16(월) 08:30 → 주 시작이 하루 아니라 일주일 다르다.
        expect(WeekClock.start(day: DailyClock.dayKey(for: edge)) == "2026-03-09",
               "주간 키도 UTC 기준")
        expect(WeekClock.start(day: DailyClock.dayKey(for: edge, calendar: seoul),
                               calendar: seoul) == "2026-03-16",
               "로컬 달력을 쓰면 주 경계가 달라짐(비교)")
        expect(WeekClock.end(start: "2026-03-09") == "2026-03-15", "주간 끝은 일요일")
        expect(WeekClock.rangeDisplay(start: "2026-03-09", code: "en").contains("Mar 9"),
               "주간 표시는 고정 달력")
        // 예전 로컬 키로 저장된 일일 기록은 같은 날짜 문자열 키 그대로 남아 읽힌다.
        var legacy = DailyState()
        legacy.recordDaily(day: "2026-03-15", kind: .klondike, result: result(stars: 2))
        if let data = try? JSONEncoder().encode(legacy),
           let loaded = try? JSONDecoder().decode(DailyState.self, from: data) {
            expect(loaded.dailyResult(day: "2026-03-15", kind: .klondike)?.stars == 2,
                   "기존 일일 기록 키 호환")
        } else {
            expect(false, "일일 기록 인코딩")
        }
    }

    private static func checkChallenges() {
        let dayA = "2026-03-15"
        let dayB = "2026-03-16"
        let klondikeA = DailyChallenge.make(day: dayA, kind: .klondike)

        expect(klondikeA == DailyChallenge.make(day: dayA, kind: .klondike),
               "일일 도전 고정 시드")
        expect(klondikeA.seed != DailyChallenge.make(day: dayB, kind: .klondike).seed,
               "날짜마다 다른 시드")
        expect(klondikeA.seed != DailyChallenge.make(day: dayA, kind: .spider).seed,
               "게임마다 다른 시드")
        expect(klondikeA.options.klondikeDraw == 1,
               "일일 클론다이크 1장", "\(klondikeA.options.klondikeDraw)")
        expect(DailyChallenge.make(day: dayA, kind: .spider).options.spiderSuits == 1,
               "일일 스파이더 1무늬")
        expect(klondikeA.goals.count == 3 && klondikeA.goals.first == .win,
               "목표 3개·첫 목표 승리")
        var dailyTiersOK = true
        for offset in 0..<30 {
            let day = DailyClock.offset(dayA, by: offset)
            for kind in GameKind.allCases {
                let tier = DailyChallenge.make(day: day, kind: kind).difficultyTier
                dailyTiersOK = dailyTiersOK && (0...3).contains(tier)
            }
        }
        expect(dailyTiersOK, "일일 난이도 0~3")

        expect(DailyClock.offset(dayA, by: 1) == dayB, "날짜 +1", DailyClock.offset(dayA, by: 1))
        expect(DailyClock.offset("2026-03-01", by: -1) == "2026-02-28",
               "날짜 -1", DailyClock.offset("2026-03-01", by: -1))
        let recent = DailyClock.recentDays(endingOn: dayA, count: 7)
        expect(recent.count == 7 && recent.last == dayA, "최근 7일 달력")
        expect(DailyClock.dayOrdinal(dayB) == DailyClock.dayOrdinal(dayA) + 1, "날짜 순번")

        let game = GameFactory.make(kind: .pyramid, seed: 99)
        expect(!DailyGoal.win.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false),
               "승리 목표 미달")
        expect(DailyGoal.score(0).isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false),
               "점수 목표 달성")
        expect(DailyGoal.moves(0).isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false),
               "이동 목표 달성")
        expect(!DailyGoal.time(10).isMet(game: game, elapsed: 11, usedUndo: false, usedHint: false),
               "시간 목표 초과")
        expect(DailyGoal.noUndo.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false)
               && !DailyGoal.noUndo.isMet(game: game, elapsed: 10, usedUndo: true, usedHint: false),
               "실행 취소 목표")
        expect(DailyGoal.noHint.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: false)
               && !DailyGoal.noHint.isMet(game: game, elapsed: 10, usedUndo: false, usedHint: true),
               "힌트 목표")

        var state = DailyState()
        for offset in 0..<3 {
            let day = DailyClock.offset(dayA, by: offset)
            state.recordDaily(day: day, kind: .klondike, result: result(stars: 2))
        }
        expect(state.dailyResult(day: dayA, kind: .klondike)?.stars == 2, "별 계산")
        expect(state.currentStreak(kind: .klondike, endingOn: "2026-03-17") == 3, "3일 연속")
        expect(state.displayStreak(kind: .klondike, today: "2026-03-18") == 3,
               "어제까지 연속 유지")
        expect(state.displayStreak(kind: .klondike, today: "2026-03-19") == 0,
               "이틀 지나면 연속 종료")
        expect(state.bestStreak(kind: .klondike) == 3, "최고 연속")
        expect(state.totalStars == 6, "누적 별", "\(state.totalStars)")
        expect(state.recent(kind: .klondike, days: 7, endingOn: "2026-03-17").count == 7,
               "게임별 최근 7일")

        var kinds: Set<GameKind> = []
        var titles: Set<String> = []
        var draws: Set<Int> = []
        var suits: Set<Int> = []
        var goalCountOK = true
        var rulesLocalized = true
        var eventTiersOK = true
        for offset in 0..<60 {
            let day = DailyClock.offset("2026-04-01", by: offset)
            let event = DailyEvent.make(day: day)
            kinds.insert(event.kind)
            titles.insert(event.titleKey)
            if event.kind == .klondike { draws.insert(event.options.klondikeDraw) }
            if event.kind == .spider { suits.insert(event.options.spiderSuits) }
            goalCountOK = goalCountOK && event.goals.count == 3
            eventTiersOK = eventTiersOK && (0...3).contains(event.difficultyTier)
            rulesLocalized = rulesLocalized
                && L(event.ruleKey) != event.ruleKey
                && L(event.titleKey) != event.titleKey
        }
        expect(kinds.count == GameKind.allCases.count, "날짜마다 이벤트 게임 무작위",
               "\(kinds.count)종")
        expect(titles.count == 6, "날짜마다 이벤트 제목 무작위", "\(titles.count)종")
        expect(draws == [1, 3], "이벤트 클론다이크 1/3장 모두 등장", "\(draws)")
        expect(!suits.isEmpty && suits.isSubset(of: [1, 2, 4]),
               "이벤트 스파이더 무늬", "\(suits)")
        expect(goalCountOK, "이벤트 목표 3개")
        expect(eventTiersOK, "이벤트 난이도 0~3")
        expect(rulesLocalized, "이벤트 문구 번역")
    }

    private static func checkStarClub() {
        expect(StarClub.threshold(1) == 0, "레벨 1 별 0")
        expect(StarClub.threshold(2) == 3, "레벨 2 별 3")
        expect(StarClub.threshold(3) == 9, "레벨 3 별 9")
        expect(StarClub.threshold(20) == 570, "레벨 20 별 570", "\(StarClub.threshold(20))")

        expect(StarClub.level(for: 0) == 1, "별 0 → 레벨 1")
        expect(StarClub.level(for: 2) == 1, "별 2 → 레벨 1")
        expect(StarClub.level(for: 3) == 2, "별 3 → 레벨 2")
        expect(StarClub.level(for: 8) == 2, "별 8 → 레벨 2")
        expect(StarClub.level(for: 9) == 3, "별 9 → 레벨 3")
        expect(StarClub.level(for: 570) == 20, "별 570 → 레벨 20")
        expect(StarClub.level(for: 9_999) == 20, "최고 레벨 상한")
        expect(StarClub.starsToNext(0) == 3 && StarClub.starsToNext(3) == 6,
               "다음 레벨까지 별")
        expect(StarClub.starsToNext(570) == 0, "최고 레벨 다음 없음")
        expect(StarClub.levelSpan(2) == 6, "레벨 폭")
        expect(abs(StarClub.progress(6) - 0.5) < 0.001, "레벨 진행률", "\(StarClub.progress(6))")
        expect(StarClub.progress(570) == 1, "최고 레벨 진행률")

        expect(StarClub.rewards.map(\.level) == [1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 15, 20],
               "보상 트랙 순서")
        expect(StarClub.rewards.allSatisfy { L($0.titleKey) != $0.titleKey }, "보상 이름 번역")
        expect(StarClub.rewards.allSatisfy { L($0.detailKey) != $0.detailKey }, "보상 종류 번역")

        expect(StarClub.requiredLevel(forTable: "green") == 1, "기본 탁자 레벨 1")
        expect(StarClub.requiredLevel(forTable: "wine") == 2, "와인 탁자 레벨 2")
        expect(StarClub.requiredLevel(forTable: "ocean") == 4, "바다 탁자 레벨 4")
        expect(StarClub.requiredLevel(forTable: "plum") == 6, "자두 탁자 레벨 6")
        expect(StarClub.requiredLevel(forBack: "lattice") == 1, "기본 뒷면 레벨 1")
        expect(StarClub.requiredLevel(forBack: "chevron") == 3, "갈매기 뒷면 레벨 3")
        expect(StarClub.requiredLevel(forBack: "stars") == 5, "별 뒷면 레벨 5")
        expect(StarClub.requiredLevel(forBack: "waves") == 7, "물결 뒷면 레벨 7")
        expect(tableKeys.allSatisfy { StarClub.isUnlocked(table: $0, stars: 1_020) },
               "모든 탁자 해금 가능")
        expect(backKeys.allSatisfy { StarClub.isUnlocked(back: $0, stars: 1_020) },
               "모든 뒷면 해금 가능")

        expect(StarClub.titleKey(for: 1) == "club.badge.rookie", "레벨 1 칭호")
        expect(StarClub.titleKey(for: 8) == "club.badge.bronze", "레벨 8 칭호")
        expect(StarClub.titleKey(for: 20) == "club.badge.legend", "레벨 20 칭호")
        expect(StarClub.nextReward(after: 0)?.level == 2, "다음 보상 계산")
        expect(StarClub.nextReward(after: 570) == nil, "최고 레벨 다음 보상 없음")

        // 명예 I–X와 명예의 전당
        expect(StarClub.honor(for: 569) == 0, "명예 이전")
        expect(StarClub.honor(for: 570) == 1, "570별 명예 I")
        expect(StarClub.honor(for: 619) == 1, "명예 I 유지")
        expect(StarClub.honor(for: 620) == 2, "620별 명예 II")
        expect(StarClub.honor(for: 1_020) == 10, "1,020별 명예 X")
        expect(StarClub.honor(for: 9_999) == 10, "명예 상한")
        expect(StarClub.honorThreshold(1) == 570 && StarClub.honorThreshold(10) == 1_020,
               "명예 문턱")
        expect(StarClub.starsToNextHonor(570) == 50, "명예 II까지 별")
        expect(StarClub.starsToNextHonor(1_020) == 0, "명예 X 다음 없음")
        expect(abs(StarClub.honorProgress(595) - 0.5) < 0.001, "명예 진행률",
               "\(StarClub.honorProgress(595))")
        expect(StarClub.hallTier(for: 1_019) == 0, "전당 이전")
        expect(StarClub.hallTier(for: 1_020) == 1 && StarClub.hallTier(for: 1_069) == 1,
               "전당 1등급")
        expect(StarClub.hallTier(for: 1_070) == 2, "전당 2등급")
        expect(StarClub.starsToNextHall(1_020) == 50, "전당 다음 등급까지 별")
        expect(StarClub.honorRoman(1) == "I" && StarClub.honorRoman(10) == "X",
               "명예 로마 숫자")
        expect(StarClub.honorRewards.map(\.honor) == [2, 4, 6, 8, 10], "명예 보상 순서")
        expect(StarClub.honorRewards.allSatisfy {
            L($0.titleKey) != $0.titleKey && L($0.detailKey) != $0.detailKey
        }, "명예 보상 번역")
        expect((1...StarClub.maxHonor).allSatisfy {
            L(StarClub.honorTitleKey($0)) != StarClub.honorTitleKey($0)
        }, "명예 칭호 번역")
        expect(L("club.badge.honor") != "club.badge.honor", "명예 배지 번역")

        expect(tableKeys.contains("royal") && tableKeys.contains("ember"), "명예 탁자 등록")
        expect(backKeys.contains("laurel") && backKeys.contains("aurora"), "명예 뒷면 등록")
        expect(tableKeys.allSatisfy { L(tableThemes[$0]?.titleKey ?? "") != ($0 as String) },
               "탁자 이름 번역")
        expect(backKeys.allSatisfy { L(backThemes[$0]?.titleKey ?? "") != ($0 as String) },
               "뒷면 이름 번역")

        expect(StarClub.requiredHonor(forTable: "royal") == 2, "왕실 탁자 명예 II")
        expect(StarClub.requiredHonor(forTable: "ember") == 6, "불씨 탁자 명예 VI")
        expect(StarClub.requiredHonor(forBack: "laurel") == 4, "월계관 명예 IV")
        expect(StarClub.requiredHonor(forBack: "aurora") == 8, "오로라 명예 VIII")
        expect(!StarClub.isUnlocked(table: "royal", stars: 570), "명예 I 왕실 잠금")
        expect(StarClub.isUnlocked(table: "royal", stars: 620), "명예 II 왕실 해금")
        expect(StarClub.isUnlocked(back: "aurora", stars: 920), "명예 VIII 오로라 해금")
        expect(!StarClub.isUnlocked(back: "aurora", stars: 919), "명예 VII 오로라 잠금")
        expect(StarClub.nextHonorReward(after: 570)?.honor == 2, "다음 명예 보상")
        expect(StarClub.nextHonorReward(after: 1_020) == nil, "명예 X 다음 보상 없음")
    }

    private static func checkAchievements() {
        var stats = Stats()
        for _ in 0..<10 { stats.recordWin(.klondike, options: .standard, score: 1_000, time: 90) }
        for _ in 0..<3 { stats.recordWin(.spider, options: .standard, score: 600, time: 200) }
        stats.recordLoss(.pyramid, options: .standard)

        var daily = DailyState()
        daily.recordDaily(day: "2026-05-01", kind: .klondike, result: result(stars: 3))
        daily.recordDaily(day: "2026-05-02", kind: .klondike, result: result(stars: 2))
        for offset in 0..<5 {
            let day = DailyClock.offset("2026-05-01", by: offset)
            daily.recordEvent(day: day, result: result(stars: 2))
        }

        var achievements = AchievementState()
        achievements.cleanWins = 10

        let statuses = AchievementCatalog.statuses(stats: stats, daily: daily,
                                                   achievements: achievements)
        expect(statuses.count == AchievementID.allCases.count, "배지 18종",
               "\(statuses.count)")
        expect(statuses.allSatisfy {
            L($0.titleKey) != $0.titleKey && L($0.detailKey) != $0.detailKey
        }, "배지 문구 번역")

        func status(_ id: AchievementID) -> AchievementStatus? {
            statuses.first { $0.id == id.rawValue }
        }

        expect(status(.wins10)?.unlocked == true, "10승 배지")
        expect(status(.wins50)?.unlocked == false, "50승 배지 잠금")
        expect(status(.winKlondike)?.unlocked == true, "클론다이크 배지")
        expect(status(.winAll)?.progress == 2, "전체 게임 배지 진행",
               "\(status(.winAll)?.progress ?? -1)")
        expect(status(.winSpider)?.progress == 3, "게임별 승리 진행")
        expect(status(.dailyFirst)?.progress == 2, "일일 배지 진행")
        expect(status(.dailyStreak3)?.progress == 2, "연속 배지 진행")
        expect(status(.eventBadge5)?.unlocked == true, "이벤트 배지")
        expect(status(.clean10)?.unlocked == true, "무취소 배지")
        expect(status(.speed2Min)?.unlocked == true, "2분 배지")
        expect(abs((status(.winAll)?.fraction ?? -1) - 2.0 / 6.0) < 0.0001,
               "배지 진행률", "\(status(.winAll)?.fraction ?? -1)")

        let empty = AchievementCatalog.statuses(stats: Stats(), daily: DailyState(),
                                                achievements: AchievementState())
        expect(empty.allSatisfy { !$0.unlocked }, "초기 배지 모두 잠금")
    }

    private static func checkDailyFlow() {
        let controller = GameController()
        // 앞선 검사가 남긴 자유 플레이 보물 별을 지우고 별 0에서 시작한다.
        controller.resetProgress()
        let today = DailyClock.todayKey()
        let day = DailyClock.offset(today, by: -1)
        let eventDay = DailyClock.offset(today, by: -2)

        expect(controller.canPlayDaily(day: today), "오늘 날짜 플레이 가능")
        expect(!controller.canPlayDaily(day: DailyClock.offset(today, by: 1)),
               "미래 날짜 차단")
        expect(controller.canPlayDaily(day: controller.dailyWindowStart),
               "두 달 전 1일 플레이 가능")
        expect(controller.dailyWindowStart ==
                DailyClock.addMonths(DailyClock.startOfMonth(today), by: -2),
               "범위 시작은 두 달 전 1일")
        expect(!controller.canPlayDaily(
                day: DailyClock.offset(controller.dailyWindowStart, by: -1)),
               "두 달 전 1일 이전 날짜 차단")

        controller.startDaily(kind: .klondike, day: day)
        expect(controller.activeChallenge?.mode == .daily, "일일 도전 시작")
        expect(controller.activeChallenge?.ranked == true, "첫 도전은 순위전")
        expect(controller.game.seed == DailyChallenge.make(day: day, kind: .klondike).seed,
               "고정 시드로 시작")
        expect(controller.game.options == DailyChallenge.make(day: day, kind: .klondike).options,
               "도전 옵션 적용")
        expect(controller.dailyLandingDay() == day,
               "도전 중 목록은 도전 날짜로 열림", controller.dailyLandingDay())

        controller.startDaily(kind: .klondike, day: day)
        expect(controller.activeChallenge != nil, "진행 중 도전 유지")

        controller.newGame(kind: .klondike)
        expect(controller.dailyState.dailyResult(day: day, kind: .klondike)?.outcome == .abandoned,
               "새 게임은 기권 처리")
        expect(controller.activeChallenge == nil, "기권 후 도전 해제")
        expect(controller.dailyLandingDay() == today,
               "도전 없으면 목록은 오늘로 열림", controller.dailyLandingDay())
        expect(controller.dailyState.dailyResult(day: day, kind: .klondike)?.stars == 0,
               "기권은 별 없음")

        controller.startDaily(kind: .klondike, day: day)
        expect(controller.activeChallenge?.ranked == false, "재도전은 연습")
        controller.newGame(kind: .klondike)
        expect(controller.dailyState.dailyResult(day: day, kind: .klondike)?.outcome == .abandoned,
               "연습은 기록을 덮지 않음")

        controller.startEvent(day: eventDay)
        expect(controller.activeChallenge?.mode == .event, "이벤트 시작")
        expect(controller.activeChallenge?.ranked == true, "첫 이벤트는 순위전")
        expect(controller.dailyLandingDay() == eventDay,
               "이벤트 중 목록은 이벤트 날짜로 열림", controller.dailyLandingDay())
        expect(controller.game.options == DailyEvent.make(day: eventDay).options,
               "이벤트 옵션 적용")
        controller.newGame(kind: .klondike)
        expect(controller.dailyState.eventResult(day: eventDay)?.outcome == .abandoned,
               "이벤트 기권 기록")

        expect(controller.totalStars == 0, "기권만으로는 별 없음")
        expect(controller.starLevel == 1, "별 0은 레벨 1")
        expect(controller.availableTableKeys == ["green", "blue", "dark"],
               "레벨 1 탁자 3종", "\(controller.availableTableKeys)")
        expect(controller.availableBackKeys == ["lattice", "rays", "dots"],
               "레벨 1 뒷면 3종", "\(controller.availableBackKeys)")
        expect(controller.dailyStarsPossible == 29, "하루 최대 별 29(6게임·보물 6)")
    }

    private static func checkDailyWin() {
        let controller = GameController()
        // checkDailyFlow가 쓰지 않은 날짜(같은 창 안)에서 순위전으로 시작한다.
        let day = DailyClock.offset(DailyClock.todayKey(), by: -3)
        let kind = GameKind.klondike

        controller.startDaily(kind: kind, day: day)
        clear(controller.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()

        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.status == .won, "도전 승리 판정")

        let result = controller.dailyState.dailyResult(day: day, kind: kind)
        expect(result?.outcome == .won, "도전 결과 기록")
        expect(result?.met.first == true, "도전 승리 목표 달성")
        expect(result?.stars == (result?.met.filter { $0 }.count ?? -1), "도전 별 계산")
        expect(controller.lastChallengeSummary != nil, "도전 결과 요약 생성")
        expect(controller.activeChallenge == nil, "도전 종료")
        expect(controller.dailyState.treasures[
                DailyState.treasureKey(day: day, kind: kind)] == true,
               "승리 판은 보물 3/3 기록")
        expect(controller.dailyState.twists[day] == true, "일일 변형 달성 기록")
        expect(controller.currentTreasureHunt?.day == day,
               "결과 패널에서도 도전 날짜 보물 유지")
        let winHunt = TreasureHunt.make(day: day, kind: kind,
                                        options: controller.game.options)
        expect(!controller.isTreasure(card(winHunt.keys[0].rank, winHunt.keys[0].suit)),
               "수령한 보물은 금테 해제")
        expect(controller.totalStars >= (result?.stars ?? -1) + 2, "별 클럽 별 반영",
               "\(controller.totalStars) / \(result?.stars ?? -1)")
        expect(controller.achievementStatus(id: "daily.first")?.unlocked == true,
               "일일 배지 획득")
        expect(controller.achievementStatus(id: "daily.win")?.unlocked == true,
               "일일 승리 배지 획득")

        controller.returnToChallengeList()
        expect(controller.showDaily, "일일 결과에서 목록으로 복귀")
        expect(!controller.showWin, "일일 결과 패널 닫힘")
    }

    // MARK: v0.4.3 날짜 선택 달력

    private static func checkDailyCalendar() {
        let controller = GameController()
        let today = DailyClock.todayKey()

        let monthStart = DailyClock.startOfMonth(today)
        let days = DailyClock.days(inMonthOf: today)
        expect(days.first == monthStart, "달 시작일")
        expect((28...31).contains(days.count), "달 날짜 수", "\(days.count)")
        expect(days.allSatisfy { $0.hasPrefix(String(monthStart.prefix(7))) },
               "같은 달 날짜만")
        let index = DailyClock.weekdayIndex(today)
        expect((0..<7).contains(index), "요일 인덱스", "\(index)")

        let previous = DailyClock.addMonths(monthStart, by: -1)
        expect(previous < monthStart, "이전 달 이동")
        expect(DailyClock.addMonths(monthStart, by: 1) > monthStart, "다음 달 이동")
        expect(!DailyClock.monthDisplay(monthStart).isEmpty, "달 이름 표시")

        var state = DailyState()
        let day = DailyClock.offset(today, by: -1)
        expect(state.summary(on: day).status == .none, "기록 없음 상태")
        let met = [true, false, false]
        state.recordDaily(day: day, kind: .klondike,
                          result: DailyResult(outcome: .won, score: 100,
                                              time: 10, moves: 5, met: met))
        expect(state.summary(on: day).wins == 1, "승리 집계")
        expect(state.summary(on: day).status == .partial, "일부 승리 상태")
        expect(state.summary(on: day).passed, "패스 표시")
        for kind in GameKind.allCases.dropFirst() {
            state.recordDaily(day: day, kind: kind,
                              result: DailyResult(outcome: .won, score: 100,
                                                  time: 10, moves: 5, met: met))
        }
        expect(state.summary(on: day).played == GameKind.allCases.count,
               "전체 게임 집계")
        expect(state.summary(on: day).status == .cleared, "전부 클리어 상태")

        let lost = DailyClock.offset(today, by: -2)
        state.recordDaily(day: lost, kind: .spider,
                          result: DailyResult(outcome: .lost, score: 10,
                                              time: 20, moves: 8, met: met))
        expect(state.summary(on: lost).status == .failed, "실패 상태")
        expect(state.summary(on: lost).failed == 1, "실패 집계")
        expect(!state.summary(on: lost).passed, "패배는 패스 아님")

        controller.startDaily(kind: .klondike, day: DailyClock.offset(today, by: 1))
        expect(controller.activeChallenge == nil, "미래 날짜 시작 차단")
        controller.startDaily(kind: .klondike,
                              day: DailyClock.offset(controller.dailyWindowStart, by: -1))
        expect(controller.activeChallenge == nil, "범위 이전 날짜 시작 차단")
    }

    // MARK: v0.5 오늘의 보물·임무·변형

    private static func checkDailyExtras() {
        let day = "2026-05-10"
        let dayB = "2026-05-11"
        let options = GameOptions.standard

        // 1) 보물: 날짜·게임 고정, 3장, 랭크 중복 없음
        let hunt = TreasureHunt.make(day: day, kind: .klondike, options: options)
        expect(hunt == TreasureHunt.make(day: day, kind: .klondike, options: options),
               "보물 날짜 고정")
        expect(hunt.keys.count == TreasureHunt.count, "보물 3장", "\(hunt.keys.count)")
        expect(Set(hunt.keys).count == hunt.keys.count, "보물 카드 중복 없음")
        expect(Set(hunt.keys.map(\.rank)).count == hunt.keys.count, "보물 랭크 중복 없음")
        expect(hunt != TreasureHunt.make(day: dayB, kind: .klondike, options: options),
               "보물 날짜마다 다름")
        expect(hunt != TreasureHunt.make(day: day, kind: .spider, options: options),
               "보물 게임마다 다름")

        let spider1 = TreasureHunt.make(day: day, kind: .spider,
                                        options: GameOptions(spiderSuits: 1))
        expect(spider1.keys.allSatisfy { $0.suit == .spades },
               "스파이더 1무늬 보물은 스페이드")
        let spider2 = TreasureHunt.make(day: day, kind: .spider,
                                        options: GameOptions(spiderSuits: 2))
        expect(spider2.keys.allSatisfy { $0.suit == .spades || $0.suit == .hearts },
               "스파이더 2무늬 보물 무늬 제한")

        // 수집 판정: 판에 있으면 미수집, 파운데이션 도달·판에서 제거는 수집.
        let game = GameFactory.make(kind: .klondike, seed: 7)
        clear(game)
        let keys = hunt.keys
        put(game, .tableau, 0, keys.map { card($0.rank, $0.suit) })
        expect(hunt.collectedCount(in: game) == 0, "판에 있으면 미수집")
        put(game, .tableau, 0, keys.dropFirst().map { card($0.rank, $0.suit) })
        put(game, .foundation, 0, [card(keys[0].rank, keys[0].suit)])
        expect(hunt.collectedCount(in: game) == 1, "파운데이션 도달은 수집")
        expect(hunt.isTreasure(card(keys[0].rank, keys[0].suit)), "보물 카드 판별")
        let other = Suit.allCases.first { suit in
            !keys.contains { $0.suit == suit && $0.rank == .ace }
        } ?? .spades
        expect(!hunt.isTreasure(card(.ace, other)), "보물 아닌 카드 판별")
        put(game, .tableau, 0, [])
        expect(hunt.collectedCount(in: game) == 3, "판에서 사라지면 수집",
               "\(hunt.collectedCount(in: game))")

        // 2) 임무: 3개·중복 없음·핵심 1개, 날짜 고정
        let plan = MissionPlan.make(day: day)
        expect(plan == MissionPlan.make(day: day), "임무 날짜 고정")
        expect(plan.missions.count == MissionPlan.count, "임무 3개")
        expect(Set(plan.missions.map(\.kind)).count == plan.missions.count, "임무 중복 없음")
        expect(plan.missions.filter { $0.kind.isCore }.count == 1, "핵심 임무 1개")
        var missionKinds = Set<MissionKind>()
        for offset in 0..<24 {
            let daily = MissionPlan.make(day: DailyClock.offset(day, by: offset))
            missionKinds.formUnion(daily.missions.map(\.kind))
        }
        expect(missionKinds.count > MissionPlan.count, "날짜마다 임무가 달라짐",
               "\(missionKinds.count)종")

        var counters = MissionDay()
        counters.wins = 1
        counters.cleanWins = 1
        counters.finished = 2
        counters.score = 1_500
        counters.dailyWins = 1
        var progressState = DailyState()
        progressState.recordTreasure(day: day, kind: .klondike)
        progressState.recordTwist(day: day)
        expect(plan.progress(.wins2, missions: counters, daily: progressState,
                             today: day) == 1, "임무 승리 진행")
        expect(plan.progress(.clean1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 무취소 진행")
        expect(plan.progress(.plays3, missions: counters, daily: progressState,
                             today: day) == 2, "임무 플레이 진행")
        expect(plan.progress(.score2000, missions: counters, daily: progressState,
                             today: day) == 1_500, "임무 점수 진행")
        expect(plan.progress(.daily1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 일일 승리 진행")
        expect(plan.progress(.treasure1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 보물 진행")
        expect(plan.progress(.twist1, missions: counters, daily: progressState,
                             today: day) == 1, "임무 변형 진행")
        expect(plan.progress(.event1, missions: counters, daily: progressState,
                             today: day) == 0, "임무 이벤트 미진행")

        // 3) 변형: 날짜 고정, 4종, 달성 조건
        expect(DailyTwist.make(day: day) == DailyTwist.make(day: day), "변형 날짜 고정")
        expect(DailyTwist.noUndo.isMet(won: true, elapsed: 10,
                                       usedUndo: false, usedHint: false),
               "취소 금지 달성")
        expect(!DailyTwist.noUndo.isMet(won: true, elapsed: 10,
                                        usedUndo: true, usedHint: false),
               "취소 사용 시 미달")
        expect(!DailyTwist.noUndo.isMet(won: false, elapsed: 10,
                                        usedUndo: false, usedHint: false),
               "변형은 승리 필요")
        expect(DailyTwist.noHint.isMet(won: true, elapsed: 10,
                                       usedUndo: false, usedHint: false)
               && !DailyTwist.noHint.isMet(won: true, elapsed: 10,
                                           usedUndo: false, usedHint: true),
               "힌트 금지 달성")
        expect(DailyTwist.timeLimit.isMet(won: true,
                                          elapsed: DailyTwist.timeLimitSeconds,
                                          usedUndo: false, usedHint: false)
               && !DailyTwist.timeLimit.isMet(won: true,
                                              elapsed: DailyTwist.timeLimitSeconds + 1,
                                              usedUndo: false, usedHint: false),
               "시간 제한 달성")
        expect(DailyTwist.cleanSheet.isMet(won: true, elapsed: 10,
                                           usedUndo: false, usedHint: false)
               && !DailyTwist.cleanSheet.isMet(won: true, elapsed: 10,
                                               usedUndo: true, usedHint: false)
               && !DailyTwist.cleanSheet.isMet(won: true, elapsed: 10,
                                               usedUndo: false, usedHint: true),
               "무결점 달성")
        var twistKinds = Set<DailyTwist>()
        for offset in 0..<40 {
            twistKinds.insert(DailyTwist.make(day: DailyClock.offset(day, by: offset)))
        }
        expect(twistKinds.count == DailyTwist.allCases.count, "변형 4종 순환",
               "\(twistKinds.count)종")
        expect(L(DailyTwist.noUndo.titleKey) != DailyTwist.noUndo.titleKey
               && L(DailyTwist.cleanSheet.detailKey) != DailyTwist.cleanSheet.detailKey,
               "변형 문구 번역")

        // 4) 별 합산
        var state = DailyState()
        expect(state.dailyStars(on: day) == 0, "보너스 없음")
        state.recordTreasure(day: day, kind: .klondike)
        state.recordTreasure(day: day, kind: .spider)
        state.recordTwist(day: day)
        state.missionRewardDays.insert(day)
        expect(state.treasureCount(on: day) == 2, "보물 집계", "\(state.treasureCount(on: day))")
        expect(state.treasureCount(on: dayB) == 0, "다른 날짜 보물 없음")
        expect(state.dailyStars(on: day) == 4, "보물·변형·임무 별 합산",
               "\(state.dailyStars(on: day))")
        expect(state.totalStars == 4, "누적 별에 보너스 합산", "\(state.totalStars)")
        expect(state.summary(on: day).stars == 4, "요약 별에 보너스 합산")

        // 5) 저장 호환
        var round = DailyState()
        round.recordTreasure(day: day, kind: .klondike)
        round.recordTwist(day: day)
        var missionDay = MissionDay()
        missionDay.wins = 2
        missionDay.score = 1_500
        round.setMissionDay(missionDay, for: day)
        round.missionRewardDays.insert(day)
        if let data = try? JSONEncoder().encode(round),
           let back = try? JSONDecoder().decode(DailyState.self, from: data) {
            expect(back.treasures == round.treasures && back.twists == round.twists
                   && back.missionRewardDays == round.missionRewardDays
                   && back.missionDay(day) == missionDay,
                   "보물·임무·변형 저장 왕복")
            expect(back.dailyStars(on: day) == 3, "저장 후 별 유지")
        } else {
            expect(false, "보물·임무·변형 인코딩")
        }

        let legacy = #"{"daily":{"2026-05-10|klondike":{"outcome":"won","score":10,"time":5,"moves":3,"met":[true,false,false]}}}"#
        if let old = try? JSONDecoder().decode(DailyState.self, from: Data(legacy.utf8)) {
            expect(old.treasures.isEmpty && old.twists.isEmpty
                   && old.missions.isEmpty && old.missionRewardDays.isEmpty,
                   "기존 daily.json 새 필드 기본값")
            expect(old.dailyStars(on: day) == 1, "기존 기록 별 유지")
        } else {
            expect(false, "기존 daily.json 디코드")
        }

        // 6) 컨트롤러 연결: 자유 플레이 보물 표시·수집 기록
        let controller = GameController()
        controller.newGame(kind: .klondike)
        guard let live = controller.currentTreasureHunt else {
            expect(false, "자유 플레이 보물 표시")
            return
        }
        expect(live.day == controller.today && live.kind == .klondike,
               "자유 플레이 보물 날짜·게임")
        expect(controller.currentTreasureHunt == live, "보물 캐시 재사용")

        clear(controller.game)
        let liveKeys = live.keys
        for (index, key) in liveKeys.enumerated() {
            put(controller.game, .foundation, index, [card(key.rank, key.suit)])
        }
        let freeSuits = Set(liveKeys.map(\.suit))
        let aceSuit = Suit.allCases.first { !freeSuits.contains($0) } ?? .spades
        put(controller.game, .tableau, 0, [card(.ace, aceSuit)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        let treasureKey = DailyState.treasureKey(day: controller.today, kind: .klondike)
        expect(controller.dailyState.treasures[treasureKey] == true,
               "자유 플레이 보물 3/3 기록")
        expect(controller.dailyState.totalStars >= 1, "보물 별이 별 클럽에 합산")
        expect(controller.treasureClaimed, "보물 칩 수령 표시")

        // 7) 변형이 붙은 일일 도전의 힌트·취소 차단
        let twistDay = DailyClock.offset(DailyClock.todayKey(), by: -6)
        let blocker = GameController()
        blocker.startDaily(kind: .klondike, day: twistDay)
        let twist = DailyTwist.make(day: twistDay)
        expect(blocker.activeDailyTwist == twist, "일일 도전에 그날의 변형 적용")
        if twist.blocksHint {
            expect(!blocker.canHint, "힌트 금지 변형은 힌트 차단")
            blocker.showHint()
            expect(blocker.message == L("msg.twist.noHint"), "힌트 금지 안내")
        } else {
            expect(blocker.canHint, "힌트 가능한 변형")
        }
        if twist.blocksUndo {
            blocker.undo()
            expect(blocker.message == L("msg.twist.noUndo"), "취소 금지 안내")
        }
        expect(blocker.activeChallengeInfo?.twist == twist, "도전 배너에 변형 표시")
        blocker.newGame(kind: .klondike)
    }

    // MARK: v0.4 자동 이동·자동 클리어

    private static func checkAutoPlay() {
        let legacy = #"{"table":"green","back":"lattice"}"#
        let decoded = try? JSONDecoder().decode(AppSettings.self,
                                                from: Data(legacy.utf8))
        expect(decoded?.autoMoveEnabled == true, "기존 설정 자동 이동 기본 켜짐")
        expect(decoded?.autoFinishEnabled == true, "기존 설정 자동 클리어 기본 켜짐")

        var custom = AppSettings()
        custom.autoMoveEnabled = false
        custom.autoFinishEnabled = false
        if let data = try? JSONEncoder().encode(custom),
           let back = try? JSONDecoder().decode(AppSettings.self, from: data) {
            expect(!back.autoMoveEnabled && !back.autoFinishEnabled,
                   "자동 기능 설정 저장·복원")
        } else {
            expect(false, "자동 기능 설정 인코딩")
        }

        // 2는 안전한 카드라 파운데이션으로 자동 이동한다.
        let mover = GameController()
        mover.newGame(kind: .freeCell)
        clear(mover.game)
        put(mover.game, .foundation, 0, [card(.ace, .spades)])
        put(mover.game, .tableau, 0, [card(.king, .spades)])
        put(mover.game, .tableau, 1, [card(.queen, .hearts)])
        put(mover.game, .tableau, 2, [card(.two, .spades)])
        mover.bump()
        mover.autoMoveSafeCards()
        expect(mover.game.topCard(PileID(.foundation, 0))?.rank == .two,
               "2는 자동으로 파운데이션")
        expect(mover.game.pile(PileID(.tableau, 2)).isEmpty,
               "자동 이동 후 원래 열 비움")

        // 플레이어의 수와 뒤따르는 자동 이동은 실행 취소 1회로 함께 되돌린다.
        let combined = GameController()
        combined.newGame(kind: .freeCell)
        combined.settings.autoMoveEnabled = true
        combined.settings.autoFinishEnabled = false
        clear(combined.game)
        put(combined.game, .foundation, 0, [card(.ace, .spades)])
        put(combined.game, .foundation, 1, [card(.ace, .hearts), card(.two, .hearts)])
        put(combined.game, .foundation, 2, [card(.ace, .diamonds), card(.two, .diamonds)])
        put(combined.game, .tableau, 0, [card(.two, .spades)])
        put(combined.game, .tableau, 1, [card(.three, .spades)])
        combined.bump()
        combined.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(combined.game.topCard(PileID(.foundation, 0))?.rank == .three,
               "플레이어 수 뒤 자동 이동")
        combined.undo()
        expect(combined.game.pile(PileID(.tableau, 0)).count == 1
               && combined.game.pile(PileID(.tableau, 1)).count == 1
               && combined.game.topCard(PileID(.foundation, 0))?.rank == .ace,
               "플레이어 수와 자동 이동은 실행 취소 1회")

        // 5는 반대색 파운데이션이 4에 못 미치면 올리지 않는다.
        let cautious = GameController()
        cautious.newGame(kind: .klondike)
        clear(cautious.game)
        put(cautious.game, .foundation, 0,
            Rank.allCases.prefix(4).map { card($0, .hearts) })
        put(cautious.game, .waste, 0, [card(.five, .hearts)])
        cautious.bump()
        cautious.autoMoveSafeCards()
        expect(cautious.game.topCard(PileID(.waste, 0))?.rank == .five,
               "안전하지 않은 5는 그대로")
        put(cautious.game, .foundation, 1,
            Rank.allCases.prefix(4).map { card($0, .clubs) })
        cautious.autoMoveSafeCards()
        expect(cautious.game.topCard(PileID(.waste, 0))?.rank == .five,
               "반대색 한쪽만 4면 아직 대기")
        put(cautious.game, .foundation, 2,
            Rank.allCases.prefix(4).map { card($0, .spades) })
        cautious.autoMoveSafeCards()
        expect(cautious.game.topCard(PileID(.foundation, 0))?.rank == .five,
               "반대색이 4가 되면 5 자동 이동")

        // 파운데이션 이동만으로 이기는 판은 자동 클리어.
        let closer = GameController()
        closer.newGame(kind: .freeCell)
        clear(closer.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(closer.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(closer.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(closer.game, .tableau, 0, [card(.king, .spades)])
        closer.bump()
        expect(closer.game.status == .playing, "자동 클리어 전 진행 중")
        closer.autoFinishIfPossible()
        expect(closer.game.status == .won, "이길 수 있는 판 자동 클리어")
        expect(closer.game.topCard(PileID(.foundation, 3))?.rank == .king,
               "자동 클리어가 마지막 카드까지 올림")

        // 유콘도 안전한 카드를 파운데이션으로 자동 이동한다.
        let yukonMover = GameController()
        yukonMover.newGame(kind: .yukon)
        clear(yukonMover.game)
        for (index, suit) in [Suit.hearts, .spades, .clubs].enumerated() {
            put(yukonMover.game, .foundation, index,
                Rank.allCases.prefix(4).map { card($0, suit) })
        }
        put(yukonMover.game, .tableau, 0, [card(.five, .hearts)])
        yukonMover.bump()
        yukonMover.autoMoveSafeCards()
        expect(yukonMover.game.topCard(PileID(.foundation, 0))?.rank == .five,
               "유콘 안전 카드 자동 이동")

        // 유콘은 열 재배치가 필요한 종반도 자동 완성한다.
        let yukonCloser = GameController()
        yukonCloser.newGame(kind: .yukon)
        clear(yukonCloser.game)
        for (index, suit) in Suit.allCases.enumerated() {
            put(yukonCloser.game, .foundation, index,
                Rank.allCases.prefix(9).map { card($0, suit) })
        }
        for column in 0..<4 {
            let suit = Suit.allCases[column]
            let kingSuit = Suit.allCases[(column + 2) % 4]
            put(yukonCloser.game, .tableau, column,
                [card(.queen, suit), card(.jack, suit),
                 card(.ten, suit), card(.king, kingSuit)])
        }
        yukonCloser.bump()
        yukonCloser.autoFinishIfPossible()
        expect(yukonCloser.game.status == .won, "유콘 종반 자동 완성")

        // 설정 자동 클리어: 켜짐은 이동 뒤 자동 완성, 꺼짐은 같은 국면에서도 멈춤.
        func makeNearWin() -> GameController {
            let c = GameController()
            c.newGame(kind: .freeCell)
            c.settings.autoMoveEnabled = false
            clear(c.game)
            for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
                put(c.game, .foundation, index, Rank.allCases.map { card($0, suit) })
            }
            put(c.game, .foundation, 3,
                Rank.allCases.dropLast().map { card($0, .spades) })
            put(c.game, .freeCell, 0, [card(.king, .spades)])
            put(c.game, .tableau, 0, [card(.king, .hearts)])
            c.bump()
            return c
        }
        let finishOff = makeNearWin()
        finishOff.settings.autoFinishEnabled = false
        finishOff.move(from: PileID(.tableau, 0), index: 0, to: PileID(.tableau, 1))
        expect(finishOff.game.status == .playing,
               "자동 클리어 꺼짐: 이길 수 있어도 자동 완성하지 않음")
        expect(finishOff.game.pile(PileID(.freeCell, 0)).count == 1,
               "자동 클리어 꺼짐: 마지막 카드 그대로")
        let finishOn = makeNearWin()
        finishOn.settings.autoFinishEnabled = true
        finishOn.move(from: PileID(.tableau, 0), index: 0, to: PileID(.tableau, 1))
        expect(finishOn.game.status == .won,
               "자동 클리어 켜짐: 이동 뒤 자동 완성")
        expect(finishOn.game.topCard(PileID(.foundation, 3))?.rank == .king,
               "자동 클리어 켜짐: 마지막 카드까지 올림")

        // 수동 자동 완성(⇧⌘F): 설정과 무관하게 요청할 수 있고, 끝낼 수 없으면 안내만 한다.
        let manual = makeNearWin()
        manual.settings.autoFinishEnabled = false
        expect(manual.canRequestAutoFinish, "수동 자동 완성 가능 상태")
        manual.requestAutoFinish()
        expect(manual.game.status == .won, "설정 꺼짐: 수동 자동 완성으로 승리")
        expect(manual.game.topCard(PileID(.foundation, 3))?.rank == .king,
               "설정 꺼짐: 수동 자동 완성이 마지막 카드까지 올림")
        let notReady = GameController()
        notReady.newGame(kind: .freeCell)
        expect(notReady.canRequestAutoFinish, "프리셀 진행 중 수동 자동 완성 요청 가능")
        notReady.requestAutoFinish()
        expect(notReady.game.status == .playing
               && notReady.message == L("msg.autofinish.none"),
               "끝낼 수 없으면 자동 완성 안내만", notReady.message ?? "nil")
        let unsupported = GameController()
        unsupported.newGame(kind: .spider)
        expect(!unsupported.canRequestAutoFinish, "스파이더는 수동 자동 완성 비대상")
        unsupported.requestAutoFinish()
        expect(unsupported.game.status == .playing
               && unsupported.message == L("msg.autofinish.none"),
               "비대상 게임은 자동 완성 안내만")

        // 스파이더·피라미드·트라이픽스는 자동 이동·자동 클리어 비대상이다.
        for kind in [GameKind.spider, .pyramid, .triPeaks] {
            let nonTarget = GameController()
            nonTarget.newGame(kind: kind)
            nonTarget.settings.autoMoveEnabled = true
            nonTarget.settings.autoFinishEnabled = true
            let before = nonTarget.game.snapshot()
            nonTarget.autoMoveSafeCards()
            nonTarget.autoFinishIfPossible()
            expect(nonTarget.game.status == .playing
                   && nonTarget.game.moves == before.moves
                   && nonTarget.game.piles == before.piles,
                   "자동 기능 비대상 게임 무변화", kind.rawValue)
        }
    }

    private static func checkClock() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        expect(!controller.hasStartedClock, "배분 직후에는 시간이 흐르지 않음")
        expect(controller.elapsed == 0, "배분 직후 시간 0", "\(controller.elapsed)")

        // 1초 넘게 화면만 보고 있어도 시간은 그대로여야 한다.
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        expect(controller.elapsed == 0, "첫 이동 전 1초가 지나도 시간 0",
               "\(controller.elapsed)")

        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        put(controller.game, .tableau, 1, [card(.queen, .hearts)])
        // 스톡이 비면 이 배치는 데드엔드라 패배로 판정된다. 시간 검사만 보려고 한 장 둔다.
        put(controller.game, .stock, 0, [card(.two, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.moves == 1, "첫 이동 기록", "\(controller.moves)")
        expect(controller.hasStartedClock, "첫 이동 뒤 시간이 흐름")

        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        expect(controller.elapsed >= 1, "첫 이동 뒤 1초가 지나면 시간이 늘어남",
               "\(controller.elapsed)")

        // 실행 취소는 시간을 멈추지 않는다.
        controller.undo()
        expect(controller.hasStartedClock, "실행 취소해도 시간은 계속 흐름")

        // 새 판·다시 시작은 다시 첫 이동을 기다린다.
        controller.requestRestart()
        if controller.showRestartConfirm { controller.confirmRestart() }
        expect(!controller.hasStartedClock, "다시 시작하면 첫 이동을 기다림")
        expect(controller.elapsed == 0, "다시 시작하면 시간 0", "\(controller.elapsed)")

        controller.newGame(kind: .freeCell)
        expect(!controller.hasStartedClock, "새 게임도 첫 이동을 기다림")

        // 저장 복원: 이동이 있었던 판만 시간이 이어진다.
        controller.newGame(kind: .klondike)
        controller.tapStock()
        expect(controller.hasStartedClock, "스톡 넘기기로 시계 시작")
        controller.saveNow()
        let restoredMoved = GameController()
        expect(restoredMoved.hasStartedClock, "이동한 판은 복원해도 시간이 이어짐")

        controller.newGame(kind: .klondike)
        controller.saveNow()
        let restoredFresh = GameController()
        expect(!restoredFresh.hasStartedClock, "이동 없는 판은 복원해도 시간이 멈춰 있음")
    }

    private static func checkTimeoutUndo() {
        let controller = GameController()
        // 최근 두 달(플레이 가능 범위) 안에서 시간 제한 변형이 붙은 날을 찾는다.
        var timeoutDay: String?
        for offset in 0..<61 {
            let candidate = DailyClock.offset(controller.today, by: -offset)
            if DailyTwist.make(day: candidate) == .timeLimit {
                timeoutDay = candidate
                break
            }
        }
        guard let day = timeoutDay else {
            expect(false, "시간 제한 변형 날짜 있음")
            return
        }
        controller.startDaily(kind: .klondike, day: day, practice: true)
        expect(controller.activeDailyTwist == .timeLimit, "일일 시간 제한 변형 적용")
        controller.tapStock()
        expect(controller.hasStartedClock && controller.canUndo,
               "시간 제한 판 첫 이동·실행 취소 가능")
        controller.elapsed = DailyTwist.timeLimitSeconds
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        expect(controller.game.status == .lost, "12분 초과로 패배", "\(controller.elapsed)")
        expect(!controller.canUndo, "시간 제한 패배는 실행 취소 불가")
        let moves = controller.moves
        controller.undo()
        expect(controller.game.status == .lost && controller.moves == moves,
               "시간 제한 패배 실행 취소 거부")
        controller.newGame(kind: .klondike)
    }

    private static func checkRestart() {
        let controller = GameController()
        controller.newGame(kind: .klondike)
        let seed = controller.game.seed
        clear(controller.game)
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        put(controller.game, .tableau, 1, [card(.queen, .hearts)])
        // 스톡이 비면 이 배치는 데드엔드라 패배로 판정된다. 진행 검사만 보려고 한 장 둔다.
        put(controller.game, .stock, 0, [card(.two, .diamonds)])
        controller.bump()
        controller.tap(pile: PileID(.tableau, 1), index: 0)
        controller.tap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.moves == 1, "다시 시작 전 이동 1회", "\(controller.moves)")
        expect(controller.hasProgress, "다시 시작 전 진행 있음")

        controller.requestRestart()
        expect(controller.showRestartConfirm, "진행 중이면 다시 시작 확인")
        controller.confirmRestart()
        expect(!controller.showRestartConfirm, "다시 시작 확인 닫힘")
        expect(controller.game.seed == seed, "같은 판 시드로 다시 시작")
        expect(controller.moves == 0 && controller.score == 0, "이동·점수 초기화")
        expect(controller.elapsed == 0, "시간 초기화")
        expect(controller.kind == .klondike, "게임 종류 유지")

        controller.newGame(kind: .klondike)
        let fresh = controller.game.seed
        controller.requestRestart()
        expect(!controller.showRestartConfirm, "진행 없으면 바로 다시 시작")
        expect(controller.game.seed == fresh, "진행 없어도 같은 시드")

        // 컬렉션 도전은 같은 도전을 다시 연다.
        controller.startCollectionChallenge(id: "game.freeCell#0")
        let challengeSeed = controller.game.seed
        controller.startCollectionChallenge(id: "game.freeCell#0")
        expect(controller.activeChallenge?.id == "game.freeCell#0", "컬렉션 도전 유지")
        controller.restartDeal()
        expect(controller.activeChallenge?.id == "game.freeCell#0",
               "다시 시작해도 같은 컬렉션 도전")
        expect(controller.game.seed == challengeSeed, "컬렉션 도전 시드 유지")
        controller.newGame(kind: .klondike)
    }

    // MARK: v0.7.2 재도전

    private static func checkRetry() {
        let today = "2026-05-20"
        let yesterday = "2026-05-19"
        let expiredDay = "2026-03-31"

        func result(_ outcome: DailyOutcome,
                    _ met: [Bool] = [false, false, false]) -> DailyResult {
            DailyResult(outcome: outcome, score: 100, time: 60, moves: 20, met: met)
        }

        var daily = DailyState()
        daily.recordDaily(day: today, kind: .klondike, result: result(.lost))
        daily.recordDaily(day: today, kind: .spider,
                          result: result(.won, [true, false, false]))
        daily.recordDaily(day: today, kind: .freeCell,
                          result: result(.won, [true, true, true]))
        daily.recordDaily(day: yesterday, kind: .pyramid, result: result(.lost))
        daily.recordDaily(day: expiredDay, kind: .triPeaks, result: result(.lost))
        daily.recordEvent(day: today, result: result(.lost))

        var collections = CollectionState()
        collections.record(challengeID: "game.klondike#0", result: result(.lost))
        collections.record(challengeID: "game.klondike#1",
                           result: result(.won, [true, true, false]))
        collections.record(challengeID: "game.klondike#2",
                           result: result(.won, [true, true, true]))

        var puzzles = PuzzleState()
        puzzles.record(puzzleID: "puzzle.klondike#0", result: result(.lost))
        puzzles.record(puzzleID: "puzzle.klondike#1",
                       result: result(.won, [true, false, true]))

        var weekly = WeeklyState()
        let weekStart = WeekClock.start(day: today)
        _ = weekly.record(weekStart: weekStart, stage: 0, result: result(.lost))
        _ = weekly.record(weekStart: weekStart, stage: 0, result: result(.lost))
        expect(weekly.run(weekStart: weekStart)?.failed == true, "주간 실패 상태")

        let items = RetryCatalog.items(daily: daily, collections: collections,
                                       puzzles: puzzles,
                                       weeklyRun: weekly.run(weekStart: weekStart),
                                       weekStart: weekStart, today: today)

        expect(items.count == 8, "재도전 항목 8개", "\(items.count)")

        // 화면 숫자는 모두 같은 목록에서 나온다. 분류가 겹치지 않으므로
        // 버킷 합·모드 칩 합·상태 칩 합이 총계와 같아야 한다.
        let retrySummary = RetrySummary(items: items)
        expect(retrySummary.total == 8, "요약 총계 8", "\(retrySummary.total)")
        expect(retrySummary.count(.failed) == 3, "미해결 실패 3개",
               "\(retrySummary.count(.failed))")
        expect(retrySummary.count(.partial) == 2, "미해결 부분 2개",
               "\(retrySummary.count(.partial))")
        expect(retrySummary.count(.practice) == 3, "오늘 연습 3개",
               "\(retrySummary.count(.practice))")
        expect(retrySummary.count(.expired) == 0, "만료 항목 없음",
               "\(retrySummary.count(.expired))")
        expect(RetryBucket.allCases.reduce(0) { $0 + retrySummary.count($1) }
               == retrySummary.total, "버킷 합 = 총계")
        expect(RetryStatusFilter.allCases
               .filter { $0 != .all }
               .reduce(0) { $0 + retrySummary.count(for: $1) } == retrySummary.total,
               "상태 칩 합 = 총계")
        expect(RetryModeFilter.allCases
               .filter { $0 != .all }
               .reduce(0) { $0 + retrySummary.count(for: $1) } == retrySummary.total,
               "모드 칩 합 = 총계")
        for filter in RetryModeFilter.allCases {
            expect(retrySummary.count(for: filter)
                   == items.filter(filter.matches).count,
                   "모드 칩 \(filter.rawValue) = 목록 행 수")
        }
        for filter in RetryStatusFilter.allCases {
            expect(retrySummary.count(for: filter)
                   == items.filter(filter.matches).count,
                   "상태 칩 \(filter.rawValue) = 목록 행 수")
        }

        let todayDaily = items.first {
            $0.mode == .daily && $0.day == today && $0.kind == .klondike
        }
        expect(todayDaily?.group == .todayPractice, "오늘 실패는 오늘 연습")
        expect(todayDaily?.action == .practice, "일일은 연습 재도전")
        expect(todayDaily?.isPracticeOnly == true, "일일 연습은 미해결 아님")
        expect(todayDaily?.expired == false, "오늘은 만료 아님")

        expect(!items.contains { $0.mode == .daily && $0.day == yesterday },
               "지난 날짜 연습은 목록에 없음")
        expect(!items.contains { $0.day == expiredDay },
               "기간 지난 날짜는 목록에 없음")

        expect(!items.contains {
            $0.mode == .daily && $0.day == today && $0.kind == .freeCell
        }, "전부 달성한 일일은 제외")
        expect(!items.contains {
            $0.mode == .daily && $0.day == today && $0.kind == .triPeaks
        }, "시작 안 한 도전은 제외")

        let collection = items.first {
            $0.mode == .collection && $0.challengeID == "game.klondike#0"
        }
        expect(collection?.action == .retry, "컬렉션은 기록 갱신 재도전")
        expect(collection?.group == .ready, "컬렉션은 바로 재도전")

        let puzzle = items.first { $0.mode == .puzzle }
        expect(puzzle?.action == .retry, "퍼즐은 기록 갱신 재도전")

        let weeklyItem = items.first { $0.mode == .weekly }
        expect(weeklyItem?.action == .weeklyRestart, "주간은 원정대 재시작")
        expect(weeklyItem?.status == .failed, "주간은 실패")

        expect(items.first?.group == .ready, "실행 가능한 항목이 먼저")

        // 별을 모두 채우면 목록에서 사라진다.
        var improved = collections
        improved.record(challengeID: "game.klondike#1",
                        result: result(.won, [true, true, true]))
        let resolved = RetryCatalog.items(daily: daily, collections: improved,
                                          puzzles: puzzles,
                                          weeklyRun: weekly.run(weekStart: weekStart),
                                          weekStart: weekStart, today: today)
        expect(!resolved.contains { $0.challengeID == "game.klondike#1" },
               "별을 모두 채운 컬렉션은 사라짐")

        // 원정대를 다시 시작하면 실패 항목도 사라진다.
        var restarted = weekly
        restarted.restart(weekStart: weekStart)
        let afterRestart = RetryCatalog.items(
            daily: daily, collections: collections, puzzles: puzzles,
            weeklyRun: restarted.run(weekStart: weekStart),
            weekStart: weekStart, today: today)
        expect(!afterRestart.contains { $0.mode == .weekly },
               "원정대를 다시 시작하면 사라짐")

        var summaryState = DailyState()
        summaryState.recordEvent(day: today, result: result(.won, [true, true, true]))
        expect(summaryState.summary(on: today).status == .partial,
               "이벤트만 이기면 부분")
        summaryState.recordDaily(day: today, kind: .klondike,
                                 result: result(.abandoned))
        let summary = summaryState.summary(on: today)
        expect(summary.status == .partial, "기권+이벤트 승리는 부분")
        expect(summary.failed == 1 && summary.abandoned == 1, "기권 집계")

        var allLost = DailyState()
        for kind in GameKind.allCases {
            allLost.recordDaily(day: today, kind: kind, result: result(.lost))
        }
        expect(allLost.summary(on: today).status == .failed, "전부 실패 상태")
        expect(allLost.summary(on: today).failed == GameKind.allCases.count,
               "전부 실패 집계")

        // 컨트롤러: 재도전은 연습으로 시작하고 기존 기록을 바꾸지 않는다.
        let realToday = DailyClock.todayKey()
        let practiceController = GameController()
        var liveDaily = DailyState()
        liveDaily.recordDaily(day: realToday, kind: .klondike,
                              result: result(.lost))
        practiceController.restoreProgress(stats: Stats(), daily: liveDaily,
                                           achievements: AchievementState())
        let practiceItem = practiceController.retryItems.first {
            $0.mode == .daily && $0.day == realToday && $0.kind == .klondike
        }
        expect(practiceItem != nil, "컨트롤러 재도전 항목")
        expect(practiceController.retryFailedCount == 0,
               "연습 항목은 미해결 배지에 안 셈")
        expect(practiceController.retryPracticeCount == 1, "연습 항목 수")
        if let practiceItem {
            practiceController.performRetry(practiceItem)
            expect(practiceController.activeChallenge?.mode == .daily,
                   "재도전은 일일 시작")
            expect(practiceController.activeChallenge?.ranked == false,
                   "재도전은 연습")
            expect(practiceController.dailyState
                    .dailyResult(day: realToday, kind: .klondike)?.outcome == .lost,
                   "연습은 기록을 바꾸지 않음")
        }

        // 순위전 진행 중 다른 도전을 시작하면 기권으로 남는다.
        let guardController = GameController()
        guardController.restoreProgress(stats: Stats(), daily: DailyState(),
                                        collections: collections,
                                        achievements: AchievementState())
        // 앞선 검사에서 저장된 진행 중 도전을 버리고 깨끗한 상태로 시작한다.
        guardController.newGame(kind: .klondike)
        guardController.startDaily(kind: .klondike, day: realToday)
        expect(guardController.activeChallenge?.ranked == true, "새 일일은 순위전")
        if let collectionItem = guardController.retryItems.first(where: {
            $0.mode == .collection
        }) {
            guardController.performRetry(collectionItem)
            expect(guardController.activeChallenge?.mode == .collection,
                   "컬렉션 재도전 시작")
            expect(guardController.dailyState
                    .dailyResult(day: realToday, kind: .klondike)?.outcome == .abandoned,
                   "순위전은 기권 기록")
        }

        // 뒤 검사가 깨끗한 저장 상태에서 시작하도록 되돌린다.
        guardController.newGame(kind: .klondike)
        guardController.restoreProgress(stats: Stats(), daily: DailyState(),
                                        achievements: AchievementState())
    }

    // MARK: v0.4 컬렉션

    private static func scoreGoal(_ challenge: CollectionChallengeDef) -> Int {
        if case .score(let value) = challenge.goals[1] { return value }
        return 0
    }

    private static func checkCollections() {
        let all = CollectionCatalog.all
        expect(all.count == 21, "컬렉션 21개", "\(all.count)")
        expect(CollectionCatalog.gameCollections.count == 5, "게임 컬렉션 5개")
        expect(CollectionCatalog.mixedCollections.count == 16, "혼합 컬렉션 16개")
        expect(CollectionCatalog.gameCollections.allSatisfy { $0.challenges.count == 8 },
               "게임 컬렉션 도전 8개")
        expect(CollectionCatalog.mixedCollections.allSatisfy { $0.challenges.count == 5 },
               "혼합 컬렉션 도전 5개")
        expect(Set(all.map(\.id)).count == all.count, "컬렉션 id 고유")

        let challengeIDs = all.flatMap { $0.challenges.map(\.id) }
        expect(challengeIDs.count == 120, "도전 120개", "\(challengeIDs.count)")
        expect(Set(challengeIDs).count == challengeIDs.count, "도전 id 고유")
        expect(challengeIDs.allSatisfy { CollectionCatalog.hasVerifiedSeed($0) },
               "120도전 모두 감사 확인 시드")
        expect(all.allSatisfy { (0...3).contains($0.difficultyTier) },
               "컬렉션 대표 난이도 0~3")

        // 컬렉션 도전은 경계 안에서 승리를 확인한 판만 쓴다. 4무늬 스파이더는 제외한다.
        let collectionChallenges = all.flatMap(\.challenges)
        expect(collectionChallenges.allSatisfy { $0.options.spiderSuits != 4 },
               "컬렉션 스파이더 4무늬 제외")
        let maxScore: [GameKind: Int] = [.klondike: 700, .freeCell: 500, .spider: 1_100,
                                         .pyramid: 520, .triPeaks: 650, .yukon: 625]
        let minMoves: [GameKind: Int] = [.klondike: 60, .freeCell: 52, .spider: 60,
                                          .pyramid: 14, .triPeaks: 52, .yukon: 52]
        var goalsAchievable = true
        for challenge in collectionChallenges {
            for goal in challenge.goals {
                switch goal {
                case .score(let value):
                    goalsAchievable = goalsAchievable && value <= (maxScore[challenge.kind] ?? value)
                case .moves(let value):
                    goalsAchievable = goalsAchievable && value >= (minMoves[challenge.kind] ?? value)
                default:
                    break
                }
            }
        }
        expect(goalsAchievable, "도전 목표가 게임 상한·최소 이동 안에 있음")

        guard let klondike = CollectionCatalog.collection(id: "game.klondike") else {
            expect(false, "클론다이크 컬렉션 조회")
            return
        }
        expect(klondike.challenges.allSatisfy { $0.goals.count == 3 && $0.goals.first == .win },
               "도전 목표 3개·첫 목표 승리")
        expect(klondike.challenges[0].options.klondikeDraw == 1
               && klondike.challenges[1].options.klondikeDraw == 3,
               "도전마다 1/3장 교대")
        expect(klondike.starTarget == 24 && klondike.crownTarget == 8,
               "게임 컬렉션 목표 24별·8왕관",
               "\(klondike.starTarget)/\(klondike.crownTarget)")
        expect(scoreGoal(klondike.challenges[6]) > scoreGoal(klondike.challenges[0]),
               "도전이 갈수록 어려워짐",
               "\(scoreGoal(klondike.challenges[6])) vs \(scoreGoal(klondike.challenges[0]))")

        if let spider = CollectionCatalog.collection(id: "game.spider") {
            let suits = Set(spider.challenges.map(\.options.spiderSuits))
            expect(suits == [1, 2], "스파이더 컬렉션 1·2무늬", "\(suits.sorted())")
            expect(spider.challenges.allSatisfy { $0.kind == .spider }, "스파이더 도전은 스파이더")
        } else {
            expect(false, "스파이더 컬렉션 조회")
        }

        let mixedConsecutive = CollectionCatalog.mixedCollections.allSatisfy { collection in
            let indices = collection.challenges.compactMap {
                GameKind.allCases.firstIndex(of: $0.kind)
            }
            guard indices.count == 5, Set(indices).count == 5 else { return false }
            return (0..<4).allSatisfy { indices[$0 + 1] == (indices[$0] + 1) % 6 }
        }
        expect(mixedConsecutive, "혼합 컬렉션은 6게임을 순환하며 5게임 연속 배치")
        if let classic = CollectionCatalog.collection(id: "mixed.classic") {
            let kinds = Set(classic.challenges.map(\.kind))
            expect(kinds.count == 5, "혼합 컬렉션은 5게임", "\(kinds.count)")
        } else {
            expect(false, "클래식 컬렉션 조회")
        }

        if let first = CollectionCatalog.challenge(id: "game.klondike#3") {
            expect(first.challenge == klondike.challenges[3], "도전 정의 고정")
            expect(first.collection.id == "game.klondike", "도전으로 컬렉션 조회")
        } else {
            expect(false, "도전 id 조회")
        }
        expect(CollectionCatalog.challenge(id: "nope#0") == nil, "없는 도전은 nil")
        expect(CollectionCatalog.collection(id: "nope") == nil, "없는 컬렉션은 nil")

        expect(all.allSatisfy { L($0.titleKey) != $0.titleKey }, "컬렉션 이름 번역")
        expect(all.allSatisfy { L($0.subtitleKey) != $0.subtitleKey }, "컬렉션 설명 번역")
        expect(all.allSatisfy { collection in
            collection.challenges.allSatisfy {
                L($0.difficultyKey) != $0.difficultyKey
                    && L($0.ruleKey) != $0.ruleKey
                    && $0.goals.allSatisfy { !$0.label.isEmpty && !$0.shortLabel.isEmpty }
            }
        }, "도전 문구 번역")

        expect(CollectionCatalog.collection(id: "mixed.easy")?.unlockLevel == 1,
               "이지는 레벨 1")
        expect(CollectionCatalog.collection(id: "mixed.xbox20")?.unlockLevel == 8,
               "Xbox 20주년은 레벨 8")

        var state = CollectionState()
        state.record(challengeID: "game.klondike#0", result: result(stars: 3))
        state.record(challengeID: "game.klondike#1", result: result(stars: 1))
        let progress = state.progress(for: klondike)
        expect(progress.stars == 4 && progress.crowns == 2 && progress.cleared == 2,
               "컬렉션 진행도 계산",
               "\(progress.stars)별 \(progress.crowns)왕관 \(progress.cleared)완료")
        expect(abs(progress.xp - 0.25) < 0.001, "컬렉션 XP", "\(progress.xp)")
        expect(state.totalStars == 4 && state.totalCrowns == 2, "컬렉션 누적 별·왕관")

        state.record(challengeID: "game.klondike#0", result: result(stars: 1))
        expect(state.result(challengeID: "game.klondike#0")?.stars == 3,
               "낮은 기록은 덮지 않음")

        let better = DailyResult(outcome: .won, score: 5_000, time: 10, moves: 5,
                                 met: [true, true, true])
        state.record(challengeID: "game.klondike#0", result: better)
        expect(state.result(challengeID: "game.klondike#0")?.score == 5_000,
               "같은 별이면 높은 점수 유지")

        let empty = CollectionState().progress(for: klondike)
        expect(empty.stars == 0 && empty.crowns == 0 && empty.xp == 0, "빈 컬렉션 0%")
    }

    private static func checkCollectionFlow() {
        let controller = GameController()
        let id = "game.klondike#0"
        guard let entry = CollectionCatalog.challenge(id: id) else {
            expect(false, "컬렉션 도전 조회")
            return
        }

        controller.startCollectionChallenge(id: id)
        expect(controller.activeChallenge?.mode == .collection, "컬렉션 도전 시작")
        expect(controller.activeChallenge?.id == id, "컬렉션 도전 id 유지")
        expect(controller.game.seed == entry.challenge.seed, "컬렉션 고정 시드")
        expect(controller.game.options == entry.challenge.options, "컬렉션 옵션 적용")
        expect(controller.activeChallengeInfo?.mode == .collection, "컬렉션 배너")
        expect(controller.activeChallengeInfo?.goals == entry.challenge.goals, "배너 목표 일치")
        expect(controller.activeChallengeInfo?.difficultyTier == entry.challenge.tier,
               "배너 난이도 일치")
        expect(controller.activeChallengeInfo?.labelKey == "collection.attempt", "배너 라벨")
        expect(controller.activeChallengeInfo?.title.contains(L(entry.collection.titleKey)) == true,
               "배너 제목에 컬렉션 이름")

        controller.startCollectionChallenge(id: id)
        expect(controller.activeChallenge?.id == id, "진행 중 도전 유지")

        controller.newGame(kind: .klondike)
        expect(controller.activeChallenge == nil, "나가면 도전 해제")
        expect(controller.collectionResult(challengeID: id) == nil, "나가기는 기록하지 않음")

        controller.startCollectionChallenge(id: id)
        clear(controller.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)

        expect(controller.game.status == .won, "컬렉션 승리 판정")
        let recorded = controller.collectionResult(challengeID: id)
        expect(recorded?.outcome == .won, "컬렉션 승리 기록")
        expect(controller.collectionProgress(id: "game.klondike")?.crowns == 1, "왕관 1개")
        expect(controller.collectionProgress(id: "game.klondike")?.stars == (recorded?.stars ?? -1),
               "별 누적")
        expect(controller.lastChallengeSummary?.mode == .collection, "컬렉션 결과 요약")
        expect(controller.lastChallengeSummary?.labelKey == "collection.attempt",
               "결과 요약 라벨")
        expect(controller.activeChallenge == nil, "승리 후 도전 종료")
        expect(controller.totalStars
               == controller.dailyState.totalStars + controller.collectionState.totalStars
               + controller.weeklyState.totalStars + controller.seasonState.totalStars
               + controller.albumState.stars + controller.puzzleState.totalStars,
               "별 클럽 총합에 컬렉션 포함")

        expect(controller.showWin, "컬렉션 결과 패널 표시")
        controller.returnToChallengeList()
        expect(controller.showCollections, "컬렉션 결과에서 컬렉션 목록으로 복귀")
        expect(controller.collectionReturnID == "game.klondike",
               "복귀 시 마지막 컬렉션 상세 유지", controller.collectionReturnID ?? "nil")
        expect(!controller.showWin && !controller.showLost, "컬렉션 결과 패널 닫힘")

        controller.startCollectionChallenge(id: "mixed.xbox20#0")
        expect(controller.activeChallenge == nil, "잠긴 컬렉션은 시작하지 않음")

        var rich = CollectionState()
        for index in 0..<30 {
            rich.record(challengeID: "test#\(index)", result: result(stars: 3))
        }
        controller.restoreProgress(stats: Stats(),
                                   daily: DailyState(),
                                   collections: rich,
                                   achievements: AchievementState())
        expect(controller.starLevel >= 8, "별 90개는 레벨 8 이상", "\(controller.starLevel)")
        expect(controller.isCollectionUnlocked(id: "mixed.xbox20"), "레벨 8이면 Xbox 컬렉션 해금")
        controller.startCollectionChallenge(id: "mixed.xbox20#0")
        expect(controller.activeChallenge?.mode == .collection, "해금 후 컬렉션 시작")
        controller.newGame(kind: .klondike)
    }

    private static func checkCollectionPersistence() {
        expect((try? JSONDecoder().decode(CollectionState.self, from: Data("{}".utf8))) != nil,
               "빈 collections.json 허용")
        expect((try? JSONDecoder().decode(CollectionState.self,
                                          from: Data("{}".utf8)))?.totalStars == 0,
               "빈 collections.json 별 0")

        let json = #"{"results":{"game.klondike#0":{"outcome":"won","score":900,"time":120,"moves":40,"met":[true,true,false]}}}"#
        if let data = json.data(using: .utf8),
           let state = try? JSONDecoder().decode(CollectionState.self, from: data) {
            expect(state.result(challengeID: "game.klondike#0")?.stars == 2,
                   "collections.json 읽기")
            expect(state.totalCrowns == 1, "collections.json 왕관")
        } else {
            expect(false, "collections.json 디코딩")
        }

        let controller = GameController()
        let id = "game.spider#2"
        controller.startCollectionChallenge(id: id)
        controller.saveNow()
        let restored = GameController()
        expect(restored.activeChallenge?.mode == .collection,
               "진행 중 컬렉션 복원")
        expect(restored.activeChallenge?.id == id, "복원된 컬렉션 도전 id")
        restored.newGame(kind: .klondike)

        // 컬렉션 별은 저장 파일에 남고, 초기화하면 사라진다.
        var state = CollectionState()
        state.record(challengeID: id, result: result(stars: 3))
        controller.restoreProgress(stats: Stats(), daily: DailyState(),
                                   collections: state, achievements: AchievementState())
        expect(controller.collectionState.totalStars == 3, "컬렉션 저장 반영")
        controller.resetProgress()
        expect(controller.collectionState.totalStars == 0, "진행 초기화가 컬렉션도 지움")
    }

    // MARK: v0.6·v0.7 주간·시즌·앨범·퍼즐·랭크

    private static func checkWeekly() {
        let week = "2026-03-16" // 월요일
        expect(WeekClock.start(day: week) == week, "주 시작일 월요일",
               WeekClock.start(day: week))
        expect(WeekClock.start(day: "2026-03-22") == week, "일요일도 같은 주")
        expect(WeekClock.end(start: week) == "2026-03-22", "주 종료일 일요일",
               WeekClock.end(start: week))
        expect(WeekClock.days(start: week).count == 7, "한 주 7일")
        expect(!WeekClock.rangeDisplay(start: week).isEmpty, "주 범위 표시")

        let plan = WeeklyPlan.make(weekStart: week)
        expect(plan == WeeklyPlan.make(weekStart: week), "주간 계획 고정")
        expect(plan.stages.count == 5, "주간 5단계")
        expect(Set(plan.stages.map(\.kind)).count == 5, "주간 단계마다 다른 게임")
        expect(plan.stages.last?.isBoss == true, "마지막 단계가 보스")
        expect(plan.stages.allSatisfy { (0...3).contains($0.tier) }, "주간 난이도 0~3")
        expect(plan.stages.allSatisfy { $0.goals.count == 3 && $0.goals.first == .win },
               "주간 목표 3개")
        expect(plan != WeeklyPlan.make(weekStart: "2026-03-23"), "주마다 다른 계획")

        let seedsByKind = Dictionary(uniqueKeysWithValues: GameKind.allCases.map { kind in
            (kind, Set(CollectionCatalog.all.flatMap(\.challenges)
                .filter { $0.kind == kind }.map(\.seed)))
        })
        expect(plan.stages.allSatisfy { seedsByKind[$0.kind]?.contains($0.seed) == true },
               "주간은 검증된 컬렉션 시드 사용")

        let stageID = WeeklyPlan.stageID(weekStart: week, stage: 2)
        expect(WeeklyPlan.parseStageID(stageID)?.weekStart == week
               && WeeklyPlan.parseStageID(stageID)?.stage == 2, "주간 단계 id 왕복")
        expect(WeeklyPlan.parseStageID("bad") == nil, "잘못된 주간 id")

        var state = WeeklyState()
        var run = state.ensureRun(weekStart: week)
        expect(run.lives == 2 && run.stage == 0, "원정대 초기 목숨·단계")
        run = state.record(weekStart: week, stage: 0, result: result(stars: 3))
        expect(run.stage == 1 && run.stageStars == 1, "1단계 승리 → 다음 단계")
        run = state.record(weekStart: week, stage: 1, result: result(stars: 0, outcome: .lost))
        expect(run.lives == 1 && run.stage == 1, "패배 시 목숨 감소·단계 유지")
        run = state.record(weekStart: week, stage: 1, result: result(stars: 0, outcome: .lost))
        expect(run.failed && run.lives == 0, "목숨 0이면 실패")
        run = state.restart(weekStart: week)
        expect(run.stage == 0 && run.lives == 2 && !run.failed && run.results.isEmpty,
               "실패한 주 재시작")
        for stage in 0..<5 {
            run = state.record(weekStart: week, stage: stage, result: result(stars: 3))
        }
        expect(run.completed && run.chestStars == 3, "완주 시 상자 별 3",
               "\(run.chestStars)")
        expect(run.stars == 5 + 3, "원정대 별 합계", "\(run.stars)")
        expect(state.restart(weekStart: week).completed, "완주한 주는 재시작 불가")
        expect(state.stars(inMonthOf: week) == 8, "이번 달 주간 별",
               "\(state.stars(inMonthOf: week))")
        expect(state.stars(inMonthOf: "2026-04-01") == 0, "다른 달 주간 별 0")
        expect(state.record(weekStart: "2026-03-23", stage: 0,
                            result: result(stars: 3)).stage == 1, "다른 주는 독립")
    }

    private static func checkSeason() {
        expect(SeasonPlan.tiers.count == 6, "시즌 6단계")
        expect(SeasonPlan.tiers.map(\.xp) == SeasonPlan.tiers.map(\.xp).sorted(),
               "시즌 XP 오름차순")
        expect(SeasonPlan.reached(0) == 0, "시즌 XP 0")
        expect(SeasonPlan.reached(40) == 1, "시즌 XP 40")
        expect(SeasonPlan.reached(550) == 6, "시즌 XP 최고")
        expect(SeasonPlan.next(after: 0)?.index == 0, "다음 시즌 단계")
        expect(SeasonPlan.next(after: 550) == nil, "시즌 마지막")

        var season = SeasonState()
        let month = "2026-03-01"
        expect(season.bonusStars(month: month) == 0, "시즌 초기 보너스 0")
        expect(season.claim(month: month, tier: 0), "시즌 1단계 수령")
        expect(!season.claim(month: month, tier: 0), "같은 단계 중복 수령 불가")
        expect(season.bonusStars(month: month) == SeasonPlan.tiers[0].stars,
               "시즌 보너스 별")
        expect(season.bonusStars(month: "2026-04-01") == 0, "다른 달 시즌 독립")
        expect(!season.claim(month: month, tier: 99), "없는 단계 수령 불가")
        expect(season.totalStars == SeasonPlan.tiers[0].stars, "시즌 총 별")
        expect(season.claimedCount(month: month) == 1, "시즌 수령 수")
    }

    private static func checkAlbum() {
        expect(AlbumCatalog.order.count == 52, "앨범 52장")
        expect(Set(AlbumCatalog.order.map(\.id)).count == 52, "앨범 카드 중복 없음")
        for suit in Suit.allCases {
            expect(AlbumCatalog.order.filter { $0.suit == suit }.count == 13,
                   "\(suit.rawValue) 무늬 13장")
            expect(AlbumCatalog.cards(for: suit).map(\.rank) == Rank.allCases,
                   "\(suit.rawValue) 무늬 카드 정렬")
        }
        expect(AlbumCard(id: "3|1")?.suit == .spades, "앨범 카드 id 해석")

        var album = AlbumState()
        expect(album.collected == 0 && !album.complete, "앨범 초기")
        let first = album.unlockNext()
        expect(first == AlbumCatalog.order.first, "앨범 첫 카드 순서")
        expect(album.collected == 1 && album.isCollected(AlbumCatalog.order[0]),
               "앨범 카드 수집 기록")
        expect(!album.isCollected(AlbumCatalog.order[1]), "다음 카드는 미수집")
        expect(album.stars == 0, "무늬 미완성 별 0")
        while album.unlockNext() != nil {}
        expect(album.complete && album.collected == 52, "앨범 52장 완성")
        expect(album.stars == 4 + 3, "앨범 별 4+3", "\(album.stars)")
        expect(album.unlockNext() == nil, "완성 후 더 열지 않음")
        expect(Suit.allCases.allSatisfy { album.count(for: $0) == 13 }, "무늬별 13장 수집")
    }

    private static func checkPuzzles() {
        let weekStart = WeekClock.start(day: DailyClock.todayKey())
        let all = PuzzleCatalog.all(weekStart: weekStart)
        expect(all.count == 18, "퍼즐 18개")
        expect(Set(all.map(\.id)).count == 18, "퍼즐 id 중복 없음")
        expect(GameKind.allCases.allSatisfy {
            PuzzleCatalog.puzzles(for: $0, weekStart: weekStart).count == 3
        }, "게임당 퍼즐 3개")
        for kind in GameKind.allCases {
            let slots = PuzzleCatalog.puzzles(for: kind, weekStart: weekStart)
            let indices = slots.map {
                PuzzleCatalog.seedIndex(kind: kind, slot: $0.number - 1,
                                        weekStart: weekStart)
            }
            expect(Set(indices).count == slots.count,
                   "퍼즐 시드 인덱스 중복 없음", "\(kind.rawValue): \(indices)")
            expect(Set(slots.map(\.seed)).count == slots.count,
                   "퍼즐 시드 중복 없음", kind.rawValue)
        }
        expect(all.allSatisfy {
            $0.goals.count == 3 && $0.goals[0] == .win && $0.goals[2] == .noHint
        }, "퍼즐 목표 승리+기준+힌트 없이")
        expect(all.allSatisfy { $0.parMoves > 0 }, "퍼즐 기준 이동 수")
        expect(PuzzleCatalog.puzzle(id: "puzzle.klondike#0",
                                    weekStart: weekStart)?.kind == .klondike, "퍼즐 조회")
        expect(!all[0].name.isEmpty, "퍼즐 이름")
        expect(PuzzleCatalog.puzzles(for: .yukon, weekStart: weekStart).count == 3,
               "유콘 퍼즐 3개")
        for puzzle in all {
            let slot = puzzle.number - 1
            let index = PuzzleCatalog.seedIndex(kind: puzzle.kind, slot: slot,
                                                weekStart: weekStart)
            expect(puzzle.seed == CollectionCatalog.auditedSeed(kind: puzzle.kind,
                                                               index: index),
                   "퍼즐은 감사 검증 시드 사용", puzzle.id)
            expect(puzzle.options == CollectionCatalog.options(kind: puzzle.kind,
                                                               index: index),
                   "퍼즐 옵션 일치", puzzle.id)
        }
        let nextWeek = DailyClock.offset(weekStart, by: 7)
        let rotated = PuzzleCatalog.all(weekStart: nextWeek)
        expect(rotated.contains { next in
            guard let now = all.first(where: { $0.id == next.id }) else { return false }
            return now.seed != next.seed
        }, "다음 주 퍼즐 시드 회전")
        expect(PuzzleCatalog.all(weekStart: weekStart).map(\.seed) == all.map(\.seed),
               "주차를 바꿨다 돌아와도 같은 퍼즐")
        expect(PuzzleCatalog.puzzle(id: "puzzle.klondike#0",
                                    weekStart: weekStart)?.seed
                   == all.first { $0.id == "puzzle.klondike#0" }?.seed,
               "주차 전환 뒤 퍼즐 id 조회 일치")
        expect(CollectionCatalog.all.allSatisfy {
            CollectionCatalog.collection(id: $0.id)?.id == $0.id
        }, "컬렉션 id 색인 조회")

        var state = PuzzleState(weekStart: weekStart)
        let id = "puzzle.klondike#0"
        state.record(puzzleID: id, result: DailyResult(outcome: .won, score: 500,
                                                       time: 100, moves: 90,
                                                       met: [true, false, false]))
        expect(state.solvedCount == 1 && state.parCount == 0, "퍼즐 해결 기록")
        state.record(puzzleID: id, result: DailyResult(outcome: .won, score: 500,
                                                       time: 100, moves: 80,
                                                       met: [true, true, false]))
        expect(state.parCount == 1, "퍼즐 기준 달성 기록")
        state.record(puzzleID: id, result: DailyResult(outcome: .won, score: 400,
                                                       time: 100, moves: 95,
                                                       met: [true, false, false]))
        expect(state.parCount == 1, "퍼즐 최고 기록 유지")
        expect(state.totalStars == 2, "퍼즐 별 합계")
        state.sync(weekStart: weekStart)
        expect(state.solvedCount == 1, "같은 주차 기록 유지")
        state.sync(weekStart: nextWeek)
        expect(state.solvedCount == 0 && state.totalStars == 0 && state.weekStart == nextWeek,
               "주차가 바뀌면 퍼즐 기록 초기화")
    }

    private static func checkRanks() {
        expect(GameRank.level(wins: 0) == 0, "랭크 0승")
        expect(GameRank.level(wins: 3) == 1, "랭크 3승")
        expect(GameRank.level(wins: 50) == GameRank.maxLevel, "랭크 최고")
        expect(GameRank.level(wins: 999) == GameRank.maxLevel, "랭크 상한")
        expect(GameRank.winsToNext(0)?.remaining == 3, "다음 랭크까지 3승")
        expect(GameRank.winsToNext(50) == nil, "최고 랭크 다음 없음")
        var titlesOK = true
        for level in 0...GameRank.maxLevel
        where L(GameRank.titleKey(level)) == GameRank.titleKey(level) {
            titlesOK = false
        }
        expect(titlesOK, "랭크 이름 번역")
        expect(Suit.allCases.allSatisfy { L($0.nameKey) != $0.nameKey }, "무늬 이름 번역")
        expect(JourneyTab.allCases.allSatisfy { L($0.titleKey) != $0.titleKey },
               "여정 탭 이름 번역")
    }

    private static func checkJourneyFlow() {
        let controller = GameController()
        controller.restoreProgress(stats: Stats(), daily: DailyState(),
                                   achievements: AchievementState())
        controller.newGame(kind: .klondike)

        // 주간 단계 시작
        let week = controller.currentWeekStart
        let plan = controller.weeklyPlan
        controller.startWeeklyStage()
        expect(controller.activeChallenge?.mode == .weekly, "주간 단계 시작")
        expect(controller.activeChallenge?.id
               == WeeklyPlan.stageID(weekStart: week, stage: 0), "주간 단계 id")
        let stage = plan.stages[0]
        expect(controller.game.seed == stage.seed, "주간 고정 시드")
        expect(controller.game.options == stage.options, "주간 옵션 적용")
        expect(controller.activeChallengeInfo?.labelKey == "weekly.attempt",
               "주간 배너 라벨")
        expect(controller.activeChallengeInfo?.goals == stage.goals, "주간 배너 목표")
        expect(!controller.showJourney, "주간 시작 시 시트 닫힘")
        expect(controller.activePlayInfo?.mode == .weekly
               && controller.activePlayInfo?.chipTitle == LF("play.now.weekly", 1),
               "칩: 주간 단계 표시")
        controller.openActivePlayHub()
        expect(controller.showJourney && controller.journeyTab == .weekly,
               "칩: 주간 목록 열기")
        controller.resumeActivePlay()
        expect(!controller.showJourney && controller.activeChallenge?.mode == .weekly,
               "칩: 목록 닫고 판으로")
        controller.resumeActivePlay()
        expect(controller.showJourney && controller.journeyTab == .weekly,
               "칩: 판 위에서 주간 목록 열기")
        controller.resumeActivePlay()
        controller.newGame(kind: .klondike)
        controller.startCollectionChallenge(id: "game.klondike#0")
        expect(controller.activePlayInfo?.mode == .collection
               && controller.activePlayInfo?.chipTitle == L("play.now.collection"),
               "칩: 컬렉션 표시")
        controller.resumeActivePlay()
        expect(controller.showCollections, "칩: 컬렉션 목록 열기")
        controller.resumeActivePlay()
        expect(!controller.showCollections, "칩: 컬렉션 목록 닫고 판으로")

        // 하단 `모험` 버튼·⌘J는 컬렉션 진행 중에도 컬렉션 시트가 아니라 모험 화면을 연다.
        controller.openAdventure()
        expect(controller.showJourney && controller.journeyTab == .weekly
               && !controller.showCollections,
               "모험 버튼: 컬렉션 진행 중에도 모험 화면 열기")
        controller.resumeActivePlay()
        expect(!controller.showJourney && !controller.showCollections,
               "모험 버튼: 열린 모험 시트 닫고 판으로")

        // 퍼즐: 클론다이크 고정 판을 이겨 기록·앨범 카드까지 확인
        guard let puzzle = PuzzleCatalog.puzzle(id: "puzzle.klondike#0",
                                                weekStart: controller.currentWeekStart) else {
            expect(false, "퍼즐 조회")
            return
        }
        controller.startPuzzle(id: puzzle.id)
        expect(controller.activeChallenge?.mode == .puzzle, "퍼즐 시작")
        expect(controller.activeChallenge?.id == puzzle.id, "퍼즐 id 유지")
        expect(controller.game.seed == puzzle.seed, "퍼즐 고정 시드")
        expect(controller.activeChallengeInfo?.goals == puzzle.goals, "퍼즐 목표")
        expect(controller.activeChallengeInfo?.labelKey == "puzzle.attempt", "퍼즐 배너 라벨")
        clear(controller.game)
        for (index, suit) in [Suit.clubs, .diamonds, .hearts].enumerated() {
            put(controller.game, .foundation, index, Rank.allCases.map { card($0, suit) })
        }
        put(controller.game, .foundation, 3,
            Rank.allCases.dropLast().map { card($0, .spades) })
        put(controller.game, .tableau, 0, [card(.king, .spades)])
        controller.bump()
        controller.doubleTap(pile: PileID(.tableau, 0), index: 0)
        expect(controller.game.status == .won, "퍼즐 승리 판정")
        expect(controller.puzzleState.result(id: puzzle.id)?.outcome == .won,
               "퍼즐 결과 기록")
        expect(controller.lastChallengeSummary?.mode == .puzzle, "퍼즐 결과 요약")
        expect(controller.lastChallengeSummary?.puzzlePar == puzzle.parMoves,
               "퍼즐 기준 이동 수 요약")
        expect(controller.lastAlbumCard != nil, "승리 시 앨범 카드 획득")
        controller.returnToChallengeList()
        expect(controller.showJourney && controller.journeyTab == .puzzles,
               "퍼즐 결과에서 퍼즐 랩으로 복귀")

        // 여정 별 합계 반영
        var weekly = WeeklyState()
        _ = weekly.record(weekStart: week, stage: 0, result: result(stars: 3))
        controller.restoreProgress(stats: Stats(), daily: DailyState(),
                                   achievements: AchievementState(),
                                   weekly: weekly, album: AlbumState())
        expect(controller.totalStars == weekly.totalStars + controller.albumState.stars,
               "여정 별이 총합에 반영", "\(controller.totalStars)")
        expect(controller.weeklyStars == 1 && controller.albumStars == 0,
               "주간·앨범 별 계산")
        expect(!controller.canClaimSeasonTier(SeasonPlan.tiers[0]),
               "XP 부족 시 시즌 보상 잠김")

        // 이번 달 일일 별로 시즌 XP를 채우고 보상 수령
        var daily = DailyState()
        let monthStart = controller.seasonMonthStart
        for offset in 0..<5 {
            let day = DailyClock.offset(monthStart, by: offset)
            for kind in GameKind.allCases {
                daily.recordDaily(day: day, kind: kind, result: result(stars: 3))
            }
        }
        controller.restoreProgress(stats: Stats(), daily: daily,
                                   achievements: AchievementState())
        expect(controller.currentSeasonXP >= SeasonPlan.tiers[0].xp, "시즌 XP 누적",
               "\(controller.currentSeasonXP)")
        expect(controller.canClaimSeasonTier(SeasonPlan.tiers[0]), "시즌 1단계 수령 가능")
        controller.claimSeasonTier(SeasonPlan.tiers[0])
        expect(controller.isSeasonTierClaimed(SeasonPlan.tiers[0]), "시즌 1단계 수령")
        expect(!controller.canClaimSeasonTier(SeasonPlan.tiers[0]), "같은 단계 재수령 불가")
        expect(controller.seasonBonusStars == SeasonPlan.tiers[0].stars,
               "시즌 보너스 별 반영")
    }

    // MARK: 무한 등반
    private static func checkClimbFlow() {
        // 로테이션·난이도
        expect(ClimbPlan.games.count == 5, "등반: 5게임 로테이션")
        for stage in 0..<5 {
            expect(ClimbPlan.kind(lap: 1, stage: stage) == ClimbPlan.games[stage],
                   "등반: 1랩 \(stage + 1)단계")
        }
        expect(ClimbPlan.kind(lap: 2, stage: 0) == .freeCell, "등반: 랩 상승 로테이션")
        expect(ClimbPlan.lap(forWins: 0) == 1 && ClimbPlan.lap(forWins: 4) == 1
               && ClimbPlan.lap(forWins: 5) == 2, "등반: 5승마다 랩")
        expect(ClimbPlan.options(lap: 3, kind: .klondike).klondikeDraw == 3,
               "등반: 3랩 클론다이크 3장")
        expect(ClimbPlan.options(lap: 2, kind: .spider).spiderSuits == 2,
               "등반: 2랩 스파이더 2무늬")
        expect(ClimbPlan.options(lap: 5, kind: .spider).spiderSuits == 4,
               "등반: 5랩 스파이더 4무늬")

        // 시드·유물 오퍼
        let seed = ClimbPlan.seed(runSeed: 7, lap: 1, stage: 0, attempt: 0)
        expect(seed == ClimbPlan.seed(runSeed: 7, lap: 1, stage: 0, attempt: 0),
               "등반: 같은 조건 같은 시드")
        expect(seed != ClimbPlan.seed(runSeed: 7, lap: 1, stage: 0, attempt: 1),
               "등반: 재시도 시드 분리")
        expect(ClimbPlan.dailySeed(day: "2026-12-05") == ClimbPlan.dailySeed(day: "2026-12-05"),
               "등반: 일일 시드 고정")
        let offer = ClimbPlan.relicOffer(seed: 99)
        expect(offer.count == ClimbPlan.offerCount, "등반: 유물 3개 제안")
        expect(Set(offer).count == offer.count, "등반: 유물 중복 없음")

        // 점수
        expect(ClimbPlan.stageScore(base: 100, seconds: 100, flawless: true,
                                    lives: 3, lap: 1, relics: []) == 230,
               "등반: 단계 점수 계산")
        expect(ClimbPlan.stageScore(base: 100, seconds: 100, flawless: true,
                                    lives: 3, lap: 1, relics: [.crown, .crown]) == 276,
               "등반: 왕관 점수 배수")
        expect(ClimbPlan.stageScore(base: 0, seconds: 400, flawless: false,
                                    lives: 0, lap: 1, relics: [.coin]) == 20,
               "등반: 금화 고정 점수")

        // 승리·패배·유물
        var run = ClimbRun.make(seed: 7)
        run.applyWin(base: 100, seconds: 100)
        expect(run.wins == 1 && run.stage == 1 && run.lap == 1 && run.attempt == 0,
               "등반: 승리 진행")
        expect(run.score == 230, "등반: 승리 점수 누적")
        expect(run.stageUndo == run.undoBudget && run.stageHint == run.hintBudget,
               "등반: 승리 후 예산 회복")

        var losing = ClimbRun.make(seed: 8)
        losing.applyLoss()
        expect(losing.lives == 2 && losing.attempt == 1, "등반: 패배 목숨 감소")
        losing.applyLoss()
        losing.applyLoss()
        expect(!losing.active && losing.lives == 0, "등반: 목숨 0 런 종료")

        var mirrored = ClimbRun.make(seed: 9)
        mirrored.takeRelic(.mirror)
        mirrored.applyLoss()
        expect(mirrored.lives == 3 && mirrored.relics.isEmpty && mirrored.attempt == 1,
               "등반: 거울이 목숨 대신 소모")

        var charming = ClimbRun.make(seed: 10)
        charming.takeRelic(.charm)
        expect(charming.maxLives == 4 && charming.lives == 4, "등반: 부적 목숨 증가")

        var undoRun = ClimbRun.make(seed: 11)
        undoRun.spendUndo()
        expect(undoRun.stageUndo == 1 && undoRun.usedUndo, "등반: 되돌리기 예산")

        var revived = ClimbRun.make(seed: 12)
        revived.markUndoUsed()
        expect(revived.usedUndo && revived.stageUndo == ClimbRun.make(seed: 12).stageUndo,
               "등반: 패배 되살리기는 예산 없이 무결점만 무효")

        var record = ClimbRecord()
        record.absorb(run)
        expect(record.bestScore == run.score && record.bestWins == 1
               && record.totalRuns == 1, "등반: 기록 반영")

        // 컨트롤러 시작·일시정지·재개·포기
        let controller = GameController()
        controller.startClimb(daily: false)
        expect(controller.isClimbing, "등반: 자유 등반 시작")
        expect(controller.climbRun?.kind == .klondike, "등반: 첫 단계 클론다이크")
        controller.pauseClimb()
        expect(!controller.isClimbing && controller.climbRun?.paused == true,
               "등반: 일시정지")
        expect(controller.activePlayInfo?.mode == .climb
               && controller.activePlayInfo?.paused == true,
               "칩: 일시정지 등반 표시")

        // 일시정지한 등반 판은 예산 우회를 막고, 일반 게임은 막지 않는다.
        controller.tapStock()
        expect(!controller.canUndo, "등반: 일시정지한 등반 판은 실행 취소 불가")
        let climbUndo = controller.climbRun?.stageUndo ?? -1
        controller.newGame(kind: .spider)
        controller.tapStock()
        expect(controller.canUndo, "일반 게임: 등반 일시정지 중에도 실행 취소 가능")
        controller.undo()
        expect(controller.climbRun?.stageUndo == climbUndo && !controller.isClimbing,
               "일반 게임: 실행 취소가 등반 예산을 쓰지 않음")
        expect(controller.climbRun?.paused == true, "등반: 일반 게임 전환 후에도 일시정지 유지")

        controller.resumeActivePlay()
        expect(controller.isClimbing && !controller.showJourney, "칩: 일시정지 등반 재개")
        controller.openJourney(.weekly)
        controller.resumeActivePlay()
        expect(controller.isClimbing && !controller.showJourney,
               "칩: 진행 중 등반은 시트만 닫기")
        controller.startClimb(daily: true)
        expect(controller.climbRun?.daily == controller.today, "등반: 일일 등반 날짜")
        controller.abandonClimb()
        expect(controller.climbRun == nil, "등반: 포기")
        controller.resumeActivePlay()
        expect(controller.showJourney && controller.journeyTab == .weekly,
               "칩: 진행 없으면 모험 열기")
    }

    private static func checkChallengePersistence() {
        let game = GameFactory.make(kind: .freeCell, seed: 5)
        let saved = SavedGame(snapshot: game.snapshot(), elapsed: 12,
                              challenge: nil, usedUndo: nil, usedHint: nil)
        if let data = try? JSONEncoder().encode(saved),
           let raw = try? JSONSerialization.jsonObject(with: data),
           var object = raw as? [String: Any] {
            object.removeValue(forKey: "challenge")
            object.removeValue(forKey: "usedUndo")
            object.removeValue(forKey: "usedHint")
            if let legacy = try? JSONSerialization.data(withJSONObject: object),
               let decoded = try? JSONDecoder().decode(SavedGame.self, from: legacy) {
                expect(decoded.challenge == nil && decoded.usedUndo == nil && decoded.usedHint == nil,
                       "이전 save.json 호환")
                expect(decoded.elapsed == 12 && decoded.snapshot.kind == .freeCell,
                       "이전 save.json 값 유지")
            } else {
                expect(false, "이전 save.json 디코딩")
            }
        } else {
            expect(false, "save.json 준비")
        }

        let dailyJSON = #"{"daily":{"2026-01-01|klondike":{"outcome":"won","score":900,"time":120,"moves":40,"met":[true,true,false]}}}"#
        if let data = dailyJSON.data(using: .utf8),
           let state = try? JSONDecoder().decode(DailyState.self, from: data) {
            expect(state.dailyResult(day: "2026-01-01", kind: .klondike)?.stars == 2,
                   "daily.json 읽기")
            expect(state.events.isEmpty, "events 키 없음 허용")
        } else {
            expect(false, "daily.json 디코딩")
        }
        expect((try? JSONDecoder().decode(DailyState.self, from: Data("{}".utf8))) != nil,
               "빈 daily.json 허용")
        expect((try? JSONDecoder().decode(AchievementState.self,
                                          from: Data(#"{"cleanWins":4}"#.utf8)))?.cleanWins == 4,
               "achievements.json 읽기")
        expect((try? JSONDecoder().decode(AchievementState.self,
                                          from: Data("{}".utf8)))?.cleanWins == 0,
               "빈 achievements.json 허용")

        let controller = GameController()
        // 앞선 검사가 이번 달 날짜를 채우므로, 창의 첫날(두 달 전 1일)을 쓴다.
        let day = controller.dailyWindowStart
        controller.startDaily(kind: .spider, day: day)
        controller.saveNow()
        let restored = GameController()
        expect(restored.activeChallenge?.mode == .daily &&
               restored.activeChallenge?.id == day &&
               restored.activeChallenge?.gameKind == .spider,
               "진행 중 도전 복원", restored.activeChallenge?.id ?? "nil")
        expect(restored.activeChallenge?.ranked == true, "순위전 상태 복원")
        restored.newGame(kind: .klondike)
    }

    // MARK: v0.4.7 카드 그림(모서리 인덱스·스페이드·클럽 이음매)

    private static func checkCardArt() {
        // 1) 무늬는 **한 번에 채우는** 경로여야 한다. 머리·줄기를 따로 채우면
        //    실제 창(타일 래스터화)에서 경계에 밝은 틈이 생겨 "핍 둘레 둥근 테두리"처럼 보였다.
        //    v0.7.3까지는 불리언 합집합으로 하위 경로를 1개로 만들었지만, 합집합은
        //    배율에 따라 미세한 구멍을 남겼다. 지금은 도형을 넉넉히 겹쳐 넣은 **다중 하위 경로**를
        //    한 번에 채우고, 아래 배율별 래스터화 검사로 구멍 0·한 덩어리를 확인한다.
        for (suit, name) in [(Suit.spades, "스페이드"), (.clubs, "클럽")] {
            guard let path = SuitArt.paths[suit] else {
                expect(false, "\(name) 경로 생성")
                continue
            }
            var moves = 0
            path.cgPath.applyWithBlock { element in
                if element.pointee.type == .moveToPoint { moves += 1 }
            }
            expect(moves >= 1 && !path.isEmpty, "\(name) 경로 생성", "하위 경로 \(moves)개")

            // 1b) 실제 크기(인덱스 9px, 핍 10·14·20px)에서도 머리와 줄기 사이가
            //     벌어지지 않고 한 덩어리로 채워져야 한다.
            for size in [CGFloat(9), 10, 14, 20] {
                let renderer = ImageRenderer(content: SuitProbe(suit: suit, size: size, scale: 8))
                guard let image = renderer.cgImage, let px = grayPixels(image) else {
                    expect(false, "\(name) \(Int(size))px 렌더")
                    continue
                }
                let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                expect(blobs.count == 1, "\(name) \(Int(size))px 한 덩어리",
                       "덩어리 \(blobs.count)개")
            }
        }

        // 실제 창처럼 논리 크기는 그대로 두고 화면 배율만 바꿔 래스터화한다.
        // 배율이 1이 아닌 화면(확대/축소 표시)에서 핍 가운데 흰 홈이 생기던 문제를 잡는다.
        for suit in [Suit.clubs, .spades] {
            for size in [CGFloat(9), 10, 14, 16, 20, 22, 28, 40] {
                for device in [CGFloat(1), 1.5, 2, 2.25, 2.5, 2.6, 3] {
                    let renderer = ImageRenderer(content: SuitProbe(suit: suit, size: size, scale: 1))
                    renderer.scale = device
                    guard let image = renderer.cgImage, let px = grayPixels(image) else {
                        expect(false, "\(suit.rawValue) \(Int(size))px \(device)x 렌더")
                        continue
                    }
                    let holes = enclosedWhite(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                    let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                    if holes > 0, let spot = enclosedWhitePoint(px) {
                        // 실패 원인을 바로 찾을 수 있게 첫 구멍 좌표를 남긴다.
                        print("PROBEHOLE \(suit.rawValue) \(size)px \(device)x -> \(spot.0),\(spot.1) of \(image.width)x\(image.height)")
                    }
                    expect(holes == 0 && blobs.count == 1,
                           "\(suit.rawValue) \(Int(size))px \(device)x 한 덩어리·구멍 없음",
                           "구멍 \(holes)개 · 덩어리 \(blobs.count)개")
                }
            }
        }

        // 2) 모서리 인덱스 무늬와 가장 가까운 핍이 한 덩어리로 붙지 않아야 한다.
        //    예전 12pt·(12,28) 배치는 4·7·8의 첫 핍과 겹쳐 "핍 옆 둥근 혹"이 생겼고,
        //    22pt 핍·26pt 여백 시절에는 4·5·6·9의 첫 핍이 인덱스에 바짝 붙었다.
        let scale: CGFloat = 4
        let cornerPixelRanks: [(Rank, String)] = [
            (.four, "4"), (.five, "5"), (.six, "6"), (.seven, "7"),
            (.eight, "8"), (.nine, "9"), (.ten, "10"),
        ]
        for (rank, name) in cornerPixelRanks {
            let renderer = ImageRenderer(content: CardFaceProbe(rank: rank, suit: .spades, scale: scale))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "\(name)♠ 카드 렌더")
                continue
            }
            // ImageRenderer는 화면 배율(2x)로 그리므로, 디자인 좌표 → 픽셀 배율을 이미지에서 구한다.
            let u = CGFloat(image.width) / Metrics.cardW
            func unit(_ value: CGFloat) -> Int { Int((value * u).rounded()) }
            let tl = darkBlobs(px, x0: 0, y0: unit(21), x1: unit(36), y1: unit(30))
            expect(tl.count == 2, "\(name)♠ 왼쪽 위 인덱스·핍 분리",
                   "덩어리 \(tl.count)개 \(tl)")
            let br = darkBlobs(px, x0: unit(52), y0: unit(80), x1: unit(80), y1: unit(90))
            expect(br.count == 2, "\(name)♠ 오른쪽 아래 인덱스·핍 분리",
                   "덩어리 \(br.count)개 \(br)")
        }

        // 2b) 모든 랭크·무늬에서 코너 인덱스(랭크 라벨 실제 폭 + 작은 무늬 bbox)와
        //     모든 핍 bbox 사이에 최소 3pt 여백이 있어야 한다.
        //     `10`은 두 자리 숫자 폭이 넓고, 4·5·6은 첫 핍이 커서 인덱스와 겹치기 쉬웠다.
        let cardRectForPips = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)
        func rectGap(_ a: CGRect, _ b: CGRect) -> CGFloat {
            let dx = max(a.minX - b.maxX, b.minX - a.maxX, 0)
            let dy = max(a.minY - b.maxY, b.minY - a.maxY, 0)
            return (dx * dx + dy * dy).squareRoot()
        }
        for value in 1...10 {
            guard let rank = Rank(rawValue: value) else { continue }
            let layout = pipLayout(rank: rank, in: cardRectForPips)
            let rankBox = CardCornerIndex.rankRect(rank, in: cardRectForPips)
            let suitBox = CardCornerIndex.suitRect(in: cardRectForPips)
            let corners = [rankBox, suitBox,
                           CardCornerIndex.mirrored(rankBox, in: cardRectForPips),
                           CardCornerIndex.mirrored(suitBox, in: cardRectForPips)]
            let half = layout.size / 2
            var minGap = CGFloat.greatestFiniteMagnitude
            for center in layout.centers {
                let pip = CGRect(x: center.x - half, y: center.y - half,
                                 width: layout.size, height: layout.size)
                for corner in corners { minGap = min(minGap, rectGap(pip, corner)) }
            }
            expect(minGap >= CardCornerIndex.minClearance - 0.001,
                   "\(rank.label) 코너 인덱스·핍 여백",
                   String(format: "최소 %.2fpt", minGap))
        }

        // 2c) 겹친 열에서 보이는 상단 스트립(28pt) 안에 코너 인덱스가 온전히 들어와야
        //     한다. 랭크 글리프 하단과 작은 무늬 하단(27.8pt)이 모두 28pt 이하여야 한다.
        for value in 1...13 {
            guard let rank = Rank(rawValue: value) else { continue }
            let rankBox = CardCornerIndex.rankRect(rank, in: cardRectForPips)
            let suitBox = CardCornerIndex.suitRect(in: cardRectForPips)
            let ok = !rankBox.isEmpty && !suitBox.isEmpty &&
                rankBox.minX >= -0.001 && rankBox.maxX <= Metrics.cardW + 0.001 &&
                rankBox.maxY <= CardCornerIndex.stackedStrip + 0.001 &&
                suitBox.maxY <= CardCornerIndex.stackedStrip + 0.001
            expect(ok, "\(rank.label) 코너 인덱스 28pt 스트립 안",
                   String(format: "랭크 %.2f..%.2f · 무늬 maxY %.2f",
                          rankBox.minY, rankBox.maxY, suitBox.maxY))
        }

        // 2d) 앞면 기하(글리프 Path·핍·코트 아트)는 52장 모두 한 번만 만들고 캐시에서 재사용한다.
        for rank in Rank.allCases {
            for suit in Suit.allCases {
                _ = CardFaceGeometryCache.geometry(rank: rank, suit: suit)
            }
        }
        let cachedCount = CardFaceGeometryCache.cachedGeometryCount()
        expect(cachedCount == 52, "앞면 기하 52장 캐시", "\(cachedCount)장")
        for rank in Rank.allCases {
            for suit in Suit.allCases {
                _ = CardFaceGeometryCache.geometry(rank: rank, suit: suit)
            }
        }
        expect(CardFaceGeometryCache.cachedGeometryCount() == cachedCount,
               "앞면 기하 캐시 재사용", "\(CardFaceGeometryCache.cachedGeometryCount())장")

        // 3) 핍끼리 겹치지 않아야 한다. 9·10은 예전 배치(30pt 간격·16pt 핍)에서
        //    가운데 열이 양쪽 열과 6px 겹쳐 한 덩어리로 보였다.
        let rect = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)
        for value in 1...10 {
            guard let rank = Rank(rawValue: value) else { continue }
            let layout = pipLayout(rank: rank, in: rect)
            guard layout.centers.count > 1 else { continue }
            var closest = CGFloat.greatestFiniteMagnitude
            for i in layout.centers.indices {
                for j in layout.centers.indices where j > i {
                    let dx = layout.centers[i].x - layout.centers[j].x
                    let dy = layout.centers[i].y - layout.centers[j].y
                    closest = min(closest, (dx * dx + dy * dy).squareRoot())
                }
            }
            // 중심 거리만 보면 7·8의 대각 배치(14, 15)가 20pt 핍에서 통과해 버린다.
            // 실제 겹침은 두 핍의 가로·세로 간격이 모두 핍 크기보다 작을 때 생긴다.
            var overlapping = false
            for i in layout.centers.indices {
                for j in layout.centers.indices where j > i {
                    let dx = abs(layout.centers[i].x - layout.centers[j].x)
                    let dy = abs(layout.centers[i].y - layout.centers[j].y)
                    if dx < layout.size && dy < layout.size { overlapping = true }
                }
            }
            expect(!overlapping, "\(value) 핍끼리 겹치지 않음",
                   "가장 가까운 중심 \(Int(closest))px · 핍 \(Int(layout.size))px")
        }

        // 4) 다이아몬드는 원이 아니라 마름모로 보여야 한다.
        //    예전에는 4점 smoothClosedPath(제어점이 꼭짓점)라 거의 원(면적비 ≈0.78)으로
        //    그려져, 모든 ♦ 카드의 핍·모서리 무늬가 "동그라미"로 보였다.
        for size in [CGFloat(9), 14, 22, 28] {
            let renderer = ImageRenderer(content: SuitProbe(suit: .diamonds, size: size, scale: 8))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "다이아몬드 \(Int(size))px 렌더")
                continue
            }
            let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
            expect(blobs.count == 1, "다이아몬드 \(Int(size))px 한 덩어리",
                   "덩어리 \(blobs.count)개")
            guard let blob = blobs.first else { continue }
            let box = CGFloat((blob.maxX - blob.minX + 1) * (blob.maxY - blob.minY + 1))
            let ratio = CGFloat(blob.count) / box
            // 원은 0.785, 마름모는 0.5. 곡선을 조금 넣어도 0.6을 넘으면 원에 가깝다.
            expect(ratio < 0.60, "다이아몬드 \(Int(size))px 마름모 모양",
                   String(format: "면적비 %.3f", ratio))
        }

        // 5) 하트는 위 가장자리 가운데가 파여야 한다. 예전처럼 곡선이 뭉개져
        //    "동그란 덩어리"로 보이면 이 검사가 실패한다.
        for size in [CGFloat(9), 14, 20] {
            let renderer = ImageRenderer(content: SuitProbe(suit: .hearts, size: size, scale: 8))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "하트 \(Int(size))px 렌더")
                continue
            }
            let blobs = darkBlobs(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
            expect(blobs.count == 1, "하트 \(Int(size))px 한 덩어리", "덩어리 \(blobs.count)개")
            guard let blob = blobs.first else { continue }
            let h = blob.maxY - blob.minY + 1, w = blob.maxX - blob.minX + 1
            let y = blob.minY + Int(Double(h) * 0.16)
            let cx = (blob.minX + blob.maxX) / 2
            let center = px.data[y * px.w + cx]
            let left = px.data[y * px.w + blob.minX + Int(Double(w) * 0.22)]
            let right = px.data[y * px.w + blob.minX + Int(Double(w) * 0.78)]
            expect(center > 200 && left < 100 && right < 100,
                   "하트 \(Int(size))px 위 가운데 파임",
                   "가운데 \(center) · 좌 \(left) · 우 \(right)")
        }

        // 6) 핍 안쪽에 닫힌 흰 구멍(링)이 없어야 한다. 머리·줄기 합집합이
        //    구멍 난 경로가 되면 작은 크기에서 "핍 가운데 둥근 테두리"로 보였다.
        for suit in Suit.allCases {
            let suitName = ["s": "스페이드", "h": "하트", "c": "클럽", "d": "다이아몬드"][suit.rawValue] ?? suit.rawValue
            for size in [CGFloat(9), 14, 20] {
                let renderer = ImageRenderer(content: SuitProbe(suit: suit, size: size, scale: 8))
                guard let image = renderer.cgImage, let px = grayPixels(image) else {
                    expect(false, "\(suitName) \(Int(size))px 렌더")
                    continue
                }
                let holes = enclosedWhite(px, x0: 0, y0: 0, x1: image.width, y1: image.height)
                expect(holes == 0, "\(suitName) \(Int(size))px 닫힌 구멍 없음",
                       "구멍 \(holes)개")
            }
        }

        // 7) 4♦ 실제 카드: 핍의 **아래-안쪽 변 밖**에 잉크가 남으면 안 된다.
        //    실제 창에서 상단 두 핍의 안쪽(카드 중심 쪽) 아래 모서리에 세로 막대가
        //    붙었다. 여분 잉크는 핍 bbox를 0.5pt 넘어 x·y 37.5까지 차 있었고,
        //    위는 꼭짓점에서 45° 쐐기로 벌어졌다. 핍별 fill을 한 Path로 합친 뒤에도
        //    같은 형태가 나오지 않는지, 마름모 아래-오른쪽 변에서 1.2pt 이상 떨어진
        //    어두운 픽셀을 직접 센다. 배율에는 실제 창 경로(보드 1.375 × 2x)를 넣는다.
        let four = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)
        let fourLayout = pipLayout(rank: .four, in: four)
        for device in [CGFloat(1), 1.375, 2, 2.75] {
            let renderer = ImageRenderer(content: CardFaceProbe(rank: .four, suit: .diamonds, scale: 1))
            renderer.scale = device
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "4♦ 카드 \(device)x 렌더")
                continue
            }
            let u = CGFloat(image.width) / Metrics.cardW
            let half = fourLayout.size / 2
            var stray = 0
            for center in fourLayout.centers where center.y < Metrics.cardH / 2 {
                let y0 = Int(((center.y + 2) * u).rounded())
                let y1 = Int(((center.y + half + 1) * u).rounded())
                for y in y0...max(y0, y1) where y >= 0 && y < px.h {
                    // 아래-오른쪽 변: x = cx + half - (y - cy). 변에서 1.2pt 밖만 본다.
                    let edge = center.x + half - (CGFloat(y) / u - center.y)
                    let x0 = max(0, Int(((edge + 1.2) * u).rounded()))
                    let x1 = min(px.w, Int(((center.x + half + 2) * u).rounded()))
                    guard x0 < x1 else { continue }
                    for x in x0..<x1 where px.data[y * px.w + x] < 100 {
                        stray += 1
                    }
                }
            }
            expect(stray == 0, "4♦ \(device)x 핍 아래-안쪽 잉크 없음", "잉여 픽셀 \(stray)개")
        }

        // 8) 카드 앞면 스타일 3종 — 클래식·레터프레스 세로(A)·가로(B).
        for rank in Rank.allCases {
            for suit in Suit.allCases {
                _ = ClassicCardFaceGeometryCache.geometry(rank: rank, suit: suit)
            }
        }
        let classicCount = ClassicCardFaceGeometryCache.cachedGeometryCount()
        expect(classicCount == 52, "클래식 앞면 기하 52장 캐시", "\(classicCount)장")
        for rank in [Rank.ace, .four, .king] {
            for suit in Suit.allCases {
                _ = ClassicCardFaceGeometryCache.geometry(rank: rank, suit: suit)
            }
        }
        expect(ClassicCardFaceGeometryCache.cachedGeometryCount() == classicCount,
               "클래식 앞면 기하 캐시 재사용", "\(ClassicCardFaceGeometryCache.cachedGeometryCount())장")

        for value in 1...10 {
            guard let rank = Rank(rawValue: value) else { continue }
            let layout = classicPipLayout(rank: rank, in: cardRectForPips)
            let rankBox = ClassicCardCornerIndex.rankRect(rank, in: cardRectForPips)
            let suitBox = ClassicCardCornerIndex.suitRect(in: cardRectForPips)
            let corners = [rankBox, suitBox,
                           ClassicCardCornerIndex.mirrored(rankBox, in: cardRectForPips),
                           ClassicCardCornerIndex.mirrored(suitBox, in: cardRectForPips)]
            let half = layout.size / 2
            var minGap = CGFloat.greatestFiniteMagnitude
            for center in layout.centers {
                let pip = CGRect(x: center.x - half, y: center.y - half,
                                 width: layout.size, height: layout.size)
                for corner in corners { minGap = min(minGap, rectGap(pip, corner)) }
            }
            expect(minGap >= ClassicCardCornerIndex.minClearance - 0.001,
                   "클래식 \(rank.label) 코너 인덱스·핍 여백",
                   String(format: "최소 %.2fpt", minGap))
        }

        // 레터프레스 가로(B) 인덱스 — 랭크 폭에 따라 무늬 위치가 달라진다.
        for value in 1...10 {
            guard let rank = Rank(rawValue: value) else { continue }
            let layout = pipLayout(rank: rank, in: cardRectForPips, horizontal: true)
            let rankBox = CardCornerIndexWide.rankRect(rank, in: cardRectForPips)
            let suitBox = CardCornerIndexWide.suitRect(rank, in: cardRectForPips)
            let corners = [rankBox, suitBox,
                           CardCornerIndexWide.mirrored(rankBox, in: cardRectForPips),
                           CardCornerIndexWide.mirrored(suitBox, in: cardRectForPips)]
            let half = layout.size / 2
            var minGap = CGFloat.greatestFiniteMagnitude
            for center in layout.centers {
                let pip = CGRect(x: center.x - half, y: center.y - half,
                                 width: layout.size, height: layout.size)
                for corner in corners { minGap = min(minGap, rectGap(pip, corner)) }
            }
            expect(minGap >= CardCornerIndexWide.minClearance - 0.001,
                   "가로 \(rank.label) 코너 인덱스·핍 여백",
                   String(format: "최소 %.2fpt", minGap))
        }
        for value in 1...13 {
            guard let rank = Rank(rawValue: value) else { continue }
            let rankBox = CardCornerIndexWide.rankRect(rank, in: cardRectForPips)
            let suitBox = CardCornerIndexWide.suitRect(rank, in: cardRectForPips)
            let ok = !rankBox.isEmpty && !suitBox.isEmpty &&
                rankBox.minX >= -0.001 && suitBox.maxX <= Metrics.cardW + 0.001 &&
                rankBox.maxY <= CardCornerIndex.stackedStrip + 0.001 &&
                suitBox.maxY <= CardCornerIndex.stackedStrip + 0.001
            expect(ok, "가로 \(rank.label) 코너 인덱스 28pt 스트립 안",
                   String(format: "랭크 %.2f..%.2f · 무늬 %.2f..%.2f (x≤%.2f)",
                          rankBox.minY, rankBox.maxY, suitBox.minY, suitBox.maxY, suitBox.maxX))
        }

        // 세 스타일 모두 실제로 그려지며 결과가 서로 달라야 한다(스타일 분기 회귀 방지).
        var styleSums: [CardFaceStyle: Int] = [:]
        for style in CardFaceStyle.allCases {
            let renderer = ImageRenderer(content: CardFaceProbe(rank: .king, suit: .hearts,
                                                                scale: 1, style: style))
            guard let image = renderer.cgImage, let px = grayPixels(image) else {
                expect(false, "\(style.rawValue) K♥ 렌더")
                continue
            }
            let ink = px.data.reduce(0) { $0 + Int($1) }
            styleSums[style] = ink
            expect(ink > 0 && ink < px.w * px.h * 255, "\(style.rawValue) K♥ 잉크 있음", "합 \(ink)")
        }
        if styleSums.count == CardFaceStyle.allCases.count {
            let values = CardFaceStyle.allCases.compactMap { styleSums[$0] }
            expect(Set(values).count == values.count, "앞면 스타일 3종 렌더 구분", "\(values)")
        }
    }

    /// 앞면을 미리 구운 비트맵으로 그리는 경로를 확인한다.
    ///
    /// 실제 창에서 Canvas가 벡터 앞면 경로를 타일 단위로 래스터화하다가 5♠ 가운데 핍의
    /// 윗머리가 위로 솟은 막대와 마름모로 바뀌었다. 이제 보드·드래그·애니메이션·미리보기
    /// 모두 스타일·카드별 `CGImage` 한 장만 그리고, 비트맵은 한 번만 구워 재사용한다.
    private static func checkResetAllData() {
        guard let dir = GameController.dataDirectoryOverride else {
            expect(false, "초기화 검사 폴더 준비")
            return
        }
        let dataFiles = ["settings.json", "stats.json", "save.json", "daily.json",
                         "achievements.json", "collections.json", "weekly.json",
                         "season.json", "album.json", "puzzles.json", "climb.json"]
        let controller = GameController()
        controller.settings.table = "violet"
        controller.settings.face = CardFaceStyle.letterpress.rawValue
        controller.settings.klondikeDraw = 3
        controller.settings.soundEnabled = false
        controller.settings.autoMoveEnabled = false
        var stats = Stats()
        stats.recordWin(.klondike, options: GameOptions(klondikeDraw: 3, spiderSuits: 1),
                        score: 500, time: 60)
        var daily = DailyState()
        daily.recordDaily(day: "2026-05-01", kind: .klondike, result: result(stars: 2))
        var collections = CollectionState()
        collections.record(challengeID: "game.klondike#0", result: result(stars: 3))
        controller.restoreProgress(stats: stats, daily: daily, collections: collections,
                                   achievements: AchievementState())
        controller.startCollectionChallenge(id: "game.spider#2")
        controller.tapStock()
        controller.showSettings = true
        controller.showWin = true
        controller.saveNow()
        let beforeContent = ContentBook.shared.snapshot()
        let beforeChallengeSeed = CollectionCatalog.challenge(id: "game.spider#2")?.challenge.seed
        let corrupt = dir.appendingPathComponent("save.json.corrupt-0001")
        try? Data("{}".utf8).write(to: corrupt)
        let existingBefore = Set((try! FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil)).map(\.lastPathComponent))
        expect(existingBefore.contains("settings.json") && existingBefore.contains("stats.json")
               && existingBefore.contains("save.json") && existingBefore.contains("content.json"),
               "초기화 전 데이터 파일 존재", "\(existingBefore.count)개")

        controller.resetAllData()

        let existingAfter = Set(((try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil)) ?? []).map(\.lastPathComponent))
        expect(dataFiles.allSatisfy { !existingAfter.contains($0) },
               "초기화 후 기록 JSON 모두 삭제", "\(existingAfter.sorted())")
        expect(existingAfter.allSatisfy { !$0.contains(".corrupt-") },
               "초기화 후 손상 백업도 삭제", "\(existingAfter.sorted())")
        expect(existingAfter.contains("content.json"),
               "초기화 직후 새 콘텐츠 저장", "\(existingAfter.sorted())")
        let afterContent = ContentBook.shared.snapshot()
        expect(afterContent != beforeContent && !afterContent.isEmpty,
               "초기화 후 콘텐츠 시드 전부 새로 생성")
        expect(afterContent.keys.contains("daily|\(controller.today)|klondike")
               && afterContent.keys.contains("event|\(controller.today)")
               && afterContent.keys.contains("weekly|\(controller.currentWeekStart)")
               && afterContent.keys.contains("album-order")
               && afterContent.keys.contains("climb|daily|\(controller.today)"),
               "초기화 직후 오늘·이번 주 콘텐츠 키 생성")
        if let data = try? Data(contentsOf: dir.appendingPathComponent("content.json")),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk == afterContent, "content.json에 새 시드 기록")
        } else {
            expect(false, "content.json 읽기")
        }
        let afterChallengeSeed = CollectionCatalog.challenge(id: "game.spider#2")?.challenge.seed
        expect(afterChallengeSeed != nil && afterChallengeSeed != beforeChallengeSeed,
               "초기화 후 컬렉션 시드도 새 랜덤")
        expect(controller.settings == AppSettings(), "초기화 후 설정 기본값")
        expect(controller.settings.soundEnabled && controller.settings.autoMoveEnabled,
               "초기화 후 소리·자동 이동 기본값")
        expect(controller.stats.games.isEmpty && controller.totalStars == 0,
               "초기화 후 전적·별 0")
        expect(controller.dailyState.daily.isEmpty, "초기화 후 일일 도전 기록 없음")
        expect(controller.activeChallenge == nil, "초기화 후 도전 연결 해제")
        expect(controller.kind == .klondike && controller.game.status == .playing
               && controller.game.moves == 0,
               "초기화 후 새 클론다이크 판")
        expect(!controller.showSettings && !controller.showWin && !controller.showLost,
               "초기화 후 열린 시트·결과 패널 닫힘")

        // 처음 설치처럼: 종료 저장(saveNow)은 새 판의 save.json만 쓰고 설정·전적 파일은 다시 만들지 않는다.
        controller.saveNow()
        let existingAfterSave = Set(((try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil)) ?? []).map(\.lastPathComponent))
        expect(existingAfterSave == ["content.json", "save.json"],
               "초기화 직후 저장은 콘텐츠·새 판만 기록",
               "\(existingAfterSave.sorted())")
        let relaunched = GameController()
        expect(relaunched.settings == AppSettings() && relaunched.stats.games.isEmpty
               && relaunched.kind == .klondike && relaunched.game.moves == 0
               && relaunched.activeChallenge == nil,
               "초기화 후 재실행도 처음 상태")
        expect(ContentBook.shared.snapshot() == afterContent,
               "초기화 후 재실행해도 새 콘텐츠 유지")
    }

    /// 랜덤 콘텐츠 원장: 재실행(파일 재로드) 불변, 초기화 시 변경, 손상 격리.
    private static func checkContentBook() {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()
            + "ms-solitaire-content-\(UUID().uuidString)", isDirectory: true)
        let dirA = root.appendingPathComponent("a", isDirectory: true)
        let dirB = root.appendingPathComponent("b", isDirectory: true)
        let dirC = root.appendingPathComponent("c", isDirectory: true)
        for dir in [dirA, dirB, dirC] {
            try? FileManager.default.createDirectory(at: dir,
                                                     withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }

        let book = ContentBook.shared
        let urlA = dirA.appendingPathComponent("content.json")
        let urlB = dirB.appendingPathComponent("content.json")
        let urlC = dirC.appendingPathComponent("content.json")

        let genBefore = book.generation
        expect(book.bind(to: urlA) == nil, "콘텐츠 원장 빈 폴더 연결")
        expect(book.generation == genBefore + 1 && book.seedCount == 0,
               "콘텐츠 원장 빈 상태로 시작")

        let day = "2026-07-01"
        let week = WeekClock.start(day: day)
        let daily = DailyChallenge.make(day: day, kind: .klondike)
        let event = DailyEvent.make(day: day)
        let treasure = TreasureHunt.make(day: day, kind: .klondike, options: .standard)
        let mission = MissionPlan.make(day: day)
        let twist = DailyTwist.make(day: day)
        let albums = AlbumCatalog.order.map(\.id)
        let collections = CollectionCatalog.all.flatMap(\.challenges).map(\.seed)
        let weekly = WeeklyPlan.make(weekStart: week)
        let puzzles = PuzzleCatalog.all(weekStart: week).map(\.seed)
        let climb = ClimbPlan.dailySeed(day: day)
        let snapshot = book.snapshot()

        expect(snapshot.keys.contains("daily|\(day)|klondike")
               && snapshot.keys.contains("event|\(day)")
               && snapshot.keys.contains("treasure|\(day)|klondike|all")
               && snapshot.keys.contains("mission|\(day)")
               && snapshot.keys.contains("twist|\(day)")
               && snapshot.keys.contains("album-order")
               && snapshot.keys.contains("collection|game.klondike#0")
               && snapshot.keys.contains("mix|mixed.classic")
               && snapshot.keys.contains("weekly|\(week)")
               && snapshot.keys.contains("puzzle|\(week)|klondike|0")
               && snapshot.keys.contains("climb|daily|\(day)"),
               "콘텐츠 키가 모두 원장에 기록")
        expect(book.bind(to: urlA) == nil && book.snapshot() == snapshot,
               "같은 폴더 재연결은 메모리 원장 유지")
        if let data = try? Data(contentsOf: urlA),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk == snapshot, "content.json 자동 저장")
        } else {
            expect(false, "content.json 읽기")
        }

        // 다른 폴더로 갔다가 다시 열면 디스크의 content.json을 읽어 같은 판이 된다.
        expect(book.bind(to: urlB) == nil && book.seedCount == 0,
               "다른 폴더는 빈 원장")
        expect(book.bind(to: urlA) == nil && book.snapshot() == snapshot,
               "재실행: content.json에서 같은 시드 복원")
        expect(DailyChallenge.make(day: day, kind: .klondike).seed == daily.seed
               && DailyEvent.make(day: day).seed == event.seed
               && TreasureHunt.make(day: day, kind: .klondike, options: .standard) == treasure
               && MissionPlan.make(day: day) == mission
               && DailyTwist.make(day: day) == twist
               && AlbumCatalog.order.map(\.id) == albums
               && CollectionCatalog.all.flatMap(\.challenges).map(\.seed) == collections
               && WeeklyPlan.make(weekStart: week) == weekly
               && PuzzleCatalog.all(weekStart: week).map(\.seed) == puzzles
               && ClimbPlan.dailySeed(day: day) == climb,
               "재실행 후 모든 콘텐츠 불변")

        // 손상된 content.json은 덮어쓰지 않고 백업으로 옮긴 뒤 빈 원장으로 시작한다.
        try? Data("not json".utf8).write(to: urlC)
        let note = book.bind(to: urlC)
        expect(note?.contains("quarantine") == true && book.seedCount == 0,
               "손상 content.json 격리", note ?? "nil")
        let namesC = Set(((try? FileManager.default.contentsOfDirectory(
            at: dirC, includingPropertiesForKeys: nil)) ?? []).map(\.lastPathComponent))
        expect(!namesC.contains("content.json")
               && namesC.contains { $0.hasPrefix("content.json.corrupt-") },
               "손상 content.json 원본 보존", "\(namesC.sorted())")

        // reset()은 메모리만 비우지 않고 빈 원장을 디스크에 즉시 반영한다.
        expect(book.bind(to: urlA) == nil && book.snapshot() == snapshot,
               "reset 검사용 원장 다시 열기")
        book.reset()
        expect(book.seedCount == 0 && !book.isDirty, "reset 후 원장 비움")
        if let data = try? Data(contentsOf: urlA),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk.isEmpty, "reset 즉시 content.json에 빈 원장 기록")
        } else {
            expect(false, "reset 후 content.json 읽기")
        }
        let afterReset = DailyChallenge.make(day: day, kind: .klondike)
        expect(afterReset.seed != daily.seed && book.seedCount > 0,
               "reset 뒤 콘텐츠는 새 랜덤 시드")
        if let data = try? Data(contentsOf: urlA),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk == book.snapshot(), "reset 뒤 새 콘텐츠 저장")
        } else {
            expect(false, "reset 뒤 재생성 content.json 읽기")
        }

        // transaction이 중간에 던져도 만든 키는 유지·flush되고, 다음 접근에서 이어 만든다.
        final class IntentionalError: Error {}
        do {
            try book.transaction {
                _ = book.seed("retry|first")
                throw IntentionalError()
            }
            expect(false, "transaction 오류 전파")
        } catch is IntentionalError {
            expect(book.existingSeed("retry|first") != nil,
                   "transaction 중단 뒤에도 생성 키 유지")
        } catch {
            expect(false, "transaction 오류 종류", "\(error)")
        }
        let retrySeed = book.seed("retry|second")
        expect(book.existingSeed("retry|second") == retrySeed,
               "중단된 transaction 뒤 다음 키 정상 생성")
        if let data = try? Data(contentsOf: urlA),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk == book.snapshot(), "중단 뒤 flush된 원장 일치")
        } else {
            expect(false, "중단 뒤 content.json 읽기")
        }

        // 중첩 transaction은 바깥이 끝날 때 한 번만 저장한다.
        // 중단된 prewarm에서 만들지 못한 키는 자리 표시 없이 남아 다음 접근에서 새로 만든다.
        var nestedValue: UInt64 = 0
        book.transaction {
            book.transaction {
                nestedValue = book.seed("prewarm|nested")
            }
            expect(book.existingSeed("prewarm|nested") == nestedValue,
                   "중첩 transaction 안에서 만든 키 유지")
        }
        expect(book.existingSeed("prewarm|missing") == nil,
               "중단된 prewarm의 미생성 키는 비어 있음")
        let resumed = book.seed("prewarm|missing")
        expect(resumed != 0 && book.existingSeed("prewarm|missing") == resumed,
               "중단된 prewarm 뒤 다음 접근에서 키 재선점")
        if let data = try? Data(contentsOf: urlA),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk["prewarm|nested"] == nestedValue
                   && disk["prewarm|missing"] == resumed,
                   "중첩 transaction·재선점 키 저장")
        } else {
            expect(false, "중첩 transaction 뒤 content.json 읽기")
        }

        // 쓰기 실패 시 dirty를 유지해 다음 flush가 같은 원장을 다시 저장한다.
        let blocker = dirA.appendingPathComponent("not-a-directory")
        try? Data("x".utf8).write(to: blocker)
        let badURL = blocker.appendingPathComponent("content.json")
        expect(book.bind(to: badURL) == nil, "쓰기 실패 검사용 경로 연결")
        _ = book.seed("fail|key")
        expect(book.isDirty, "쓰기 실패 시 dirty 유지")
        expect(book.flush(to: urlA), "다음 flush에서 저장 재시도")
        expect(!book.isDirty, "재시도 성공 시 dirty 해제")
        if let data = try? Data(contentsOf: urlA),
           let disk = try? JSONDecoder().decode([String: UInt64].self, from: data) {
            expect(disk["fail|key"] != nil && disk == book.snapshot(),
                   "재시도 flush가 실패했던 키까지 저장")
        } else {
            expect(false, "재시도 flush 뒤 content.json 읽기")
        }

        // 혼합 컬렉션의 회전 시작점은 6게임 전체에서 고르게 뽑힌다(초기화를 반복하면 모든 게임이 선두에 온다).
        expect(book.bind(to: urlA) == nil, "컬렉션 분포 검사용 경로 연결")
        var firstKinds = Set<GameKind>()
        for _ in 0..<60 {
            book.reset()
            if let first = CollectionCatalog.collection(id: "mixed.classic")?.challenges.first {
                firstKinds.insert(first.kind)
            }
        }
        expect(firstKinds.count == GameKind.allCases.count,
               "혼합 컬렉션 선두 게임 6종 모두 등장", "\(firstKinds.map(\.rawValue).sorted())")
    }

    private static func pathPoints(_ path: Path) -> [CGPoint] {
        var points: [CGPoint] = []
        path.cgPath.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint, .addLineToPoint:
                points.append(e.points[0])
            default:
                break
            }
        }
        return points
    }

    private static func subpathCount(_ path: Path) -> Int {
        var count = 0
        path.cgPath.applyWithBlock { element in
            if element.pointee.type == .moveToPoint { count += 1 }
        }
        return count
    }

    private static func polygonArea(_ points: [CGPoint]) -> CGFloat {
        guard points.count >= 3 else { return 0 }
        var sum: CGFloat = 0
        for i in points.indices {
            let a = points[i], b = points[(i + 1) % points.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }

    private static func rectGap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let dx = max(b.minX - a.maxX, a.minX - b.maxX, 0)
        let dy = max(b.minY - a.maxY, a.minY - b.maxY, 0)
        return hypot(dx, dy)
    }

    private static func sRGBComponents(_ color: Color)
        -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return (c.redComponent, c.greenComponent, c.blueComponent)
    }

    private static func relativeLuminance(_ color: Color) -> CGFloat? {
        guard let c = sRGBComponents(color) else { return nil }
        func linear(_ v: CGFloat) -> CGFloat {
            v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    private static func contrastRatio(_ a: Color, _ b: Color) -> CGFloat? {
        guard let la = relativeLuminance(a), let lb = relativeLuminance(b) else { return nil }
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func atelierSuitRaster(_ suit: Suit, size: CGFloat = 160)
        -> (w: Int, h: Int, data: [UInt8])? {
        let renderer = ImageRenderer(content: AtelierSuitProbe(suit: suit, size: size))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        return grayPixels(image)
    }

    /// 카드 디자인 v3 Atelier의 조형·치수·클리어런스·대비·미리보기 검사.
    private static func checkAtelierCardArt() {
        let standard = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)

        // 1) 무늬 조형: 하트 첨점·다이아 면적비·스페이드/클럽 한 덩어리·구멍 0.
        if let heart = AtelierSuitArt.unitPaths[.hearts] {
            let box = heart.cgPath.boundingBoxOfPath
            let points = pathPoints(heart)
            let tip = points.max { $0.y < $1.y }
            expect(abs(box.maxY - 0.50) < 0.001, "아틀리에 하트 첨점 y≈+0.50",
                   String(format: "%.3f", box.maxY))
            expect(tip.map { abs($0.x) < 0.001 && abs($0.y - 0.50) < 0.001 } ?? false,
                   "아틀리에 하트 첨점 뾰족함",
                   tip.map { String(format: "(%.3f, %.3f)", $0.x, $0.y) } ?? "nil")
            expect(subpathCount(heart) == 1, "아틀리에 하트 단일 닫힌 경로",
                   "하위 경로 \(subpathCount(heart))개")
        } else {
            expect(false, "아틀리에 하트 경로")
        }
        if let diamond = AtelierSuitArt.unitPaths[.diamonds] {
            let area = polygonArea(pathPoints(diamond))
            expect(area >= 0.48 && area <= 0.56, "아틀리에 다이아 면적비 0.48~0.56",
                   String(format: "%.3f", area))
        } else {
            expect(false, "아틀리에 다이아 경로")
        }
        expect(AtelierSuitArt.spadeStemHalfBottom * 2 <= 0.18 + 0.0001,
               "아틀리에 스페이드 줄기 최대 폭 ≤0.18",
               String(format: "%.3f", AtelierSuitArt.spadeStemHalfBottom * 2))
        expect(abs(AtelierSuitArt.clubCircleRadius - 0.21) < 0.0001,
               "아틀리에 클럽 원 반지름 0.21")
        for suit in [Suit.hearts, .spades, .clubs, .diamonds] {
            guard let px = atelierSuitRaster(suit) else {
                expect(false, "아틀리에 \(suit) 무늬 래스터화")
                continue
            }
            let blobs = darkBlobs(px, x0: 0, y0: 0, x1: px.w, y1: px.h)
            expect(blobs.count == 1, "아틀리에 \(suit) 무늬 한 덩어리",
                   "덩어리 \(blobs.count)개")
            let holes = enclosedWhite(px, x0: 0, y0: 0, x1: px.w, y1: px.h)
            expect(holes == 0, "아틀리에 \(suit) 무늬 닫힌 구멍 0", "구멍 \(holes)픽셀")
        }

        // 2) 랭크 글리프(New York 및 Georgia 폴백) 경로·경계.
        for rank in Rank.allCases {
            let glyph = AtelierCornerIndex.glyph(rank)
            expect(!glyph.path.isEmpty && glyph.bounds.width > 2 && glyph.bounds.height > 3,
                   "아틀리에 \(rank.label) 인덱스 글리프 경로",
                   String(format: "%.2fx%.2f", glyph.bounds.width, glyph.bounds.height))
            expect(standard.contains(glyph.bounds), "아틀리에 \(rank.label) 글리프 카드 안",
                   "\(glyph.bounds)")
        }
        if let georgia = NSFont(name: "Georgia-Bold", size: AtelierCornerIndex.fontSize) {
            for rank in Rank.allCases {
                let fallback = AtelierCornerIndex.makeGlyph(rank, font: georgia)
                expect(!fallback.path.isEmpty, "아틀리에 \(rank.label) Georgia 폴백 글리프")
            }
        } else {
            expect(false, "Georgia-Bold 폴백 폰트")
        }
        expect(AtelierCornerIndex.fontSize == 13.5 &&
               AtelierCornerIndex.suitSize == 8.5 &&
               AtelierCornerIndex.suitCenter == CGPoint(x: 9.5, y: 23.5),
               "아틀리에 인덱스 치수 13.5pt·무늬 8.5pt·중심 (9.5, 23.5)")

        // 3) 핍 수·크기·클리어런스·카드 경계.
        let expectedSizes: [Int: CGFloat] = [1: 30, 2: 22, 3: 22, 4: 17, 5: 17, 6: 17,
                                             7: 13, 8: 13, 9: 12, 10: 12]
        for rank in Rank.allCases {
            let layout = AtelierPipLayout.layout(rank, in: standard)
            let expectedCount = rank.rawValue <= 10 ? rank.rawValue : 0
            expect(layout.centers.count == expectedCount,
                   "아틀리에 \(rank.label) 핍 수", "\(layout.centers.count)개")
            if let expectedSize = expectedSizes[rank.rawValue] {
                expect(layout.size == expectedSize, "아틀리에 \(rank.label) 핍 크기",
                       "\(layout.size)pt")
            }
            if layout.centers.isEmpty { continue }
            let boxes = layout.centers.map {
                CGRect(x: $0.x - layout.size / 2, y: $0.y - layout.size / 2,
                       width: layout.size, height: layout.size)
            }
            expect(boxes.allSatisfy { standard.contains($0) },
                   "아틀리에 \(rank.label) 핍 카드 안")

            var minPipGap = CGFloat.greatestFiniteMagnitude
            for i in boxes.indices {
                for j in boxes.indices where j > i {
                    minPipGap = min(minPipGap, rectGap(boxes[i], boxes[j]))
                }
            }
            expect(boxes.count == 1 || minPipGap >= 3 - 0.001,
                   "아틀리에 \(rank.label) 핍 간격 ≥3pt",
                   String(format: "%.2fpt", minPipGap))

            let rankRect = AtelierCornerIndex.rankRect(rank, in: standard)
            let suitRect = AtelierCornerIndex.suitRect(in: standard)
            let indexBoxes = [rankRect, suitRect,
                              AtelierCornerIndex.mirrored(rankRect, in: standard),
                              AtelierCornerIndex.mirrored(suitRect, in: standard)]
            var minIndexGap = CGFloat.greatestFiniteMagnitude
            for box in boxes {
                for indexBox in indexBoxes {
                    minIndexGap = min(minIndexGap, rectGap(box, indexBox))
                }
            }
            expect(minIndexGap >= 3 - 0.001, "아틀리에 \(rank.label) 인덱스-핍 간격 ≥3pt",
                   String(format: "%.2fpt", minIndexGap))
        }

        // 4) 코트 패널·아트·인덱스 간격.
        let panel = AtelierCornerIndex.courtPanel
        let inner = AtelierCornerIndex.courtInnerPanel
        expect(standard.contains(panel) && panel.contains(inner),
               "아틀리에 코트 패널 카드 안")
        for rank in [Rank.king, .queen, .jack] {
            let courtOps = AtelierCourtArt.ops(rank: rank, suit: .hearts)
            expect(!courtOps.isEmpty && courtOps.allSatisfy { !$0.path.isEmpty },
                   "아틀리에 \(rank.label) 코트 아트 경로", "\(courtOps.count)개")
            let rankBox = AtelierCornerIndex.rankRect(rank, in: standard)
            let suitBox = AtelierCornerIndex.suitRect(in: standard)
            let boxes = [rankBox, suitBox,
                         AtelierCornerIndex.mirrored(rankBox, in: standard),
                         AtelierCornerIndex.mirrored(suitBox, in: standard)]
            let minGap = boxes.map { rectGap($0, panel) }.min() ?? 0
            expect(minGap >= 1.5 - 0.001, "아틀리에 \(rank.label) 인덱스-코트 패널 간격 ≥1.5pt",
                   String(format: "%.2fpt", minGap))
        }

        // 5) 대비: 종이-잉크/레드, 선택-종이/흰색/dark 탁자, 힌트-종이/흰색, 종이-8개 탁자.
        func contrastCheck(_ name: String, _ a: Color, _ b: Color, _ minimum: CGFloat) {
            guard let ratio = contrastRatio(a, b) else {
                expect(false, "\(name) 대비 계산")
                return
            }
            expect(ratio >= minimum, name, String(format: "%.2f:1", ratio))
        }
        contrastCheck("아틀리에 종이-잉크 대비 ≥15:1", Palette.atelierPaper,
                      Palette.atelierInk, 15)
        contrastCheck("아틀리에 종이-레드 대비 ≥4.5:1", Palette.atelierPaper,
                      Palette.atelierRed, 4.5)
        contrastCheck("선택-종이 대비 ≥3:1", Palette.select, Palette.atelierPaper, 3)
        contrastCheck("선택-흰색 대비 ≥3:1", Palette.select, .white, 3)
        if let dark = tableThemes["dark"] {
            contrastCheck("선택-dark 탁자 대비 ≥3:1", Palette.select, dark.top, 3)
        }
        contrastCheck("힌트-종이 대비 ≥4.5:1", Palette.hint, Palette.atelierPaper, 4.5)
        contrastCheck("힌트-흰색 대비 ≥4.5:1", Palette.hint, .white, 4.5)
        for key in tableKeys {
            guard let theme = tableThemes[key] else {
                expect(false, "탁자 테마 \(key)")
                continue
            }
            contrastCheck("아틀리에 종이-\(key) 탁자 대비 ≥3:1", Palette.atelierPaper,
                          theme.top, 3)
        }

        // 6) 모양 미리보기가 Atelier에서 렌더된다.
        let renderer = ImageRenderer(content: AppearancePreview(
            table: "green", back: "lattice",
            face: CardFaceStyle.atelier.rawValue).frame(width: 280, height: 180))
        renderer.scale = 1
        expect(renderer.cgImage != nil, "아틀리에 모양 미리보기 렌더")
    }

    private static func checkCardFaceBitmap() {
        let card = Card(id: 0, suit: .spades, rank: .five)
        let size = Metrics.cardSize
        let pixelW = Int((size.width * CardFaceImage.rasterScale).rounded())
        let pixelH = Int((size.height * CardFaceImage.rasterScale).rounded())
        for style in CardFaceStyle.allCases {
            guard let image = CardFaceImage.image(style: style, card: card) else {
                expect(false, "\(style.rawValue) 5♠ 앞면 비트맵")
                continue
            }
            expect(image.width == pixelW && image.height == pixelH,
                   "\(style.rawValue) 5♠ 앞면 비트맵 3x 크기", "\(image.width)x\(image.height)")
            let again = CardFaceImage.image(style: style, card: card)
            expect(again === image, "\(style.rawValue) 5♠ 앞면 비트맵 캐시 재사용")
            expect(CardFaceImage.cached(style: style, card: card) === image,
                   "\(style.rawValue) 5♠ 앞면 비트맵 캐시 조회")

            // 5♠ 가운데 핍: 정상 스페이드는 핍 상자 안에서 한 덩어리다.
            // 깨졌던 모양(위로 솟은 두 막대 + 가운데 마름모)은 상자 안에서 여러 조각으로 갈라진다.
            if (style == .letterpress || style == .atelier), let px = grayPixels(image) {
                let rect = CGRect(origin: .zero, size: size)
                let layout: (centers: [CGPoint], size: CGFloat)
                if style == .atelier {
                    let atelier = AtelierPipLayout.layout(.five, in: rect)
                    layout = (atelier.centers, atelier.size)
                } else {
                    layout = pipLayout(rank: .five, in: rect)
                }
                let center = layout.centers.min {
                    abs($0.x - rect.midX) + abs($0.y - rect.midY)
                        < abs($1.x - rect.midX) + abs($1.y - rect.midY)
                }
                guard layout.centers.count == 5, let center else {
                    expect(false, "5♠ 가운데 핍 찾기")
                    continue
                }
                let u = CGFloat(px.w) / size.width
                let half = layout.size / 2
                let x0 = max(0, Int(((center.x - half - 0.5) * u).rounded()))
                let x1 = min(px.w, Int(((center.x + half + 0.5) * u).rounded()))
                let y0 = max(0, Int(((center.y - half - 0.5) * u).rounded()))
                let y1 = min(px.h, Int(((center.y + half + 0.5) * u).rounded()))
                let blobs = darkBlobs(px, x0: x0, y0: y0, x1: x1, y1: y1)
                expect(blobs.count == 1, "5♠ 가운데 핍 한 덩어리",
                       "\(style.rawValue) 덩어리 \(blobs.count)개")
                // 핍 위쪽(코너 인덱스 스트립 아래)에서 중심 열 양옆의 위 핍 틈새에는 잉크가 없어야 한다.
                let stripBottom = Int(((CardCornerIndex.stackedStrip + 1) * u).rounded())
                if y0 > stripBottom {
                    let gapX0 = max(0, Int((center.x - 1.5) * u))
                    let gapX1 = min(px.w, Int((center.x + 1.5) * u))
                    var above = 0
                    for y in stripBottom..<y0 {
                        for x in gapX0..<gapX1 where px.data[y * px.w + x] < 100 { above += 1 }
                    }
                    expect(above == 0, "5♠ 가운데 핍 위 여분 잉크 없음",
                           "\(style.rawValue) 잉여 픽셀 \(above)개")
                }
            }
        }

        // Atelier 52장 + 보물 변형 비트맵과 캐시 경로.
        CardFaceImage.clearCache()
        var atelierBaked = 0
        for suit in [Suit.spades, .hearts, .clubs, .diamonds] {
            for rank in Rank.allCases {
                let each = Card(id: rank.rawValue * 4 + suit.rawValue,
                                suit: suit, rank: rank)
                guard let image = CardFaceImage.image(style: .atelier, card: each) else {
                    expect(false, "아틀리에 \(rank.label) \(suit) 비트맵")
                    continue
                }
                if image.width == pixelW && image.height == pixelH {
                    atelierBaked += 1
                }
            }
        }
        expect(atelierBaked == 52, "아틀리에 52장 비트맵 240×336", "\(atelierBaked)장")
        expect(CardFaceImage.cachedCount() == 52, "아틀리에 52장 캐시 수",
               "\(CardFaceImage.cachedCount())장")
        let atelierCard = Card(id: 1, suit: .hearts, rank: .ace)
        let atelierPlain = CardFaceImage.image(style: .atelier, card: atelierCard)
        let atelierAgain = CardFaceImage.image(style: .atelier, card: atelierCard)
        expect(atelierPlain != nil && atelierPlain === atelierAgain,
               "아틀리에 52장 캐시 히트")
        let atelierTreasure = CardFaceImage.image(style: .atelier, card: atelierCard,
                                                  treasure: true)
        expect(atelierPlain != nil && atelierTreasure != nil &&
               atelierPlain !== atelierTreasure, "아틀리에 보물 표시 비트맵 분리 키")

        // 실제 그리기 경로가 Atelier 비트맵을 캐시에 올린다(프레임마다 벡터를 그리지 않는다).
        CardFaceImage.clearCache()
        let atelierProbe = ImageRenderer(content: CardFaceProbe(rank: .queen, suit: .hearts,
                                                                scale: 1, style: .atelier))
        atelierProbe.scale = 1
        expect(atelierProbe.cgImage != nil, "아틀리에 drawCardFace 렌더")
        expect(CardFaceImage.cached(style: .atelier,
                                    card: Card(id: 0, suit: .hearts, rank: .queen)) != nil,
               "drawCardFace가 아틀리에 비트맵 경로를 쓴다")

        // 보물 표시는 같은 카드라도 다른 비트맵으로 굽는다.
        let plain = CardFaceImage.image(style: .letterpress, card: card)
        let treasure = CardFaceImage.image(style: .letterpress, card: card, treasure: true)
        expect(plain != nil && treasure != nil && plain !== treasure,
               "보물 표시 앞면 비트맵 분리 키")

        // 실제 그리기 경로(`drawCardFace`)가 캐시에 앞면 비트맵을 올리고 그대로 그리는지 확인한다.
        CardFaceImage.clearCache()
        let renderer = ImageRenderer(content: CardFaceProbe(rank: .five, suit: .spades, scale: 1))
        guard let rendered = renderer.cgImage, let px = grayPixels(rendered) else {
            expect(false, "5♠ 앞면 비트맵 그리기 렌더")
            return
        }
        expect(CardFaceImage.cached(style: .letterpress, card: card) != nil,
               "drawCardFace가 앞면 비트맵 경로를 쓴다")
        let blobs = darkBlobs(px, x0: 0, y0: px.h / 6, x1: px.w, y1: px.h * 5 / 6)
        expect(blobs.count >= 5, "5♠ 비트맵 핍 그리기", "덩어리 \(blobs.count)개")
    }

    /// 뒷면을 미리 구운 비트맵으로 그리는 경로를 확인한다.
    ///
    /// 실제 창에서 Canvas 벡터 뒷면의 타일 캐시가 앞면 카드 위로 늦게 합성되어
    /// 검은 마름모가 반복해서 나타났다. 이제 보드는 이미지 한 장만 그리고,
    /// 이미지는 테마·픽셀 크기별로 한 번만 굽는다.
    private static func checkCardBackBitmap() {
        let size = Metrics.cardSize
        for key in backKeys {
            guard let theme = backThemes[key] else {
                expect(false, "뒷면 테마 \(key)")
                continue
            }
            guard let image = CardBackImage.image(style: key, theme: theme, size: size,
                                                  displayScale: 2) else {
                expect(false, "\(key) 뒷면 비트맵")
                continue
            }
            expect(image.width == Int(size.width * 2) && image.height == Int(size.height * 2),
                   "\(key) 뒷면 비트맵 2x 크기", "\(image.width)x\(image.height)")
            let again = CardBackImage.image(style: key, theme: theme, size: size,
                                            displayScale: 2)
            expect(again === image, "\(key) 뒷면 비트맵 캐시 재사용")
            if let px = grayPixels(image) {
                // v2 메달리온은 테마에 따라 가운데가 밝은색(hilite)일 수 있다.
                // 투명(흰색 255)만 아니면 채워진 것이다.
                let center = px.data[(px.h / 2) * px.w + px.w / 2]
                let corner = px.data[0]
                expect(center < 240, "\(key) 뒷면 가운데 채움", "밝기 \(center)")
                expect(corner > 240, "\(key) 뒷면 모서리 투명", "밝기 \(corner)")
            }
        }

        // 화면 배율이 다르면 다른 크기로 굽는다(2x 이미지를 3x에 늘려 쓰지 않는다).
        if let theme = backThemes["lattice"] {
            let two = CardBackImage.image(style: "lattice", theme: theme, size: size,
                                          displayScale: 2)
            let three = CardBackImage.image(style: "lattice", theme: theme, size: size,
                                            displayScale: 3)
            expect(two !== three, "화면 배율별 뒷면 비트맵 분리")
            expect(three?.width == Int(size.width * 3), "3x 뒷면 비트맵 크기",
                   "\(three?.width ?? 0)x\(three?.height ?? 0)")
        }

        // 8개 탁자 × 8개 뒷면: 모든 조합이 렌더되고 팔레트 대비가 충분한지 본다.
        for table in tableKeys {
            for back in backKeys {
                let renderer = ImageRenderer(content: BackTileProbe(table: table, back: back))
                renderer.scale = 1
                expect(renderer.cgImage != nil, "뒷면 \(back) × \(table) 렌더")
            }
        }
        for key in backKeys {
            guard let theme = backThemes[key] else { continue }
            if let ratio = contrastRatio(theme.hilite, theme.deep) {
                expect(ratio >= 4.5, "뒷면 \(key) 강조-바탕 대비 ≥4.5:1",
                       String(format: "%.2f:1", ratio))
            } else {
                expect(false, "뒷면 \(key) 대비 계산")
            }
            if let ratio = contrastRatio(theme.hilite, theme.mid) {
                expect(ratio >= 4.5, "뒷면 \(key) 강조-중간 대비 ≥4.5:1",
                       String(format: "%.2f:1", ratio))
            } else {
                expect(false, "뒷면 \(key) 중간 대비 계산")
            }
        }

        // 실제 그리기 경로(`drawCardBack(image:)`)로 카드 크기에 그려 본다.
        if let theme = backThemes["lattice"],
           let image = CardBackImage.image(style: "lattice", theme: theme, size: size,
                                           displayScale: 2) {
            let renderer = ImageRenderer(content: BackBitmapProbe(image: image))
            renderer.scale = 2
            if let rendered = renderer.cgImage, let px = grayPixels(rendered) {
                let center = px.data[(px.h / 2) * px.w + px.w / 2]
                let corner = px.data[0]
                expect(center < 240, "뒷면 비트맵 그리기 가운데 채움", "밝기 \(center)")
                expect(corner > 240, "뒷면 비트맵 그리기 모서리 투명", "밝기 \(corner)")
            } else {
                expect(false, "뒷면 비트맵 그리기 렌더")
            }
        }
    }

    /// `drawCardBack(image:)` 경로만 그리는 표본.
    struct BackBitmapProbe: View {
        let image: CGImage

        var body: some View {
            Canvas { context, size in
                var ctx = context
                drawCardBack(&ctx, rect: CGRect(origin: .zero, size: size),
                             style: "lattice", theme: backThemes["lattice"]!, image: image)
            }
            .frame(width: Metrics.cardW, height: Metrics.cardH)
        }
    }

    /// 바깥과 이어지지 않은 흰 픽셀 하나의 좌표(진단용).
    private static func enclosedWhitePoint(_ px: (w: Int, h: Int, data: [UInt8])) -> (Int, Int)? {
        let w = px.w, h = px.h
        func light(_ x: Int, _ y: Int) -> Bool { px.data[y * w + x] > 200 }
        var seen = [Bool](repeating: false, count: w * h)
        var stack: [(Int, Int)] = []
        for x in 0..<w {
            for y in [0, h - 1] where light(x, y) && !seen[y * w + x] {
                seen[y * w + x] = true; stack.append((x, y))
            }
        }
        for y in 0..<h {
            for x in [0, w - 1] where light(x, y) && !seen[y * w + x] {
                seen[y * w + x] = true; stack.append((x, y))
            }
        }
        while let (cx, cy) = stack.popLast() {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = cx + dx, ny = cy + dy
                guard nx >= 0, nx < w, ny >= 0, ny < h else { continue }
                let i = ny * w + nx
                if !seen[i] && light(nx, ny) { seen[i] = true; stack.append((nx, ny)) }
            }
        }
        for y in 0..<h {
            for x in 0..<w where light(x, y) && !seen[y * w + x] {
                return (x, y)
            }
        }
        return nil
    }

    /// 영역 안에서 바깥과 이어지지 않은 흰 픽셀(구멍)의 수.
    private static func enclosedWhite(_ px: (w: Int, h: Int, data: [UInt8]),
                                      x0: Int, y0: Int, x1: Int, y1: Int) -> Int {
        let w = px.w
        let width = max(0, x1 - x0), height = max(0, y1 - y0)
        guard width > 0, height > 0 else { return 0 }
        func light(_ x: Int, _ y: Int) -> Bool {
            guard x >= x0, x < x1, y >= y0, y < y1 else { return false }
            return px.data[y * w + x] > 200
        }
        var seen = [Bool](repeating: false, count: width * height)
        var stack: [(Int, Int)] = []
        for x in 0..<width {
            if light(x0 + x, y0) && !seen[x] { seen[x] = true; stack.append((x, 0)) }
            let last = (height - 1) * width + x
            if light(x0 + x, y1 - 1) && !seen[last] {
                seen[last] = true; stack.append((x, height - 1))
            }
        }
        for y in 0..<height {
            if light(x0, y0 + y) && !seen[y * width] {
                seen[y * width] = true; stack.append((0, y))
            }
            let last = y * width + width - 1
            if light(x1 - 1, y0 + y) && !seen[last] {
                seen[last] = true; stack.append((width - 1, y))
            }
        }
        while let (cx, cy) = stack.popLast() {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = cx + dx, ny = cy + dy
                guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                let index = ny * width + nx
                if !seen[index] && light(x0 + nx, y0 + ny) {
                    seen[index] = true
                    stack.append((nx, ny))
                }
            }
        }
        var holes = 0
        for y in 0..<height {
            for x in 0..<width where !seen[y * width + x] && light(x0 + x, y0 + y) {
                holes += 1
            }
        }
        return holes
    }

    private static func checkRender() {
        let controller = GameController()

        func render<V: View>(_ view: V, _ name: String,
                             minWidth: Int = 700, minHeight: Int = 600) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = renderer.cgImage
            expect(image != nil, "\(name) 렌더")
            if let image {
                expect(image.width >= minWidth && image.height >= minHeight,
                       "\(name) 렌더 크기", "\(image.width)×\(image.height)")
            }
        }

        for kind in GameKind.allCases {
            controller.newGame(kind: kind)
            render(RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH),
                   "\(kind.rawValue) 화면", minWidth: 1000, minHeight: 700)
        }

        controller.settings.language = .ko
        render(DailyView(controller: controller), "오늘의 도전 화면")
        render(StarClubView(controller: controller), "별 클럽 화면", minWidth: 760)
        render(CollectionsView(controller: controller), "컬렉션 화면", minWidth: 880)
        if let collection = CollectionCatalog.collection(id: "game.klondike") {
            render(CollectionDetailView(controller: controller,
                                        collection: collection,
                                        onBack: {}, onClose: {})
                    .frame(width: 920, height: 720),
                   "컬렉션 상세 화면", minWidth: 880)
        }

        controller.newGame(kind: .klondike)
        for (table, back) in [("wine", "chevron"), ("ocean", "stars"), ("plum", "waves")] {
            controller.settings.table = table
            controller.settings.back = back
            render(RootView(controller: controller)
                    .frame(width: Metrics.windowW, height: Metrics.windowH),
                   "\(table) 테마 화면", minWidth: 1000, minHeight: 700)
        }
        controller.settings.table = "green"
        controller.settings.back = "lattice"
        controller.settings.language = .en
    }
}
