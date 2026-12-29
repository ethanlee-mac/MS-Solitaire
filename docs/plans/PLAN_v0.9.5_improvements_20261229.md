# MS-Solitaire v0.9.5 ~ v1.0 개선 작업 계획서 (2026-12-29)

> 작성: 2026-12-29 · 기준 커밋: `ff97ae3` (v0.9.4) · 대상: `Sources/MSolitaireKit`, `Sources/MSolitaire`, `Tests`, `docs`
> 사용자 원칙: 모든 게임 콘텐츠는 생성 시 랜덤 시드, 만든 판은 불변 저장, 전체 초기화 시 0부터 전부 새 랜덤 재생성.
> 랜덤은 풀 수 있는 판이 보장되는 검증 시드 풀 안에서만 선택. 인터넷·계정·서버·리더보드 없음(로컬 전용).

## 로드맵

| 페이즈 | 버전 | 범위 | 완료 기준 |
|---|---|---|---|
| Phase A | v0.9.5 | 2-1 ~ 2-5 | `swift test` + `--selftest` + `--shots` + `--bench` 통과 |
| Phase B | v0.9.6 | 2-6 ~ 2-8 | 동일 + 구버전 데이터 호환 검증 |
| Phase C | v1.0.0 | 2-9 ~ 2-10 | 동일 + 창 크기·접근성·키보드 selftest |

각 항목은 브랜치(`feat/v0.9.5-...`, `feat/v0.9.6-...`, `release/v1.0.0` 계열)에서 작업 → PR → 머지 순으로 진행한다. `main` 직접 push 금지.

---

## Phase A — v0.9.5

### 2-1. VerifiedSeeds 풀 확장 + `--regenerate-verified` CLI
- **문제**: `spider4` 풀 11개뿐이고 다른 변형도 18~24개. 검증 시드 풀이 작으면 같은 판이 반복된다. 풀 재생성 수단이 없어 수동 편집에 의존.
- **변경**:
  - `Sources/MSolitaireKit/VerifiedSeeds.swift`: 각 변형 풀을 50개 이상으로 확장(스파이더 4무늬 포함). 정적 배열은 솔버로 검증된 시드만 포함.
  - 생성 도구: `--regenerate-verified [--count N]` CLI(또는 별도 실행 경로)로 결정적 시드 순회 → `Solvability`로 풀이 보장 확인 → 통과 시드만 출력/갱신.
  - `VerifiedSeeds` 조회 API에 풀 비었을 때의 안전 처리 유지.
- **검증**: `CoreTests.testVerifiedSeedsCoverEveryOption` 확장(변형별 ≥50, 중복 없음, 전 시드 풀이 가능). `--selftest` `checkVerifiedSeeds`.

### 2-2. ContentBook `reset()` 즉시 flush + prewarm 실패 재선점
- **문제**: `ContentBook.reset()` 후 flush가 `GameController.resetAllData()`의 transaction 종료에 의존해 중간 크래시 시 디스크에 옛 콘텐츠가 남을 수 있음. prewarm이 실패하면 해당 키가 영구 미생성으로 남음.
- **변경**:
  - `ContentBook.reset()`에서 상태 초기화 직후 즉시 flush(transaction 바깥에서도 안전).
  - `prewarmContent` 실패/중단 시 키별 재선점 가능하도록 in-flight/실패 표시 정리, 다음 접근에서 재생성.
  - `transaction` 중첩·예외 안전성 점검.
- **검증**: `SelfTest.checkContentBook`에 reset 직후 디스크 반영·prewarm 재시도 시나리오 추가.

### 2-3. Undo 깊이 제한 + Redo 스택 + `lastMove` 복원
- **문제**: Undo 스택 무한 증가(메모리), Redo 없음, 복원/Undo 후 `lastMove`가 `nil`로 초기화되어 UI 이동 표시가 사라짐.
- **변경**:
  - `GameController`: `maxUndoDepth = 50` 상한, 초과 시 가장 오래된 항목 제거.
  - Redo 스택 추가: Undo 시 현재 상태를 Redo로, 새 이동 시 Redo 비움. Redo 실행 시 Undo로.
  - `GameSnapshot`/`BaseGame.restore`: `lastMove` 포함·복원(또는 Undo 시 별도 보관 후 복원).
  - Undo/Redo 가능 여부에 따른 메뉴·단축키 상태 갱신.
- **검증**: `CoreTests`/`RefactorRegressionTests`에 스냅숏 `lastMove` 왕복, `--selftest` `checkUndo`에 50 상한·Redo 왕복·새 이동 시 Redo 초기화.

