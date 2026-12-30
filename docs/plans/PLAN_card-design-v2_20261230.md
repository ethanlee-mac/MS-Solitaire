# PLAN — 카드 디자인 v2: Atelier Modern

> 작성: 2026-12-30 · 상태: 구현·검증 완료(v1.1.0) · 플랫폼: macOS 14+ / Swift 6 + SwiftUI Canvas + SwiftPM
> 원안: Hy4.1(`hy4-flash-free`)의 카드 디자인 기획안을 실제 코드·렌더링 구조 기준으로 교정한 실행 계획
> 관련 문서: `docs/DESIGN.md`, `docs/plans/PLAN_card-art_20261227.md`, `AGENTS.local.md`

## 변경 1줄 + 영향 3줄

- **변경**: `CardFaceStyle`에 `.atelier`(Atelier Modern)를 추가해 새 기본 앞면으로 지정하고, 전용 앞면 아트(정제된 종이/잉크·13.5pt 세리프 인덱스·축소 핍·얇은 코트 패널)를 `CardFaceImage` 3x 비트맵 경로로 굽는다. 전역 마감(선택=브라스, 힌트=코발트, 슬롯 선폭, 드래그 그림자 1장, 뒷면 8종 채도 완화)은 별도 단계·커밋으로 분리한다.
- **참조·호출 지점**: `CardArt.swift`(`CardFaceStyle`), `GameController.swift`(`AppSettings.face`), 신규 `CardFaceAtelier.swift`, `CardFace.swift`→`CardFaceImage.swift`(앞면 굽기), `Theme.swift`(`Palette`·`backThemes`), `BoardView.swift`(상태·슬롯·드래그), `AppearancePreview.swift`(자동 반영), `SelfTest.swift`, `Resources/{en,ko}.lproj/Localizable.strings`.
- **규칙·수치 정본 위치**: `docs/DESIGN.md` §2(카드 토큰·치수·인덱스), 이 문서 §3(토큰·좌표), `Sources/MSolitaire/Theme.swift`(Palette/backThemes), `Sources/MSolitaire/CardFaceImage.swift`(래스터 경로).
- **예외·가드**: 기존 앞면 3종(`classic`·`letterpress`·`letterpressHorizontal`)의 rawValue와 **앞면 아트워크는 불변**. 공용 `SuitArt.paths`·`CardCourt.swift`·`CardCornerIndex`는 건드리지 않고 Atelier 전용 조형을 신규 파일에 둔다. 레이아웃·히트테스트·규칙 엔진·`Metrics.cardRadius`·UI 강조색 `Palette.accent` 불변. 외부 이미지 에셋·런타임 의존 없음. 60fps/300MB 예산 유지.

## 0. 원안에서 교정한 사실

| 항목 | Hy4.1 원안 | 실제 코드 / 이 계획 |
|---|---|---|
| 현재 기본 스타일 | “기본 앞면은 letterpress vertical A” | **기본은 `.classic`** (`GameController.swift:38`, `CardArt.swift:11` 주석, `docs/DESIGN.md`). Atelier는 새 4번째 스타일이며 새 기본값이다. |
| 기존 스타일 rawValue | `classic`/`letterpressV`/`letterpressH` | 실제는 `classic`/`letterpress`/`letterpressHorizontal`. `letterpressV` 같은 값은 존재하지 않는다. |
| 앞면 렌더링 | Path 캐시로 매 프레임 그리고, 느리면 CGImage로 전환 | **이미 앞면도 `CardFaceImage` 3x(240×336) CGImage 캐시**다. 실제 창 Canvas의 타일 래스터화에서 5♠ 깨짐이 재현됐기 때문(`docs/DESIGN.md`). Atelier도 반드시 이 경로로 굽는다. |
| 앞면 캐시 메모리 | 52장 ≈ 7~8MB | 3x 기준 `240×336×4B×52 = 16,773,120B ≈ 16.0MiB`(2x가 7~8MB). 300MB 예산 안에서는 충분하다. |
| 우하단 인덱스 | 180° 회전을 결함으로 보고 upright로 변경 | 180° 회전은 표준 트럼프 관례이자 반대 방향 판독용이다. **Atelier도 180° 미러를 유지**한다(랭크 13.5pt로 축소). upright는 채택하지 않는다. |
| 코트 패널 | `(15, 14, 50, 84, r5)` | 우하단 180° 인덱스(약 x 63~73.5, y 91~101)와 겹칠 수 있어 **`(17, 15, 44, 81, r5)`**로 축소. 인덱스 bbox와 ≥1.5pt 간격을 SelfTest로 강제. |
| 선택 색 대비 | `#B8872F`(종이 대비 2.97:1) + 흰 할로 | **`#A87825`**로 조정(종이 3.61:1 · 흰색 3.90:1 · dark 탁자 3.50:1). 그래도 흰 할로 0.5pt는 유지. |
| 변경 범위 | 기존 3스타일 “완전 호환”이라면서 공용 경로·뒷면·슬롯 전역 변경 | 앞면 3종은 불변. 뒷면·슬롯·상태 표시 전역 변경은 **Phase 3 별도 커밋**으로 분리하고 되돌릴 수 있게 한다. |
| 기타 | 90행에 중국어 “现有”, 없는 첨부 화면 언급 | 없음. 모든 인덱스 키는 `en`/`ko` 동일 수(696 → 697) 유지. |

