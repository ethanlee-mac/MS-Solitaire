# PLAN — 전면 리팩터링 (2026-12-26)

- **변경 1줄**: 문서·전체 소스를 대조해 불일치를 맞추고, 버그·성능·안정성 순으로 위험도 높은 항목을 묶어 리팩터링한다.
- **영향 3줄**
  - 참조 지점: `Sources/MSolitaireKit/*`(게임 규칙·시드·해법), `Sources/MSolitaire/*`(UI·`GameController`·저장·렌더·`SelfTest`), `docs/DESIGN.md`·`README*.md`·`docs/TODO.md`·`docs/CHANGELOG.md`.
  - 규칙·수치 정본: `AGENTS.local.md` §4(규칙은 Kit, 저장은 `GameController` 경유 JSON atomic, UI 문구는 `Resources/{en,ko}.lproj/Localizable.strings`), `docs/DESIGN.md` 토큰·치수, `docs/plans/PLAN_refactor_20261226.md`.
  - 예외·가드: 규칙(게임 판정) 변경은 `swift test`·`--selftest` 동반, UI/UX 변경은 수정안 확인 후 편집(버그·명백한 정합 제외), 앱 스토어 배포 금지, 설치본은 사용자 확인 후 `~/Applications`만 덮어쓰기.
- **지원 언어/i18n**: `en`(기본)+`ko`, `Sources/MSolitaire/Resources/en.lproj/Localizable.strings`·`ko.lproj/Localizable.strings` 키 1:1 유지.
- **[진행]** ① 문서 동기화 완료(2026-12-26) · ② Kit/저장 버그 1차 수정(`swift test` 53/53, `--selftest` 1063/1063).
- **[NEXT]** timeout undo 셀프테스트·P2 버그 확인 → ③ 성능 → ④ 안정성 → 전체 검증.

## 기준선 (2026-12-26)
- 브랜치: `main` `aecc207`(카드 코너 인덱스 수정 커밋, 태그 `pre-refactor-20261226`) → 작업 브랜치 `refactor/mass-20261226`.
- `swift test` 45/45 · `--selftest` 1055/1055 · i18n 키 en/ko 각 670, 누락 0.
- `--bench`: spider 104장 · layout 0.05 ms · board 1.63 ms · root 9.47 ms · encode 0.24 ms · retry 0.32 ms.
- 병렬 감사 실행: 문서·소스 정합, 버그·안정성, 성능 핫스팟.

## ③ 성능 감사 결과 (반영 대기)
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
3. **성능**: 렌더·`Canvas`·레이아웃·대량 복사·반복 연산·저장 I/O 핫스팟 측정과 최적화(`--bench` 예산: 보드 60ms 이하, 메모리 ≤300MB, Cold Start ≤1.5s).
4. **안정성**: 파일 I/O atomic·손상 복구·경계값·동시성/메인액터·오류 로깅·크래시 방지·테스트 커버리지 확대.
5. **검증**: `./build.sh test`, `./build.sh selftest`, `./build.sh bench`, `./build.sh shots`, i18n 키 누락 0, 최종 리뷰 패스 → 문서 갱신.