### 2-4. 자동 완성(`autoFinishEnabled`) 연동 완성
- **문제**: 설정 `autoFinishEnabled`가 일부 게임(클론다이크·프리셀·유콘)에만 반영되거나 누락. 비대상 게임에서의 동작이 모호.
- **변경**:
  - 클론다이크·프리셀·유콘에서 설정 켜짐 시 자동 완성(가능해진 시점에 자동 실행 또는 완료 버튼 노출) 연결.
  - 스파이더·피라미드·트라이픽스는 자동 완성 비대상임을 UI/문서에서 명확화(설정 비활성 또는 안내).
  - `docs/DESIGN.md`에 게임별 자동 완성 규칙 기록.
- **검증**: `--selftest` `checkAutoPlay` 확장 + 게임별 대상/비대상 확인.

### 2-5. 혼합 컬렉션 offset 편향 수정
- **문제**: `Collections.build()`에서 `mix|<id>` 키로 `count: 5`를 뽑아 `GameKind.allCases`(6개)와 모듈로 → 6번째 게임이 편향/누락.
- **변경**: `count: 5` → `count: 6` 등 실제 순환 크기에 맞게 수정. 스파이더 변형(`[1,2,2]`)도 4무늬 포함 여부를 컬렉션 사양에 맞게 정리.
- **검증**: 컬렉션 빌드 결과 분포 테스트(모든 게임 종류 등장 가능), `--selftest` 컬렉션 검사.

---

## Phase B — v0.9.6

### 2-6. `Stats.legacyStat()` bestScore/bestTime 보존
- **문제**: 구버전 통계 마이그레이션에서 `legacyStat()`이 `played`/`won`만 집계하고 `bestScore`/`bestTime`을 0으로 둠 → 기존 최고 기록 소실.
- **변경**: 구버전 스탯 구조에서 bestScore/bestTime을 읽어 보존(없으면 0). 마이그레이션 안내 문구(i18n en/ko) 추가.
- **검증**: 구버전 JSON 픽스처로 마이그레이션 테스트.

### 2-7. 저장 원자성 `saveAll()` 통합
- **문제**: `seed(_:)` 등에서 잦은 즉시 write, 여러 파일에 걸친 저장이 부분 실패 시 일관성 깨짐.
- **변경**: `GameController`에 `saveAll()` 통합 저장 경로 도입(atomic write 유지), 불필요한 즉시 write 제거·배치화. 손상 파일은 `.corrupt-<timestamp>` 보존 규칙 유지.
- **검증**: 저장/복원 왕복 및 손상 파일 처리 테스트.

### 2-8. 콘텐츠 키 날짜 UTC/고정 시간대
- **문제**: 콘텐츠 키(일일·주간·시즌)가 로컬 시간대에 따라 달라져 날짜 경계가 흔들림.
- **변경**: 키 계산을 UTC(또는 고정 캘린더/타임존) 기준으로 통일. 기존 로컬 키 저장 데이터와의 호환/전환 처리.
- **검증**: 타임존 경계 테스트(UTC 자정 전후), 기존 데이터 로드 호환 selftest.

---

## Phase C — v1.0.0

### 2-9. 창 크기 조절 지원 (최소 960×680)
- **변경**: 창 리사이즈 허용, 최소 크기 960×680. 레이아웃이 가변 크기에서 카드 크기·간격을 비율/클램프로 계산. 기본 1080×760 유지.
- **검증**: `--shots` 다양한 크기, `--bench` 레이아웃, selftest에서 최소/기본/확대 크기 레이아웃 유효성.

### 2-10. 접근성(VoiceOver) · 키보드 단축키
- **변경**: 카드·버튼·보드에 접근성 라벨/힌트(현지화), 키보드 단축키(Undo/Redo/힌트/새 게임·자동 완성 등) 정리, `docs/DESIGN.md` 접근성 절 갱신.
- **검증**: 단축키 매핑 단위 테스트, selftest 접근성 라벨 존재 확인.

---

## 공통 검증 및 릴리스 절차

1. 각 페이즈 완료 시:
   - `swift test` (전체 통과)
   - `./build.sh selftest` (전체 통과)
   - `./build.sh shots` (장수 정상)
   - `./build.sh bench` (예산: board ≤60ms, mem ≤300MB, cold start)
2. i18n 키 en/ko 동일 수 유지.
3. 버전·`docs/CHANGELOG.md`·`docs/TODO.md`·`docs/DESIGN.md` 갱신.
4. 브랜치 커밋 → PR 생성 → 머지 → 태그·GitHub 릴리스.
5. `./build.sh package` → `~/Applications/MS-Solitaire.app` 설치본 `--selftest` 확인.