### 0.1 실제 코드 전제 대조 (2026-12-30, Phase 1 착수 직전)

- **기본값**: `GameController.swift` `AppSettings.face` 기본값과 `init(from:)` 누락 폴백 모두 `CardFaceStyle.classic.rawValue`다. `CardFaceStyle(setting:)`의 알 수 없는 값 폴백도 `.classic`이다. 계획대로 새 기본값만 `.atelier`로 바꾸고 폴백은 `.classic`을 유지해야 한다. (`SelfTest`의 레거시 설정 디코딩 검사가 현재 `classic`을 기대하므로 `atelier`로 갱신 필요.)
- **rawValue**: `classic`·`letterpress`·`letterpressHorizontal` 확인. `CardFaceStyle`은 `CardArt.swift`에 있고 `titleKey`는 `face.classic`·`face.letterpress`·`face.letterpress.horizontal`다.
- **렌더 경로**: `CardFaceImage.rasterScale = 3`, `80×112 → 240×336px` `CGImage` 캐시 확인. 키는 `style.rawValue|suit|rank|treasure`라 `.atelier`는 코드 변경 없이 자동 수용된다. `80×112`을 3x로 구운 52장은 정확히 `240×336×4×52 = 16,773,120B ≈ 16.0MiB`다.
- **우하단 인덱스**: `CardCornerIndex.bottomTransform`이 카드 중심(40,56) 기준 180° 회전(`translate(80,112)·scale(-1,-1)`)이다. Atelier도 같은 180° 미러를 유지한다.
- **코트 패널**: 현재 코드는 `(15.4, 15, 49.2, 82, r4.5)` 잉크 1pt + 내선 `(17.3, 16.9, 45.4, 78.2, r3.3)` 골드 0.55pt다. 계획의 `(17, 15, 44, 81, r5)`/내선 `(19, 17, 40, 77, r3.5)`는 Atelier에서 새로 적용하는 값이다.
- **선택·힌트**: 현재 `BoardView.drawSelection`/`drawHint`는 `Palette.accent`(`#F2C14E`)와 `drawHighlight` 3pt를 쓴다. `#A87825`·`#B8872F`·`Palette.select`/`hint`는 현재 코드에 없다. Phase 1에서 `Palette.select = #A87825`·`Palette.hint = #2563EB` 토큰만 추가하고, 실제 적용(2pt/2.5pt·틴트·할로)은 Phase 3에서 한다.
- **SelfTest 전제**: `checkSettings`의 레거시 JSON 검사는 `face` 누락 시 현재 `.classic`을 기대한다 → 새 기본값 `.atelier`로 갱신. 알 수 없는 `face` 문자열은 `.classic` 유지. `CardSheetProbe`는 `CardFaceStyle.allCases`를 순회하므로 Atelier가 자동 포함된다.
- **기타**: `docs/DESIGN.md`는 현재 앞면 3종·기본 클래식 기준이며 Phase 4에서 갱신한다. `en`/`ko`는 각각 696키, `face.*` 3키가 동일하게 존재한다.
- **코트 패널·랭크 기준선 보정**: New York 세리프 Semibold 13.5pt 실측에서 `10` 우측 끝은 기준선 +14.1pt, Q/J 하단은 기준선 +2.5~2.7pt(Georgia-Bold 폴백도 유사)라서 기준선 `(6.5, 14.5)`에서는 `10`·Q 글리프가 코트 패널 `(17, 15, …)`과 겹친다. §3.2의 좌상단 랭크 기준선을 `(4.8, 13.2)`로 조정해 패널·인덱스 bbox 사이 ≥1.5pt를 양 폰트에서 만족시킨다. 랭크 13.5pt·무늬 중심 `(9.5, 23.5)`·패널 치수는 그대로 유지한다.

