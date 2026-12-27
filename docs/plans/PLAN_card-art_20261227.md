# PLAN — 카드 아트 고도화 (letterpress, 목업 v2)

> 작성: 2026-12-27 · 상태: 완료 · 요청: "새로운 세션 _workspace/card-mockup-v2.html 확인하고 계획 작성·구현 진행"
> 참고(커밋 제외): `_workspace/card-mockup-v2.html` (로컬 목업 v2, A안·Georgia Bold 기본값)

## 변경 1줄 + 영향 3줄
- **변경**: 카드 앞면(`drawCardFace`)·뒷면(`drawCardBackVector`)을 목업 v2의 "고급 인쇄(letterpress)" 디자인으로 교체한다 — 아이보리 종이·골드 이중 프레임·Georgia Bold 세리프 인덱스(A안 세로)·심볼릭 코트·뒷면 8종(월계수·오로라 패턴 포함).
- **참조·호출 지점**: `Sources/MSolitaire/CardArt.swift`(그리기·캐시·`CardCornerIndex`), `Theme.swift`(`Palette`·`backThemes`·`BackPreview`), `BoardView.swift`(카드 그리기 호출), `SelfTest.swift`(카드 여백·캐시·폰트 검사, `--shots` 53장).
- **규칙·수치 정본 위치**: `docs/DESIGN.md` §2(카드 색·치수·인덱스) · `Sources/MSolitaire/Theme.swift`(Palette/backThemes) · `Sources/MSolitaire/CardArt.swift`(CardCornerIndex/CardFaceGeometryCache).
- **예외·가드**: 스타일 토글·새 UI 문구 없음(i18n 신규 키 0, 기존 `en`/`ko` 리소스 그대로). 블렌드/필터 금지·평면 카드 원칙 유지. 성능 가드(board ≤2.5ms·root ≤12ms)와 뒤판 `CardBackImage` 2x 비트맵 캐시 유지. 보물 카드 금테(`drawTreasureMark`)는 유지.

## 배경
- v1 목업은 실제 플레이(열 겹침 `faceUpDY` 28/30)에서 체감이 작았다 — 보이는 것은 코너 인덱스와 카드 상단 스트립뿐.
- v2는 그 스트립 기준으로 재설계: 28pt 안에 인덱스가 온전히 들어오고, 겹친 스트립마다 골드 헤어라인 프레임이 보이며, 코트 상단 장식(왕관·티아라·베레모)이 프레임 위로 드러난다.
- 확정: 단일 리디자인(스타일 토글 없음) · A안 세로 인덱스 · Georgia Bold · 4축(타이포·종이/잉크·코트·뒷면 8종) 전부.

## 디자인 토큰
- 종이: 그라디언트 `#FFFDF8 → 0.55 #FBF7EE → #F3ECDC` (세로) · 기본 `#FBF7EE`
- 테두리 `#B9AD96` 1pt · 안쪽 골드 헤어라인 `#CDB98E` 0.75pt · inset 3.4 · radius 4.8
- 잉크 `#16181D` · 레드 `#A8172B` · 골드 `#AD8A46`
- 뒷면 8종 색: `backThemes` 그대로(이미 목업과 동일).

## 앞면
- **그리기 순서**: 종이 → 테두리 → 골드 헤어라인 → body → 코너 인덱스(위).
- **코너 인덱스(A안)**: Georgia Bold 16pt, 기준선 (6.3, 15.8) · 무늬 중심 (9.7, 22.7), 크기 10.2 · 반대편은 카드 중심(40,56) 180° 회전.
  - 랭크는 CoreText 글리프 경로(1회 캐시)로 만들어 Path로 채운다(기준선 정확·캐시 일관). Georgia 없으면 시스템 세리프 볼드로 폴백.
- **에이스**: 원 r24.6(무늬색 0.5pt, opacity 0.30) · 골드 원 r21.6(0.6pt) · 골드 마름모 4개 (40,27)/(40,85) r1.5, (27,56)/(53,56) r1.2 · 큰 무늬 38pt 중심 (40,56).
- **숫자(2–10)**: 기존 `pips` 표 · 크기 `pipSize` 유지 · 여백: 7–10 → x25/y32, 4–6 → 29/29, 그 외 26/26. (v2 목업 값)
- **코트(K/Q/J)**: 프레임 (15.4, 15, 49.2, 82, r4.5) 종이색 채움 + 무늬색 1pt · 안쪽 골드 라인 (17.3,16.9,45.4,78.2, r3.3, 0.55pt) · 클립 안에 큰 무늬 34pt(opacity 0.06) → 상단 아트(0.95 배율) + 180° 미러 → 중심 골드 마름모(2.5).
  - 장식: K=왕관+홀(골드), Q=티아라+홀(꽃), J=베레모+깃털. 얼굴·의상은 실루엣과 잉크/종이/골드만 사용(신규 리소스 없음).
- **보물 표시**: 기존 `drawTreasureMark` 유지(금테+왼쪽 아래 별). 헤어라인·인덱스와 겹치지 않음 확인.

