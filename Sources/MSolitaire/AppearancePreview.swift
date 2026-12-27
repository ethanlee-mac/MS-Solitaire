// AppearancePreview.swift — 설정 → 모양의 큰 실시간 미리보기.
//
// 선택한 탁자 위에 빈 자리 3개, 앞면 카드(K♥) 한 장, 뒷면 카드 한 장을 실제
// 렌더러로 그린다. 탁자·뒷면·앞면을 바꾸면 즉시 반영된다.

import SwiftUI
import MSolitaireKit

struct AppearancePreview: View {
    let table: String
    let back: String
    let face: String

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let theme = tableThemes[table] ?? tableThemes["green"]!
            let backTheme = backThemes[back] ?? backThemes["lattice"]!
            let faceStyle = CardFaceStyle(setting: face)

            let clip = Path(roundedRect: rect, cornerRadius: 10)
            var g = context
            g.clip(to: clip)
            // 보드와 같은 방사형 탁자 빛(위쪽 중앙에서 내려오는 빛).
            g.fill(Path(rect), with: .radialGradient(
                Gradient(colors: [theme.top, theme.bottom]),
                center: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.15),
                startRadius: 10,
                endRadius: max(rect.width, rect.height) * 0.95))

            // 위쪽 빈 자리 3개.
            let slotW = size.width * 0.145
            let slotH = slotW * 1.4
            let slotGap = slotW * 0.24
            let slotsW = slotW * 3 + slotGap * 2
            let slotX = (size.width - slotsW) / 2
            let slotY = size.height * 0.055
            for index in 0..<3 {
                let slot = CGRect(x: slotX + CGFloat(index) * (slotW + slotGap),
                                  y: slotY, width: slotW, height: slotH)
                let path = Path(roundedRect: slot, cornerRadius: slotW * 0.12)
                g.fill(path, with: .color(theme.slotFill))
                g.stroke(path, with: .color(theme.slotLine), lineWidth: 1.4)
            }

            // 아래쪽 앞면·뒷면 카드(실제 카드 비율).
            let cardH = size.height * 0.60
            let cardW = cardH * Metrics.cardW / Metrics.cardH
            let gap: CGFloat = 8
            let cardsW = cardW * 2 + gap
            let cardsX = (size.width - cardsW) / 2
            let cardsY = size.height - cardH - size.height * 0.05
            let faceRect = CGRect(x: cardsX, y: cardsY, width: cardW, height: cardH)
            let backRect = CGRect(x: cardsX + cardW + gap, y: cardsY,
                                  width: cardW, height: cardH)

            let shadow = Path(roundedRect: faceRect.offsetBy(dx: 0, dy: 2),
                              cornerRadius: Metrics.cardRadius)
            g.fill(shadow, with: .color(Color.black.opacity(0.22)))
            let shadowBack = Path(roundedRect: backRect.offsetBy(dx: 0, dy: 2),
                                  cornerRadius: Metrics.cardRadius)
            g.fill(shadowBack, with: .color(Color.black.opacity(0.22)))

            drawCardFace(&g, card: Card(id: 0, suit: .hearts, rank: .king),
                         rect: faceRect, style: faceStyle)
            drawCardBackVector(&g, rect: backRect, style: back, theme: backTheme)
        }
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(Color.white.opacity(0.16), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
