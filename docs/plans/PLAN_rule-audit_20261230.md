# PLAN — 게임 규칙 버그 전체 점검·리팩터링 (2026-12-30)

## 변경 1줄
실행 취소·다시 실행으로 누적 이동 수가 줄어 이동 제한 목표를 우회하던 버그를 고치고, 같은 계열의 이동 집계·목표 판정·저장 복원·등반 무결점 우회 지점을 게임 엔진·컨트롤러·목표 판정 전반에서 막는다.

## 영향 3줄
- 참조: `Sources/MSolitaireKit/GameCore.swift`(스냅숏·이동 등록), `Sources/MSolitaire/GameController.swift`(undo/redo·저장·평가·등반), `Challenges.swift`·`Journey.swift`·`Collections.swift`(목표 판정·결과), `Climb.swift`(무결점).
- 정본: 이동 수는 실행 취소로 되돌아가지 않는 누적값 `GameSnapshot.movesMade`(스토크 넘기기·자동 이동·자동 클리어 포함)를 목표·기록·HUD·퍼즐 기준 이동 수에 쓰고, 등반 패배 되살리기는 예산 없이 무결점만 무효화한다.
- 예외·가드: 실행 취소/다시 실행으로 판 상태(`moves`·`score`·`lastMove` 등)는 기존대로 복원하되 `movesMade`만 보존한다. 예전 `save.json`(`movesMade` 없음)은 `moves`로 호환하며, 손상 스냅숏은 `GameSnapshotValidator`가 거른다.