## 뒷면 8종
- 공통: 세로 그라디언트(중간→깊은색) + 깊은색 1pt 테두리 · 3.4 inset 밝은 0.8pt 프레임 · 6.6 inset 패턴 필드(깊은색 0.28 채움 + line 0.6pt) · 패턴(클립 7..73 × 7..105) · 메달리온 · 17.5/19.4 이중 장식 프레임.
- 패턴: lattice/rays/dots/chevron/stars/waves 유지 + **laurel 전용 월계수(20잎 원형 + 줄기 + 안쪽 원)** + **aurora 전용 오로라 곡선 7겹**(기존 waves 공유 해제).
- 메달리온: diamond(lattice/chevron/laurel) · 원(rays) · 원+마름모(dots) · 원+물결(waves) · 4점 별(stars) · 마름모(aurora).
- `CardBackImage` 2x 비트맵 캐시 경로 유지(`drawCardBackVector`만 교체).

## 구현 순서
1. `Theme.swift`: `Palette` 카드 토큰 교체(종이·테두리·헤어라인·골드·잉크·레드) + `CardPalette`(그라디언트 등) 추가.
2. `CardArt.swift`:
   - `CardCornerIndex` 새 기준(A안): fontSize 16(Georgia Bold), rankOrigin/baseline (6.3,15.8), suitCenter (9.7,22.7), suitSize 10.2, hairline inset 3.4.
   - `CardFaceGeometryCache` 확장: 랭크 글리프 Path(코너·미러), 골드 프레임/헤어라인 Path, 핍 Path, 에이스 Path, 코트 아트 Path(상단·미러·클립), 미러 변환. 카드당 1회 계산·캐시.
   - `drawCardFace`: 종이 그라디언트 fill → 테두리 stroke → 헤어라인 → body(에이스/핍/코트) → 인덱스. 블렌드/필터 없음.
   - `drawCardBackVector` + 패턴 함수(laurel·aurora 신규, 공통 2중 프레임·메달리온).
   - Text 그리기(`CardFonts.corner/court`) 제거 여부 정리(참조 없으면 삭제).
3. `SelfTest.swift`: 코너 여백 검사를 새 인덱스(Georgia 경로 bbox) 기준으로 갱신 + 골드 헤어라인/인덱스 스트립(28pt) 안에 인덱스가 들어오는지 검사 + 앞면 geometry 캐시 hit 검사 + `--shots` 53장 유지.
4. 검증: `./build.sh test` · `./build.sh selftest` · `./build.sh bench`(board/root 예산) · `--shots` 53장 · i18n 키 수 동일 확인.
5. 문서: `docs/DESIGN.md`(카드 토큰·인덱스·뒷면 8종), `docs/CHANGELOG.md`, `README.md`/`README.ko.md`(카드 아트 설명), `docs/TODO.md` 정리.
6. 브랜치 `feat/card-art` 커밋 → PR.

## 지원 언어 / i18n
- en(기본) + ko 유지. 새 UI 문구 없음 → `Sources/MSolitaire/Resources/{en,ko}.lproj/Localizable.strings` 변경 없음(키 671:671 유지).

## 성능 가드
- 목표: board ≤2.5ms · root ≤12ms (v0.9.2 실측 1.58 / 9.35ms).
- 앞면: Path 1회 캐시 + 평면 fill/얇은 stroke. 글리프·코트 아트 캐시. 필터/블렌드/블러 없음.
- 뒷면: `CardBackImage` 2x 비트맵 캐시 유지(그리기 빈도 0에 가깝게).

## 리스크·확인
- `10`/`8` 등에서 Georgia Bold 인덱스와 첫 핍 간격: 실제 글리프 bbox·pip bbox로 `minClearance` 3pt 확보 확인(부족 시 inset 미세 조정).
- 28pt 스트립(겹침)에서 인덱스(랭크 하단~16, 무늬 하단 27.8)가 잘리지 않는지 검사.
- `BackPreview`(작은 미리보기)는 `drawCardBackVector` 직접 호출 → 스트로크 다수여도 작은 크기라 무방. 캐시 히트 확인.
- 기존 `SelfTest` 기대값(카드 관련 2600줄 부근)을 새 디자인에 맞게 갱신하되 검사 수는 줄이지 않는다.

## 결과 (2026-12-27)
- **구현 파일**: `Sources/MSolitaire/CardArt.swift`(CardCornerIndex v2·SuitArt·SVG 헬퍼) ·
  `CardFace.swift`(CardFaceGeometryCache·drawCardFace·pipLayout·drawTreasureMark) ·
  `CardCourt.swift`(SVG 경로 파서·코트 K/Q/J) · `CardBackArt.swift`(CardBackImage 비트맵 캐시·뒷면 8종) ·
  `Theme.swift`(Palette 카드 토큰 추가, 기존 JourneyView용 red/black/cardFace/cardLine 유지).
- **목업 대비 미세 조정**: 작은 무늬 중심 x 9.7 → 9.4(8♦ 첫 핍과 정확히 3.0pt). 4~6 핍 세로 여백 29 → 31
  (Georgia Bold `4` 글리프 bbox가 넓어 29면 대각 여백 2.87pt로 부족).
- **검증**: `swift test` 55/55 · `--selftest` 1087/1087 · `--bench` 보드 0.66ms·루트 7.43ms(예산 2.5/12ms) ·
  `--shots` 53장 · i18n 671:671(신규 키 0).
- **후속**: PR 머지 후 사용자 실기 확인. 릴리스·패키징은 사용자 지시 후.
