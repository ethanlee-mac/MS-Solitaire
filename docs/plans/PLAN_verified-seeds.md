# PLAN — 모든 게임 검증 시드 적용 + 데이터 초기화

- **변경 1줄**: 일일 도전·오늘의 이벤트·무한 등반·자유 플레이까지 모든 배분을 솔버로 승리가 검증된 시드 풀에서 뽑도록 통일하고, 유콘 퍼즐 시드도 검증 표에 넣은 뒤 기존 데이터를 초기화해 새 규칙으로 다시 만든다.
- **영향 3줄**
  - 참조 지점: `Sources/MSolitaireKit/VerifiedSeeds.swift`(신규 시드 풀), `Challenges.swift`(`DailyChallenge.make`·`DailyEvent.make`), `Climb.swift`(`ClimbRun.seed`), `GameController.swift`(`randomSeed` 호출·`currentSeed(for:)`), `Journey.swift`(유콘 퍼즐 검증 시드), `CollectionAudit.swift`(감사 CLI), `SelfTest.swift`·`Tests/MSolitaireKitTests/CoreTests.swift`.
  - 규칙·수치 정본: `docs/DESIGN.md` §6·§9 (검증된 시드), `AGENTS.local.md` §4 (규칙 변경 시 `swift test`·`--selftest`·해당 감사 추가), `rules/hard.md` (데이터 삭제는 사용자 명시 승인 — 이번 요청으로 승인됨).
  - 예외 조항: 없음. 컬렉션 120개·주간·퍼즐 5게임은 기존 검증 시드 유지, 유콘 퍼즐·일일·이벤트·등반·자유 플레이를 새 검증 풀에 편입.
- **[DONE]** 검증 시드 풀 9변형(klondike1 24·klondike3 18·freeCell 24·spider1 20·spider2 20·spider4 11·pyramid 24·triPeaks 24·yukon 24) 생성, 모든 모드 시드 선택 경로 교체, 유콘 퍼즐 검증 풀 편입, `--audit-verified` 감사 CLI, `swift test` 45/45·`--selftest` 1039/1039.
- **[DONE]** `--audit-verified` 189/189 solved, 사용자 데이터 초기화(`~/Library/Application Support/MS-Solitaire` 삭제), `./build.sh package`(v0.9.1(40), ~/Applications/MS-Solitaire.app), 설치본 `--selftest` 1039/1039 통과, `swift test` 45/45.
