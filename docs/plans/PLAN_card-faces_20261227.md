# PLAN — 카드 앞면 스타일 3종 + 설정 미리보기 확대 (2026-12-27)

> 작성: 2026-12-27 · 상태: 완료 · 요청: "카드 앞면 3종 선택 + 설정 모양 미리보기 확대"
> 위치: `docs/plans/PLAN_card-faces_20261227.md`
> 이전: `PLAN_card-art_20261227.md`(letterpress v2 단일 앞면)

## 변경 1줄
카드 앞면을 **3종(클래식·레터프레스 세로·레터프레스 가로)** 에서 자유롭게 고를 수 있게 하고(기본 클래식),
설정 → 모양의 탁자·카드 뒷면·카드 앞면 미리보기 썸네일을 실제 모습이 보이는 크기로 키운다.

## 영향 3줄
- **참조 지점**: `SettingsView.swift`(모양 섹션) · `GameController.swift` `AppSettings`(face 저장) · `CardFace.swift`(그리기 분기) ·
  `CardArt.swift`(클래식 상수) · `BoardView.swift`(drawCardFace 호출) · `Theme.swift`(TableSwatch·BackPreview) ·
  `SelfTest.swift`(checkCardArt·샷) · `Localizable.strings`(en/ko) · `docs/DESIGN.md` §2 · `docs/CHANGELOG.md` ·
  `README.md`/`README.ko.md`.
- **규칙·수치 정본**: 앞면 3종은 해금 없이 자유 선택(별 클럽 보상 아님). 기본 `face = "classic"`.
  클래식은 `d2d4bb4`(`CardArt.swift`) 렌더를 복원, 레터프레스 A는 현행 `CardFace.swift`, B는 목업 v2 B안(가로 인덱스).
  기존 `settings.json`에 `face` 키가 없으면 클래식으로 읽는다(`decodeIfPresent`).
- **예외**: 별 클럽 보상·탁자/뒷면 해금 규칙 무변경. 새 UI 문구 키 4개 추가(en/ko 동시).

## 구현 결과 (완료)
1. `CardFaceStyle`(`classic`/`letterpress`/`letterpressHorizontal`) + `AppSettings.face`(기본 classic·기존 설정 호환).
2. `CardFace.swift` 스타일 분기 + `CardArt.swift` 가로(B) 인덱스·핍 + `CardFaceClassic.swift` 클래식 복원(전용 캐시 52장).
3. `AppearancePreview.swift`(224×164) + `SettingsView.swift` 모양 섹션 재구성 + `BoardView.swift` 4개 호출부 스타일 전달.
4. `SelfTest.swift` 3종 렌더 구분·클래식 여백·가로 여백/스트립·캐시·설정 호환·샷 `card-faces` 추가. i18n en/ko 4키(675:675).
5. 검증: `swift test` 55/55 · `--selftest` 1132/1132 · `--shots` 54장 · `--bench` board 1.39ms/root 8.10ms/mem 62.5MB.
6. 문서: `docs/DESIGN.md` · `docs/CHANGELOG.md` · `README(en/ko)` 갱신. 사용자 실기 확인 대기.
