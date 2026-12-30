// CardFaceImage.swift — 카드 앞면(클래식·레터프레스·아틀리에)을 비트맵으로 한 번 구워 캐시한다.
//
// 실제 창의 Canvas는 벡터 경로를 타일 단위로 래스터화한다. 뒷면(`CardBackImage`)처럼
// 앞면도 도형을 매 프레임 Canvas가 직접 채우게 두면, 복잡한 다중 하위 경로(스페이드
// 머리+줄기)의 일부가 다른 위치에서 깨져 나타났다(5♠ 가운데 핍의 윗머리가 위로 솟은
// 두 세로 막대와 가운데 마름모로 바뀌고 나머지는 그대로). 보드·드래그·애니메이션·
// 설정 미리보기 모두 완성된 CGImage 한 장으로 바꿔 그 래스터화 경로 자체를 없앤다.

import SwiftUI
import MSolitaireKit

@MainActor
enum CardFaceImage {
    private static var cache: [String: CGImage] = [:]

    /// 카드 한 장을 굽는 배율. 창 배율(1x·2x)과 보드 스케일을 모두 덮도록 3x로 고정해
    /// 캐시 키가 화면 배율에 따라 늘어나지 않게 한다(80×112 → 240×336px).
    static let rasterScale: CGFloat = 3

    private static func key(style: CardFaceStyle, card: Card, treasure: Bool) -> String {
        "\(style.rawValue)|\(card.suit.rawValue)|\(card.rank.rawValue)|\(treasure ? 1 : 0)"
    }

    /// 이미 구워 둔 비트맵만 찾는다. 없으면 nil(그리기를 유발하지 않는다).
    static func cached(style: CardFaceStyle, card: Card, treasure: Bool = false) -> CGImage? {
        cache[key(style: style, card: card, treasure: treasure)]
    }

    static func image(style: CardFaceStyle, card: Card, treasure: Bool = false) -> CGImage? {
        let key = key(style: style, card: card, treasure: treasure)
        if let hit = cache[key] { return hit }

        let size = Metrics.cardSize
        let content = Canvas { context, canvasSize in
            var ctx = context
            drawCardFaceVector(&ctx, card: card,
                               rect: CGRect(origin: .zero, size: canvasSize),
                               style: style, treasure: treasure)
        }
        .frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: content)
        renderer.scale = rasterScale
        renderer.isOpaque = false
        guard let image = renderer.cgImage else { return nil }
        cache[key] = image
        return image
    }

    /// 자체 검사용: 캐시에 올라간 앞면 비트맵 수.
    static func cachedCount() -> Int { cache.count }

    /// 자체 검사용: 캐시를 비운다.
    static func clearCache() { cache.removeAll() }
}