## 1. 확정 결정

1. **스타일 정책**: `CardFaceStyle.atelier`(rawValue `"atelier"`)를 4번째 케이스로 추가한다.
   - 새 설치 및 `settings.json`에 `face` 키가 없는 레거시는 `.atelier`를 기본으로 받는다.
   - 저장된 `face` 값(`classic`/`letterpress`/`letterpressHorizontal`)은 그대로 존중한다.
   - 알 수 없는 `face` 문자열은 기존 `CardFaceStyle(setting:)` 폴백대로 `.classic`을 유지한다(손상된 설정이 새 기본값으로 바뀌지 않게).
   - 사용자가 설정 → 모양에서 Atelier를 고르면 `AppearancePreview`와 보드에 즉시 반영된다. 별도 UI 코드는 필요 없다(`allCases` 사용).
2. **렌더링 정책**: Atelier는 `drawCardFaceVector`에 `.atelier` 분기를 추가하는 방식으로 구현하고, 실제 보드·드래그·모션·미리보기는 기존 `CardFaceImage.image(style:card:treasure:)`가 3x CGImage를 한 번 구워 캐시한 결과만 그린다. 프레임마다 Atelier 벡터를 직접 그리지 않는다.
3. **기존 앞면 보호**: `SuitArt.paths`, `CardCourt.swift`, `CardCornerIndex`, `CardCornerIndexWide`, `CardFaceClassic.swift`, `drawLetterpressCardFace`는 수정하지 않는다. Atelier 전용 무늬·코트·인덱스·핍 계산은 신규 `CardFaceAtelier.swift`에 격리한다.
4. **전역 마감은 분리**: Phase 3은 뒷면 8종 팔레트, 패턴 선, 슬롯 선폭/반경, 선택·힌트·드래그 표시를 바꾼다. 앞면 3종의 얼굴은 그대로지만 뒷면·상태 표시는 모든 스타일에 공통 적용되는 **의도적 전역 변경**이다. Phase 3 커밋은 Phase 1~2와 독립적으로 revert 가능해야 한다.
5. **인덱스 회전**: Atelier의 우하단 인덱스는 카드 중심 기준 180° 회전 미러다. “10→01”은 결함이 아니라 표준 카드 관례이며, 클래식 정체성을 위해 유지한다.
6. **비목표**: 새 모션 추가, 카드 크기/보드 레이아웃/히트테스트 변경, 게임 규칙 변경, 설정 UI 구조 변경, 외부 폰트/이미지 에셋 도입, `Palette.accent`·`Palette.treasure`·별 클럽/보물 해금 로직 변경.

## 2. 디자인 방향 — Atelier Modern (안 A)

**무드**: 절제된 클래식, 서재의 종이와 잉크, 얇은 엣지, 조용한 대비, 현대적 편집(editorial).  
**키워드**: Ivory paper · Ink & vermilion · Hairline edge · Serif index · Symbolic court · Quiet brass.

- **종이**: 아이보리 3스톱 세로 그라디언트. 골드 이중 테두리·내부 헤어라인·마름모 장식 제거.
- **무늬**: 뾰족한 하트 첨점 복원, 가는 스페이드/클럽 줄기, 슬림한 다이아몬드. 단색 잉크(하트·다이아 레드, 스페이드·클럽 잉크).
- **핍**: 기존보다 약 20~30% 축소해 겹침 화면 가독성을 높인다.
- **코트**: K/Q/J를 로고가 아닌 **기호적 인물 실루엣**으로 차별화(왕관·티아라+꽃·깃털 베레모). 2톤(잉크/종이) + 얇은 브라스 강조선 1개. 3D·그라디언트·필터 없음.
- **인덱스**: 뉴욕(시스템 세리프) Semibold 13.5pt, 실패 시 Georgia-Bold 폴백. 좌상단 세로 인덱스, 우하단 180° 미러.
- **뒷면**: 기존 8키 유지, 같은 색 계열 안에서 채도를 낮추고 패턴선을 얇게(0.5pt·alpha 0.30) 절제(Phase 3).

## 3. 디자인 토큰

> 좌표·크기는 카드 논리 기준 **80×112pt**. 렌더 경계 배율은 `BoardViewport.fit(size:)`가 적용한다.

### 3.1 색 토큰 (`Palette` 신규)

