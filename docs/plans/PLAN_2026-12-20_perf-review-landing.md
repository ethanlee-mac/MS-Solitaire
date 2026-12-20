# PLAN — 성능·버그 리팩터링 + PR 머지 + 랜딩 페이지

- 변경 1줄: 체감 지연을 실측(`--bench`·렌더/저장 경로)으로 좁혀 성능·버그 위주로 고치고, 변경분을 PR로 올려 머지한 뒤, 실제 플레이 스크린샷을 쓰는 랜딩 페이지를 추가한다.
- 영향 3줄:
  - 참조: `Sources/MSolitaire/GameController.swift`(상태 갱신·저장), `JourneyView.swift`(퍼즐 탭), `BoardLayout.swift`·`Theme.swift`(렌더), `build.sh bench`, `shots/`, `docs/`.
  - 정본: 성능 예산은 `AGENTS.local.md` §3(60fps·다시 그리기 60ms 이하·메모리 300MB 이하), 검증은 `./build.sh test`·`bench`·`--audit-puzzles`/`--audit-goals`.
  - 예외: 앱 실행·화면 판정은 사용자 몫. 스크린샷은 Parallels Desktop 환경에서 촬영(가능 여부 확인 후 진행). 앱 스토어 배포 없음 — 랜딩은 GitHub Releases/직접 설치 링크만.
- `[NEXT]` ① bench 기준선 측정 → ② 느려진 경로 프로파일·수정 → ③ 테스트/감사 → ④ 브랜치·커밋·PR·머지 → ⑤ 랜딩 페이지 + Parallels 스크린샷.
