# PLAN — 스파이더 더블클릭 자동 이동 개선 (2026-12-31)

## 변경 1줄
스파이더 더블클릭 자동 이동이 단일 카드만 옮기던 제한과 0.4초 고정 더블클릭 판정을 고치고, 이동 가능한 같은 무늬 시퀀스 전체와 진전 있는 빈 열 이동을 지원한다.

## 영향 3줄
- 참조: `Sources/MSolitaireKit/Spider.swift`(`autoMoveTarget`), `Sources/MSolitaire/BoardView.swift`(더블클릭 판정), `Sources/MSolitaire/GameController.swift`(`doubleTap` 경로), `SelfTest.swift`·`CoreTests.swift`(회귀 검사).
- 정본: 더블클릭 간격은 `NSEvent.doubleClickInterval`(macOS 시스템 설정)을 따르고, 스파이더는 `movableRun`이 허용하는 단일 카드·같은 무늬 시퀀스 전체를 같은 무늬 윗랭크 → 다른 무늬 윗랭크 → 남는 카드가 있을 때 빈 열 순으로 자동 이동한다.
- 예외·가드: 열을 통째로 빈 열로 옮겨 빈 열만 자리바꾸는 수는 자동 이동에서 제외한다(힌트의 `i == 0 && isEmpty(dest)`와 동일). 기존 실행 취소·이동 수·자동 이동 설정 동작은 유지한다.