| 토큰 | 값 | 용도 · 대비 |
|---|---|---|
| `atelierPaperTop` | `#FDFCF9` | 종이 상단 |
| `atelierPaper` | `#F8F6F0` | 종이 중앙(기준) · 잉크 대비 **15.29:1**, 레드 **5.99:1** |
| `atelierPaperBottom` | `#F1EEE6` | 종이 하단 |
| `atelierInk` | `#1C1F24` | 스페이드·클럽·본문 잉크 |
| `atelierRed` | `#B32635` | 하트·다이아 잉크(종이 대비 ≥4.5:1) |
| `atelierEdge` | `#DCD7CB` | 카드 외곽 0.75pt |
| `atelierEdgeLight` | `#FFFFFF` @ 0.65 | 상단 엣지 0.5pt 하이라이트 |
| `atelierEdgeShade` | `#C9C3B5` @ 0.45 | 하단 엣지 0.75pt |
| `atelierBrass` | `#A87825` | 코트 강조선 · **선택 색** (종이 3.61:1 · 흰색 3.90:1 · dark 탁자 3.50:1) |
| `select` | `#A87825` | 선택 2pt + 8% 틴트 + 흰 할로 0.5pt(65%) |
| `hint` | `#2563EB` | 힌트 2.5pt + 10%/22% 틴트 + 흰 할로 0.5pt(65%) + 점선 화살표 (종이 4.78:1 · 흰색 5.17:1) |
| `atelierDragShadow` | `#000000` @ 0.28 | 드래그 묶음 1회만(blur 8, y 4) |
| `backThemes` 8종 | Phase 3 표 참조 | 뒷면 전역 절제 |
| `Palette.accent` | `#F2C14E` 유지 | UI 버튼·크롬 전용, 선택/힌트에 재사용 금지 |
| `Palette.treasure` | `#E0B84C` 유지 | 보물 금테·별 유지 |

**탁자 대비 실측**(종이 `#F8F6F0` 기준, 8개 탁자 상단색): green 5.00 · blue 7.87 · dark 12.63 · wine 9.80 · ocean 6.96 · plum 11.13 · royal 13.50 · ember 7.78 — 모두 3:1 이상.

### 3.2 치수·타이포·레이아웃

| 항목 | 값 |
|---|---|
| 카드 / 모서리 | `80×112` / 본체 r **7.5** (외곽 path 0.5pt 인셋 → 79×111, r7) |
| 외곽 / 상단 / 하단 엣지 | 0.75pt `#DCD7CB` / 0.5pt `#FFFFFF` 65% / 0.75pt `#C9C3B5` 45% |
| 내부 헤어라인 | **없음** (`CardCornerIndex.hairlineInset` 미사용, 기존 스타일만 유지) |
| 랭크 폰트 | New York 계열 시스템 세리프 Semibold **13.5pt**; CoreText에서 `NSFontDescriptor.withDesign(.serif)` 실패 시 Georgia-Bold 폴백 |
| 코너 무늬 | **8.5pt** (상단 인덱스의 무늬 크기) |
| 좌상단 인덱스 | 랭크 기준선 `(4.8, 13.2)` · 무늬 중심 `(9.5, 23.5)` (New York 13.5pt 실측 bbox로 코트 패널과 ≥1.5pt 확보 — §0.1) |
| 우하단 인덱스 | 좌상단 인덱스를 카드 중심 `(40, 56)` 기준 180° 회전 미러(무늬 중심 `(70.5, 88.5)`) |
| 인덱스 스트립 | 상단 27pt / 하단 27pt · 인덱스 bbox와 첫 핍 사이 **≥3pt** |
| 핍 크기 | 2·3 **22pt** · 4~6 **17pt** · 7·8 **13pt** · 9·10 **12pt** |
| 핍 필드 | 중심 좌표 영역 `x∈[16, 64]`, `y∈[28, 84]` · 핍 상호 **≥3pt** · 인덱스 bbox와 **≥3pt** |
| 에이스 | 무늬 **30pt** + 잉크 원 r20 · 0.45pt · alpha 0.35 (골드 이중 원·마름모 제거) |
| 코트 패널 | 외곽 `(17, 15, 44, 81, r5)` · 0.6pt 잉크 / 내선 `(19, 17, 40, 77, r3.5)` · 0.35pt `#A87825` 80% |
| 코트 여백 | 패널과 인덱스 bbox 사이 **≥1.5pt** (특히 우하단) · 코트 아트는 패널 클립 안 |
| 슬롯(Phase 3) | 반경 **8**(로컬 그리기, `Metrics.cardRadius=7` 불변) · 선폭 **1.25pt** · 색은 `TableTheme.slotFill/slotLine` 유지(royal/ember 금색 슬롯 유지) |
| 선택 / 힌트 (Phase 3) | 선택 `select` 2pt(+틴트 8% + 흰 할로 0.5pt) / 힌트 `hint` 2.5pt(+틴트 10%·목적지 22% + 흰 할로 + 점선 화살표 2.5pt) |
| 드래그 그림자 (Phase 3) | 드래그 묶음 맨 아래 카드 rect에 **1회만** `#000000` 28% · blur 8 · y 4. 카드별 그림자·스케일 변화 없음 |
| 모션 | 기존 `MotionItem` 0.14~0.24s ease-out 유지. 새 모션 없음 |

