# PLAN — 전면 리팩터링 (2026-12-26)

- **변경 1줄**: 문서·전체 소스를 대조해 불일치를 맞추고, 버그·성능·안정성 순으로 위험도 높은 항목을 묶어 리팩터링한다.
- **영향 3줄**
  - 참조 지점: `Sources/MSolitaireKit/*`(게임 규칙·시드·해법), `Sources/MSolitaire/*`(UI·`GameController`·저장·렌더·`SelfTest`), `docs/DESIGN.md`·`README*.md`·`docs/TODO.md`·`docs/CHANGELOG.md`.
  - 규칙·수치 정본: `AGENTS.local.md` §4(규칙은 Kit, 저장은 `GameController` 경유 JSON atomic, UI 문구는 `Resources/{en,ko}.lproj/Localizable.strings`), `docs/DESIGN.md` 토큰·치수, `docs/plans/PLAN_refactor_20261226.md`.
  - 예외·가드: 규칙(게임 판정) 변경은 `swift test`·`--selftest` 동반, UI/UX 변경은 수정안 확인 후 편집(버그·명백한 정합 제외), 앱 스토어 배포 금지, 설치본은 사용자 확인 후 `~/Applications`만 덮어쓰기.
- **지원 언어/i18n**: `en`(기본)+`ko`, `Sources/MSolitaire/Resources/en.lproj/Localizable.strings`·`ko.lproj/Localizable.strings` 키 1:1 유지.
- **[DONE]** ① 문서 동기화 · ② Kit/저장 버그·timeout undo 회귀(`swift test` 55/55, `--selftest` 1071/1071) ·
  ③ 성능 1차(카드 Path 캐시·프레임 반복 조회 제거·퍼즐/컬렉션 캐시·bench 메모리/Cold Start) · ④ 저장 스냅숏 정합 완료.
- **머지**: PR #56 → `main` `8aada28` (2026-12-26). 릴리스 v0.9.2(41). 광역 `@Published` 분리는 프레임 예산(16.7ms) 내라 보류 기록.

## 기준선 (2026-12-26)
- 브랜치: `main` `aecc207`(카드 코너 인덱스 수정 커밋, 태그 `pre-refactor-20261226`) → 작업 브랜치 `refactor/mass-20261226`.
- `swift test` 45/45 · `--selftest` 1055/1055 · i18n 키 en/ko 각 670, 누락 0.
- `--bench`: spider 104장 · layout 0.05 ms · board 1.63 ms · root 9.47 ms · encode 0.24 ms · retry 0.32 ms.
- 병렬 감사 실행: 문서·소스 정합, 버그·안정성, 성능 핫스팟.
- **1차 후 측정**: board 1.44~1.55 ms · root 8.17~9.12 ms · encode 0.24 ms · retry 0.15~0.16 ms ·
  memory 59.7 MB · cold 7.28~8.31 ms (`--shots` 53장 동일, i18n 671:671).

## ③ 성능 감사 결과 (반영 현황)
- **반영**: 카드 앞면 경로 캐시(`CardFaceGeometryCache`), 보드 프레임 보물·스톡 조회 1회화, `recordTreasure` 캐시 재사용,
  `PuzzleCatalog` 주차 캐시·`CollectionCatalog.collection(id:)` 색인, bench 메모리·Cold Start 계측.
- **보류(근거 기록)**: 단일 `GameController` `@Published` 광역 관찰 분리는 구조 개편 위험 대비 측정된 root 8~9ms로
  프레임 예산(16.7ms) 내라 보류. 카드 앞면 비트맵 타일 캐시는 AA 결함 위험 때문에 경로 캐시로 대체.
  `finishAction` 동기 atomic 저장은 원자성·테스트 결정성 유지 위해 유지. 날짜·임무 계획 재계산은 비용이 작아 현행 유지.
- **원 감사 항목**
- [높음] 단일 `GameController`(`@Published` 35+개) 전체 관찰로 RootView·BoardView 광역 재렌더 (`RootView.swift`, `BoardView.swift`, `GameController.swift`). UI 상태 분리 또는 추적 범위 축소.
- [높음] `Canvas` 매 프레임 카드 앞면 벡터 재구성 (`BoardView.swift` `drawCardFace` → `CardArt.swift`). `runMotion` 8ms 갱신으로 애니메이션 중 초당 ~125회 재드로잉. `(rank,suit,scale,theme)` 캐시·정적 Path/핍 좌표 캐시 검토(타일 캐시 AA 결함 주의, `--shots` 확인).
- [중간] 프레임 내 반복 계산: `isTreasure`(딕셔너리 조회+문자열 키 보간), `movingIDs()` Set, `game.count(stock)` 중복, `layout.cards.first` 중첩 탐색.
- [중간] `finishAction` 매 수 동기 저장·`autoMoveSafeCards`·`autoFinishIfPossible`(유콘 `YukonFinisher` 탐색)·`recordTreasure` 비캐시 `TreasureHunt.make`·`save()` JSON/atomic write가 메인 액터에서 실행.
- [중간] 날짜·시드 재계산이 뷰 body에서 반복(`today`, `dailyChipText`→`dailyStreak`, `activePlayInfo`/`activeChallengeInfo`, `DailyView` 행). 날짜 키 1일 캐시·`(day,kind)`/`weekStart` 메모이즈 검토(자정 경계 셀프테스트 민감).
- [중간] Cold Start 경로가 bench 밖: init에서 JSON 11개 동기 로드, stats ���기적 재기록, L10n en/ko 동시 로드. bench에 메모리·Cold Start 계측 추가 검토.
- [낮음] `PuzzleCatalog.puzzle`/`puzzles(for:)` 호출마다 `all(weekStart:)` 재생성, `CollectionCatalog.collection(id:)` 선형 탐색.
- [참고] VerifiedSeeds는 lazy static으로 비용 무시 가능. `CollectionCatalog.verifiedSeeds` 중복 시드 120개는 유지보수 항목.

## 단계
1. **문서·소스 씽크**: DESIGN/README/TODO/CHANGELOG/AGENTS.local의 수치·기능·경로와 실제 소스 대조, `created`/`updated`·i18n 키·버전/빌드 번호 정합 확인.
2. **버그**: Kit 규칙·해법·시드·저장/복원·통계·도전 상태의 결함, 죽은 코드·중복 로직 정리와 회귀 테스트.
3. **성능**(1차 완료): 렌더·`Canvas`·레이아웃·대량 복사·반복 연산·저장 I/O 핫스팟 측정과 최적화(`--bench` 예산: 보드 60ms 이하, 메모리 ≤300MB, Cold Start ≤1.5s). 실측 board 1.55ms · root 9.1ms · 59.7MB · cold 7.3ms.
4. **안정성**(1차 완료): 파일 I/O atomic·손상 복구·경계값·동시성/메인액터·오류 로깅·크래시 방지·테스트 커버리지 확대. `persist`로 쓰기 성공 시에만 스냅숏 갱신, timeout undo·점수 정본 회귀 검사 추가.
5. **검증**: `./build.sh test`, `./build.sh selftest`, `./build.sh bench`, `./build.sh shots`, i18n 키 누락 0, 최종 리뷰 패스 → 문서 갱신.