### 3.3 무늬·코트 조형 스펙

- **하트**: 단일 닫힌 경로. 상단 cleft `(0, -0.14)`, 좌우 로브 `(±0.24, -0.42)` 부근, **하단 첨점 `(0, +0.50)`**을 유지한다. 기존 `SuitArt.paths[.hearts]`의 `smoothClosedPath`처럼 첨점이 뭉개지지 않도록 직접 베지어로 닫는다.
- **스페이드**: 하트 반전 실루엣 + 줄기 최대 전폭 0.18(반폭 0.09). 기존처럼 다중 서브패스 채움(한 Path, `union` 금지).
- **클럽**: 반지름 0.21 원 3개 + 줄기. 단일 채움, 닫힌 구멍 0.
- **다이아몬드**: 꼭짓점은 뾰족하게, 면적비 **0.48~0.56** 목표(기존 0.55에서 약간 슬림).
- **코트**: `CardCourt.swift`의 기존 `CourtOp`를 재사용하지 않고 Atelier 전용 연산을 `CardFaceAtelier.swift`에 둔다.
  - K: 3점 왕관 + 어깨 실루엣.
  - Q: 티아라 + 작은 꽃 + 어깨 실루엣.
  - J: 깃털 베레모 + 어깨 실루엣.
  - 공통: 잉크/종이 2톤 실루엣 + 얇은 `#A87825` 강조선 1개, 그라디언트·블러·3D 없음.

### 3.4 뒷면 8종 — Phase 3 전역 팔레트

기존 색 계열(파랑·빨강·청록·호박·남색·초록·월계수·오로라)은 유지하되 채도 -16~20%, 명도 -5~12%로 절제한다. 패턴선은 0.5pt·alpha 0.30 이하.

| 키 | deep | mid | line | hilite |
|---|---|---|---|---|
| `lattice` | `#183865` | `#315890` | `#4E80C2` | `#BAD4F8` |
| `rays` | `#6C1924` | `#992D3C` | `#CC747F` | `#F9C3CA` |
| `dots` | `#12504C` | `#1A756D` | `#78C3BB` | `#C5F9F3` |
| `chevron` | `#34270F` | `#5F4A24` | `#B4965A` | `#E7D6A9` |
| `stars` | `#131B37` | `#29345F` | `#6877C1` | `#CED8FA` |
| `waves` | `#0E3630` | `#1A5B4E` | `#6BC1AD` | `#CAFAEE` |
| `laurel` | `#1E3418` | `#3C5D2C` | `#B6A456` | `#ECE2AF` |
| `aurora` | `#0E2539` | `#184E54` | `#5CCBAD` | `#CEFAEF` |

## 4. 구현 단계

### Phase 1 — 스타일·토큰·기본값·i18n

1. `Sources/MSolitaire/CardArt.swift`: `CardFaceStyle`에 `case atelier`(rawValue `"atelier"`) 추가, `titleKey`에 `"face.atelier"` 반환. 기존 3개 rawValue 불변. `SuitArt`/`CardCornerIndex`는 수정하지 않는다.
2. `Sources/MSolitaire/Theme.swift`: `Palette`에 §3.1의 `atelier*`·`select`·`hint` 토큰 추가. 기존 `accent`·`treasure` 등은 유지.
3. `Sources/MSolitaire/GameController.swift`: `AppSettings.face` 기본값과 `init(from:)`의 `face` 누락 폴백을 `.atelier`로 변경. 주석 갱신. 저장된 `face` 값은 덮어쓰지 않는다.
4. `Resources/en.lproj/Localizable.strings` `/ ko.lproj`: `"face.atelier" = "Atelier"` / `"아틀리에"` 추가. 두 파일 모두 696 → **697키** 동일 유지.

### Phase 2 — Atelier 앞면 아트와 비트맵 경로

1. **신규 `Sources/MSolitaire/CardFaceAtelier.swift`**:
   - `AtelierSuitArt`: §3.3의 무늬 4종 경로(단위 공간 → rect 스케일).
   - `AtelierCornerIndex`: 좌상단 기준점·글리프 경로(New York/Georgia 폴백)·180° 미러·bbox 계산.
   - `AtelierPipLayout`: 랭크별 핍 크기·중심 좌표·클리어런스 계산(에이스 포함).
   - `AtelierCourtArt`: K/Q/J 전용 기호 경로(§3.3).
   - `drawAtelierCardFaceVector(_:card:rect:treasure:)`: 종이 그라디언트 → 엣지 → 핍/에이스/코트 → 인덱스 → 보물 표시 순. 그리기 로직은 벡터 빌더 함수 하나에 모은다.
   - 52장 기하를 별도 런타임 캐시로 유지하지 않는다. 결과물은 `CardFaceImage`가 카드 단위로 구워 캐시한다.
2. `Sources/MSolitaire/CardFace.swift`: `drawCardFaceVector`의 `switch style`에 `case .atelier` 추가 → `drawAtelierCardFaceVector` 호출. `drawCardFace`의 `CardFaceImage.image` 경로·기본값(`.classic`)·기존 3스타일 분기는 변경 금지.
3. `Sources/MSolitaire/CardFaceImage.swift`: 로직 변경 없음(키가 `style.rawValue`를 포함하므로 `.atelier` 자동 수용). 주석만 “클래식·레터프레사·아틀리에”로 갱신.
4. **시각 게이트(중요)**: 전체 코트 디테일을 완성하기 전에 대표 4장 `A♥ · 10♣ · K♠ · Q♥` + 뒷면 1장을 실제 `CardFaceImage` 경로로 구워 `--shots`에 출력해 8개 탁자에서 확인한다. 이 단계에서 폰트 메트릭·코트 패널·인덱스 겹침을 먼저 잡는다.
5. SelfTest의 `checkCardFaceBitmap`이 `allCases`를 순회하는지 확인하고, 5♠ 가운데 핍 단일 덩어리 검사 조건에 `.atelier`를 추가한다. 52장 모두 `CGImage != nil`, 240×336px, 동일 카드 재요청 시 동일 인스턴스(캐시 히트)를 검증한다.

### Phase 3 — 전역 마감 (별도 커밋, Phase 1~2와 독립 revert 가능)

1. `Sources/MSolitaire/BoardView.swift`:
   - `drawSelection`: `Palette.select`, 선폭 2, 8% 틴트, 0.5pt 흰 할로.
   - `drawHint` / `drawHintArrow`: `Palette.hint`, 선폭 2.5(화살표 포함), 출발 10%·목적지 22% 틴트, 0.5pt 흰 할로. `Palette.accent` 참조를 이 함수들에서 제거.
   - `drawSlot`: 반경 8(로컬), 선폭 1.25. `TableTheme.slotFill/slotLine` 색은 유지.
   - 드래그 블록: 드래그 묶음 첫 카드(맨 아래) rect 뒤에 1회만 그림자 레이어(`#000000` 28%, blur 8, y 4). 카드별 그림자·스케일·hit-test 변경 금지. 벤치에서 비용이 크면 offset 2pt의 단색 실루엣으로 대체.
   - `Palette.treasure`/`drawTreasureMark` 로직은 유지(선택·힌트와의 구분은 색·선폭·화살표·별 모양으로 확보).
2. `Sources/MSolitaire/Theme.swift` `backThemes`: §3.4의 8종 팔레트로 교체. 키·순서·`titleKey` 불변.
3. `Sources/MSolitaire/CardBackArt.swift`: 패턴선을 0.5pt·alpha 0.30 이하로 조정. `CardBackImage` 캐시(비트맵 경로)는 그대로 유지하고 벡터 폴백을 새로 만들지 않는다.
4. SelfTest: 8개 탁자 × 8개 뒷면 렌더 비-nil 및 대비 검사, 선택/힌트 대비 검사, 5♠/뒷면 패턴 회귀 검사 유지.

### Phase 4 — 검증·문서·패키징

1. `swift test` 전체 통과.
2. `swift run MS-Solitaire --selftest` 전체 통과(신규 Atelier 검사 포함).
3. `swift run MS-Solitaire --shots`로 대표 4장·52장 그리드·피라미드/스파이더 겹침·8개 탁자×뒷면 조합 생성 후 시각 확인.
4. `swift run MS-Solitaire --bench`: 기존 카드 아트 가드 **board ≤2.5ms·root ≤12ms** 유지, 전역 예산 **다시 그리기 ≤60ms·메모리 ≤300MB·60fps** 확인. Atelier 캐시가 올라간 상태의 메모리도 기록.
5. 문서 갱신: `docs/DESIGN.md` §2(스타일 4종·Atelier 토큰·코트·뒷면), `README.md`/`README.ko.md`(기본 스타일·모양 설명), `docs/CHANGELOG.md`. `docs/TODO.md`는 필요 시만.
6. `build.sh`로 설치본 빌드·패키징. 실제 앱 실행·화면 판정은 사용자에게 절차를 넘긴다.

## 5. 파일별 변경 요약

| 파일 | 변경 | 단계 |
|---|---|---|
| `Sources/MSolitaire/CardArt.swift` | `.atelier` 케이스·`titleKey` 추가. 공용 `SuitArt`/`CardCornerIndex` 불변 | 1 |
| `Sources/MSolitaire/Theme.swift` | Atelier/select/hint 토큰 추가, 뒷면 8종 팔레트 교체 | 1, 3 |
| `Sources/MSolitaire/GameController.swift` | 기본 `face`·누락 폴백 `.atelier`, 저장값 유지 | 1 |
| `Sources/MSolitaire/CardFaceAtelier.swift` **(신규)** | 무늬·인덱스·핍·코트·벡터 드로잉 | 2 |
| `Sources/MSolitaire/CardFace.swift` | `drawCardFaceVector`에 `.atelier` 분기만 추가 | 2 |
| `Sources/MSolitaire/CardFaceImage.swift` | 로직 변경 없음(주석만) | 2 |
| `Sources/MSolitaire/BoardView.swift` | 선택·힌트·슬롯·드래그 그림자 | 3 |
| `Sources/MSolitaire/CardBackArt.swift` | 패턴 선폭·alpha 조정(비트맵 캐시 유지) | 3 |
| `Sources/MSolitaire/AppearancePreview.swift` | 코드 변경 없음 — `allCases`·`CardFaceStyle(setting:)`로 자동 반영 확인 | — |
| `Sources/MSolitaire/SelfTest.swift` | Atelier 기하·대비·비트맵·인덱스/코트 간격·기본값 디코딩·8×8 샷 검사 | 2, 3, 4 |
| `Resources/{en,ko}.lproj/Localizable.strings` | `face.atelier` 1키씩 추가(697:697) | 1 |
| `docs/DESIGN.md`, `README.md`, `README.ko.md`, `docs/CHANGELOG.md` | 스타일·토큰·문서 동기화 | 4 |
| 변경 없음 | `CardCourt.swift`, `CardFaceClassic.swift`, `CardArt.swift`의 공용 경로/인덱스, `CardBackImage`, `Package.swift`, `MSolitaireKit` | — |

## 6. 테스트·검증 상세

- **스타일/설정**
  - `CardFaceStyle.allCases` = 4개, rawValue 집합 = `classic`, `letterpress`, `letterpressHorizontal`, `atelier`.
  - `AppSettings()` 기본 `face == "atelier"`.
  - `face` 키 없는 JSON 디코딩 → `.atelier`; `"face":"classic"` JSON → `.classic`; 알 수 없는 값 → `CardFaceStyle(setting:)`가 `.classic`.
  - 설정 Picker와 `AppearancePreview`가 Atelier에서 크래시 없이 렌더.
- **기하(SelfTest)**
  - 하트 첨점 y≈+0.50, 닫힌 구멍 0; 다이아 면적비 0.48~0.56; 스페이드/클럽 줄기 폭·틈 0.
  - 13랭크 전부 핍-핍 ≥3pt, 인덱스 bbox-핍 ≥3pt, 인덱스 bbox-코트 패널 ≥1.5pt, 모든 도형이 카드 rect 안.
  - 랭크 글리프 경로 non-nil(New York 실패 시 Georgia-Bold 폴백으로도 non-nil).
- **비트맵/렌더링**
  - Atelier 52장 `CardFaceImage.image` non-nil, 240×336px, 캐시 히트. 보물 변형(`treasure: true`) 별도 이미지.
  - 5♠ 가운데 핍이 letterpress와 같은 방식으로 한 덩어리인지 픽셀 검사.
  - 실제 창 렌더 경로에서 `drawCardFaceVector`가 프레임마다 호출되지 않는지 코드 리뷰로 확인.
- **대비**
  - 종이 vs 잉크 ≥15:1, 종이 vs 레드 ≥4.5:1, 선택 vs 종이/흰색/dark 탁자 ≥3:1, 힌트 vs 종이/흰색 ≥4.5:1, 종이 vs 8개 탁자 ≥3:1.
- **성능**
  - `--bench`: board ≤2.5ms, root ≤12ms, memory ≤300MB. 드래그 중 그림자 1레이어가 프레임을 해치지 않는지 확인.
- **i18n**
  - `en`/`ko` 키 수 697:697, `face.atelier` 양쪽 존재, 기존 키 변경 없음.
- **시각 표본(`--shots`)**
  - Atelier 대표 4장( A♥·10♣·K♠·Q♥ ), 52장 그리드, 피라미드/스파이더 겹침, 8개 탁자 × 대표 카드, 8개 탁자 × 8개 뒷면, 기존 3스타일 회귀 샘플.

## 7. 리스크와 완화

| 리스크 | 영향 | 완화 |
|---|---|---|
| 벡터 경로 깨짐 재발(T-049) | 실제 창에서 5♠/뒷면 패턴 조각 | Atelier도 `CardFaceImage` 3x CGImage 경로만 사용. 5♠ 중앙 핍 단일 덩어리 픽셀 검사. 벡터는 굽기·검사용 |
| 3x 캐시 메모리 | 스타일 4종을 모두 구우면 약 67MiB+ | 300MB 예산 내. Atelier 52장 ≈16MiB, 보물 변형은 실제 등장분만. `--bench`로 실사용 메모리 확인 |
| 기존 앞면 3종 회귀 | 클래식·레터프레사 외관 변경 | 공용 `SuitArt.paths`·`CardCourt`·`CardCornerIndex` 불변. `CardFace.swift`에 분기만 추가. 기존 `--shots` 비교 |
| 기본값 변경·마이그레이션 | 기존 사용자가 원치 않는 스타일을 받거나 모름 | `face` 저장값은 유지, 누락 레거시만 `.atelier`. 디코딩 단위 테스트 + 설정 Picker로 즉시 전환 가능 안내 |
| 전역 마감의 범위 혼동 | 뒷면·슬롯·상태 색이 기존 스타일에도 영향 | Phase 3을 별도 커밋으로 분리하고 문서·PR에 “전역 변경” 명시. 문제 시 Phase 3만 revert |
| 선택/힌트 대비 부족 | 어두운 탁자·밝은 종이에서 상태 식별 저하 | `#A87825`·`#2563EB` + 흰 할로 0.5pt + 선폭/틴트 차이 + 점선 화살표. SelfTest 대비 검사 |
| 코트 패널-인덱스 겹침 | 우하단 J/Q/K 글리프가 패널 침범 | 패널 `(17,15,44,81,r5)`로 축소, bbox 간격 ≥1.5pt 자동 검사. 부족 시 패널 폭/높이를 1pt 단위로 더 축소 |
| 폰트 메트릭 차이 | New York/Georgia-Bold에서 랭크 bbox·10 정렬 변화 | CoreText `NSFontDescriptor.withDesign(.serif)` 시도 후 nil이면 Georgia-Bold. 13랭크 bbox·클리어런스 SelfTest. macOS 버전별 `--shots` 확인 |
| 성능 | 드래그 그림자·슬롯 선폭 변경 | 그림자는 드래그 1레이어만. 슬롯은 단순 stroke 1회. bench 가드 유지, 초과 시 상수 실루엣으로 폴백 |
| i18n/문서 누락 | Picker에 키 노출, README 불일치 | en/ko 동시 추가·키 수 검사, 문서 동기화 체크리스트 |

## 8. 완료 기준(DoD)

- [x] `CardFaceStyle` 4종·rawValue 정확, `.atelier` 새 기본값(저장값 존중) 및 단위 테스트 통과.
- [x] `CardFaceAtelier.swift` 신규 구현, `drawCardFaceVector` `.atelier` 분기, 기존 3스타일 앞면 코드·공용 경로 무변경.
- [x] Atelier 52장 + 보물 변형 3x CGImage 굽기 성공, 5♠ 가운데 핍 단일 덩어리 검사 통과.
- [x] 기하·대비·설정·i18n·비트맵 SelfTest 전체 통과, `swift test` 통과.
- [x] Phase 3 전역 마감(선택·힌트·슬롯·드래그 그림자·뒷면 8종) 적용 및 8×8 샷·대비 검사 통과. 별도 커밋으로 분리.
- [x] `--shots` 시각 표본 확인, `--bench`에서 board ≤2.5ms·root ≤12ms·memory ≤300MB.
- [x] `docs/DESIGN.md`·README(en/ko)·CHANGELOG 갱신, `build.sh` 패키징 성공.
- [ ] 사용자 실기 확인 절차 전달(설정 → 모양 → Atelier 선택, 대표 카드·겹침 화면·힌트/선택/드래그 확인).
