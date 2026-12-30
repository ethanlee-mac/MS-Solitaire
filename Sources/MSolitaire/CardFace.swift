// CardFace.swift — 카드 앞면(letterpress v2)의 기하 캐시와 그리기.
//
// 카드 표준 크기(80×112, 원점 0,0)로 경로를 한 번 만들어 두고 rect로 변환해 그린다.
// 그리기 순서(목업 `card-mockup-v2.html`): 종이 그라디언트 → 테두리 → 골드 헤어라인
// → 몸통(에이스·핍·코트) → 코너 인덱스(맨 위). 보물 표시는 맨 마지막.

import SwiftUI
import AppKit
import CoreText
import MSolitaireKit

/// 카드 앞면의 무늬·핍·코트 경로를 카드 표준 크기로 캐시한다.
struct CardFaceGeometry {
    let size: CGSize
    let rankTop: Path
    let rankBottom: Path
    let suitTop: Path
    let suitBottom: Path
    let isAce: Bool
    let isCourt: Bool
    let pips: Path
    let widePips: Path
    let aceInkRing: Path
    let aceGoldRing: Path
    let aceDiamonds: Path
    let aceSuit: Path
    let courtFaintSuit: Path
    let courtOps: [CourtOp]
    let wideRankTop: Path
    let wideRankBottom: Path
    let wideSuitTop: Path
    let wideSuitBottom: Path
}

enum CardFaceGeometryCache {
    private struct Glyph {
        let path: Path
        let bounds: CGRect
        /// 글리프 진행 폭(세로 인덱스의 오른쪽 무늬 위치 계산에 쓴다).
        let advance: CGFloat
    }

    private final class Storage: @unchecked Sendable {
        let lock = NSLock()
        var geometry: [Int: CardFaceGeometry] = [:]
        var glyphs: [Int: Glyph] = [:]
        var wideGlyphs: [Int: Glyph] = [:]
    }

    private static let storage = Storage()

    /// 랭크 글리프(Georgia Bold, 기준선 방식)를 CoreText Path로 만든다.
    private static func makeRankGlyph(_ rank: Rank, fontSize: CGFloat,
                                      origin: CGPoint) -> Glyph {
        let font: NSFont = NSFont(name: CardCornerIndex.fontName, size: fontSize)
            ?? NSFont.systemFont(ofSize: fontSize, weight: .bold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: rank.label, attributes: attributes))
        let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        var path = Path()
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            for i in 0..<count {
                guard let cgPath = CTFontCreatePathForGlyph(font as CTFont, glyphs[i], nil) else {
                    continue
                }
                // CoreText는 y가 위로, 카드는 y가 아래로 증가한다. 기준선을 origin에 맞춘다.
                let transform = CGAffineTransform(
                    a: 1, b: 0, c: 0, d: -1,
                    tx: origin.x + positions[i].x,
                    ty: origin.y - positions[i].y)
                path.addPath(Path(cgPath), transform: transform)
            }
        }
        return Glyph(path: path, bounds: path.cgPath.boundingBoxOfPath, advance: advance)
    }

    static func rankGlyph(_ rank: Rank) -> (path: Path, bounds: CGRect) {
        storage.lock.lock()
        if let hit = storage.glyphs[rank.rawValue] {
            storage.lock.unlock()
            return (hit.path, hit.bounds)
        }
        storage.lock.unlock()
        let glyph = makeRankGlyph(rank, fontSize: CardCornerIndex.fontSize,
                                  origin: CardCornerIndex.rankOrigin)
        storage.lock.lock()
        storage.glyphs[rank.rawValue] = glyph
        storage.lock.unlock()
        return (glyph.path, glyph.bounds)
    }

    static func rankGlyphBounds(_ rank: Rank) -> CGRect {
        rankGlyph(rank).bounds
    }

    private static func wideGlyph(_ rank: Rank) -> Glyph {
        storage.lock.lock()
        if let hit = storage.wideGlyphs[rank.rawValue] {
            storage.lock.unlock()
            return hit
        }
        storage.lock.unlock()
        let glyph = makeRankGlyph(rank, fontSize: CardCornerIndexWide.fontSize,
                                  origin: CardCornerIndexWide.rankOrigin)
        storage.lock.lock()
        if let hit = storage.wideGlyphs[rank.rawValue] {
            storage.lock.unlock()
            return hit
        }
        storage.wideGlyphs[rank.rawValue] = glyph
        storage.lock.unlock()
        return glyph
    }

    static func wideRankBounds(_ rank: Rank) -> CGRect {
        wideGlyph(rank).bounds
    }

    static func wideSuitCenterX(_ rank: Rank) -> CGFloat {
        let glyph = wideGlyph(rank)
        return CardCornerIndexWide.rankOrigin.x + glyph.advance
            + CardCornerIndexWide.suitGap + CardCornerIndexWide.suitSize / 2
    }

    private static func build(rank: Rank, suit: Suit, glyph: Glyph) -> CardFaceGeometry {
        let size = CGSize(width: Metrics.cardW, height: Metrics.cardH)
        let rect = CGRect(origin: .zero, size: size)

        let suitTop = suitPath(suit, cx: CardCornerIndex.suitCenter.x,
                               cy: CardCornerIndex.suitCenter.y,
                               size: CardCornerIndex.suitSize) ?? Path()
        let bottom = CardCornerIndex.bottomTransform
        let wide = wideGlyph(rank)
        let wideSuit = suitPath(suit, cx: wideSuitCenterX(rank),
                                cy: CardCornerIndexWide.suitCenterY,
                                size: CardCornerIndexWide.suitSize) ?? Path()

        let isAce = rank == .ace
        let isCourt = rank.rawValue > 10

        var pips = Path()
        var widePips = Path()
        var aceInkRing = Path(), aceGoldRing = Path(), aceDiamonds = Path(), aceSuit = Path()
        var courtFaintSuit = Path()
        var courtOps: [CourtOp] = []

        if isAce {
            aceInkRing = Path(ellipseIn: CGRect(x: 40 - 24.6, y: 56 - 24.6,
                                                width: 49.2, height: 49.2))
            aceGoldRing = Path(ellipseIn: CGRect(x: 40 - 21.6, y: 56 - 21.6,
                                                 width: 43.2, height: 43.2))
            for (x, y, half) in [(CGFloat(40), CGFloat(27), CGFloat(1.5)),
                                 (CGFloat(40), CGFloat(85), CGFloat(1.5)),
                                 (CGFloat(27), CGFloat(56), CGFloat(1.2)),
                                 (CGFloat(53), CGFloat(56), CGFloat(1.2))] {
                aceDiamonds.addPath(courtDiamond(cx: x, cy: y, half: half))
            }
            aceSuit = suitPath(suit, cx: 40, cy: 56, size: 38) ?? Path()
        } else if isCourt {
            let upright = CourtArt.ops(rank: rank, suit: suit).map { op in
                CourtOp(scaledAboutCenter(op.path, scale: 0.95), op.paint,
                        opacity: op.opacity, roundCap: op.roundCap)
            }
            let reversed = upright.map { op in
                CourtOp(rotated180AboutCenter(op.path), op.paint,
                        opacity: op.opacity, roundCap: op.roundCap)
            }
            courtOps = upright + reversed
            courtFaintSuit = suitPath(suit, cx: 40, cy: 56, size: 34) ?? Path()
        } else {
            let layout = pipLayout(rank: rank, in: rect)
            for point in layout.centers {
                if let pip = suitPath(suit, cx: point.x, cy: point.y, size: layout.size) {
                    pips.addPath(pip)
                }
            }
            // 가로 인덱스(B)는 2·3·4~6에서 첫 핍을 조금 더 안쪽으로 내려 여백을 지킨다.
            let wideLayout = pipLayout(rank: rank, in: rect, horizontal: true)
            for point in wideLayout.centers {
                if let pip = suitPath(suit, cx: point.x, cy: point.y, size: wideLayout.size) {
                    widePips.addPath(pip)
                }
            }
        }

        return CardFaceGeometry(
            size: size,
            rankTop: glyph.path,
            rankBottom: glyph.path.applying(bottom),
            suitTop: suitTop,
            suitBottom: suitTop.applying(bottom),
            isAce: isAce,
            isCourt: isCourt,
            pips: pips,
            widePips: widePips,
            aceInkRing: aceInkRing,
            aceGoldRing: aceGoldRing,
            aceDiamonds: aceDiamonds,
            aceSuit: aceSuit,
            courtFaintSuit: courtFaintSuit,
            courtOps: courtOps,
            wideRankTop: wide.path,
            wideRankBottom: wide.path.applying(bottom),
            wideSuitTop: wideSuit,
            wideSuitBottom: wideSuit.applying(bottom))
    }

    static func geometry(rank: Rank, suit: Suit) -> CardFaceGeometry {
        let key = rank.rawValue * 4 + suit.rawValue
        storage.lock.lock()
        if let hit = storage.geometry[key] {
            storage.lock.unlock()
            return hit
        }
        storage.lock.unlock()

        let glyph = rankGlyph(rank)
        let built = build(rank: rank, suit: suit,
                          glyph: Glyph(path: glyph.path, bounds: glyph.bounds, advance: 0))

        storage.lock.lock()
        if let hit = storage.geometry[key] {
            storage.lock.unlock()
            return hit
        }
        storage.geometry[key] = built
        storage.lock.unlock()
        return built
    }

    /// 자체 검사용: 캐시에 올라간 앞면 기하 개수.
    static func cachedGeometryCount() -> Int {
        storage.lock.lock()
        defer { storage.lock.unlock() }
        return storage.geometry.count
    }
}

private func drawCourtOps(_ ops: [CourtOp], in ctx: inout GraphicsContext, ink: Color) {
    for op in ops {
        let style = StrokeStyle(lineWidth: 1, lineCap: op.roundCap ? .round : .butt)
        switch op.paint {
        case .inkFill:
            ctx.fill(op.path, with: .color(ink.opacity(op.opacity)))
        case .inkStroke(let width):
            var s = style; s.lineWidth = width
            ctx.stroke(op.path, with: .color(ink.opacity(op.opacity)), style: s)
        case .goldFill:
            ctx.fill(op.path, with: .color(Palette.cardGold.opacity(op.opacity)))
        case .goldStroke(let width):
            var s = style; s.lineWidth = width
            ctx.stroke(op.path, with: .color(Palette.cardGold.opacity(op.opacity)), style: s)
        case .paperFill:
            ctx.fill(op.path, with: .color(Palette.cardPaper.opacity(op.opacity)))
        case .paperStroke(let width):
            var s = style; s.lineWidth = width
            ctx.stroke(op.path, with: .color(Palette.cardPaper.opacity(op.opacity)), style: s)
        }
    }
}

func drawLetterpressCardFace(_ ctx: inout GraphicsContext, card: Card, rect: CGRect,
                             horizontal: Bool, treasure: Bool = false) {
    let color = card.isRed ? Palette.cardRed : Palette.cardInk
    let geometry = CardFaceGeometryCache.geometry(rank: card.rank, suit: card.suit)

    var g = ctx
    g.translateBy(x: rect.minX, y: rect.minY)
    g.scaleBy(x: rect.width / geometry.size.width, y: rect.height / geometry.size.height)

    let standard = CGRect(origin: .zero, size: geometry.size)
    let outer = Path(roundedRect: standard.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 7)
    g.fill(outer, with: .linearGradient(
        Gradient(stops: [
            .init(color: Palette.cardPaperTop, location: 0),
            .init(color: Palette.cardPaper, location: 0.55),
            .init(color: Palette.cardPaperBottom, location: 1),
        ]),
        startPoint: CGPoint(x: 40, y: 0),
        endPoint: CGPoint(x: 40, y: 112)))
    g.stroke(outer, with: .color(Palette.cardBorder), lineWidth: 1)

    let hairline = Path(roundedRect: standard.insetBy(dx: CardCornerIndex.hairlineInset,
                                                      dy: CardCornerIndex.hairlineInset),
                        cornerRadius: CardCornerIndex.hairlineRadius)
    g.stroke(hairline, with: .color(Palette.cardHairline), lineWidth: 0.75)

    if geometry.isAce {
        g.stroke(geometry.aceInkRing, with: .color(color.opacity(0.30)), lineWidth: 0.5)
        g.stroke(geometry.aceGoldRing, with: .color(Palette.cardGold.opacity(0.9)), lineWidth: 0.6)
        g.fill(geometry.aceDiamonds, with: .color(Palette.cardGold.opacity(0.9)))
        g.fill(geometry.aceSuit, with: .color(color))
    } else if geometry.isCourt {
        let frame = Path(roundedRect: CGRect(x: 15.4, y: 15, width: 49.2, height: 82),
                         cornerRadius: 4.5)
        g.fill(frame, with: .color(Palette.cardPaper))
        g.stroke(frame, with: .color(color), lineWidth: 1)
        let goldFrame = Path(roundedRect: CGRect(x: 17.3, y: 16.9, width: 45.4, height: 78.2),
                             cornerRadius: 3.3)
        g.stroke(goldFrame, with: .color(Palette.cardGold.opacity(0.9)), lineWidth: 0.55)

        var clipped = g
        clipped.clip(to: frame)
        clipped.fill(geometry.courtFaintSuit, with: .color(color.opacity(0.06)))
        drawCourtOps(geometry.courtOps, in: &clipped, ink: color)
        clipped.fill(courtDiamond(cx: 40, cy: 56, half: 2.5), with: .color(Palette.cardGold))
    } else {
        // 핍은 카드마다 한 Path로 합쳐 한 번만 채운다.
        g.fill(horizontal ? geometry.widePips : geometry.pips, with: .color(color))
    }

    // 코너 인덱스: 맨 위에 그린다. A안은 세로(랭크 위·무늬 아래), B안은 가로(랭크 왼쪽·무늬 오른쪽).
    if horizontal {
        g.fill(geometry.wideRankTop, with: .color(color))
        g.fill(geometry.wideSuitTop, with: .color(color))
        g.fill(geometry.wideRankBottom, with: .color(color))
        g.fill(geometry.wideSuitBottom, with: .color(color))
    } else {
        g.fill(geometry.rankTop, with: .color(color))
        g.fill(geometry.suitTop, with: .color(color))
        g.fill(geometry.rankBottom, with: .color(color))
        g.fill(geometry.suitBottom, with: .color(color))
    }

    if treasure { drawTreasureMark(&g, rect: standard) }
}

/// 카드 앞면을 선택한 스타일로 그린다.
///
/// 실제 창에서는 Canvas가 벡터 경로를 타일 단위로 래스터화하면서 스페이드 핍의
/// 일부가 깨졌다. `CardFaceImage`가 미리 구운 비트맵을 한 장 그려 그 경로를 없앤다.
@MainActor
func drawCardFace(_ ctx: inout GraphicsContext, card: Card, rect: CGRect,
                  style: CardFaceStyle = .classic, treasure: Bool = false) {
    if let image = CardFaceImage.image(style: style, card: card, treasure: treasure) {
        ctx.draw(Image(decorative: image, scale: 1, orientation: .up), in: rect)
        return
    }
    drawCardFaceVector(&ctx, card: card, rect: rect, style: style, treasure: treasure)
}

/// 벡터 경로로 직접 그리는 앞면(비트맵 생성·자체 검사용).
func drawCardFaceVector(_ ctx: inout GraphicsContext, card: Card, rect: CGRect,
                        style: CardFaceStyle = .classic, treasure: Bool = false) {
    switch style {
    case .classic:
        drawClassicCardFace(&ctx, card: card, rect: rect, treasure: treasure)
    case .letterpress:
        drawLetterpressCardFace(&ctx, card: card, rect: rect, horizontal: false, treasure: treasure)
    case .letterpressHorizontal:
        drawLetterpressCardFace(&ctx, card: card, rect: rect, horizontal: true, treasure: treasure)
    case .atelier:
        drawAtelierCardFaceVector(&ctx, card: card, rect: rect, treasure: treasure)
    }
}

/// 오늘의 보물 카드 표시: 금테 + 왼쪽 아래 작은 별.
/// 카드 정보(무늬·랭크)를 가리지 않도록 테두리와 빈 모서리만 쓴다.
func drawTreasureMark(_ ctx: inout GraphicsContext, rect: CGRect) {
    let ring = cardRect(rect.insetBy(dx: 1.5, dy: 1.5))
    ctx.stroke(ring, with: .color(Palette.treasure), lineWidth: 2)

    let cx = rect.minX + 11, cy = rect.maxY - 11
    let s: CGFloat = 4.5
    let star = Path { path in
        path.move(to: CGPoint(x: cx, y: cy - s))
        path.addQuadCurve(to: CGPoint(x: cx + s, y: cy),
                          control: CGPoint(x: cx + 1, y: cy - 1))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy + s),
                          control: CGPoint(x: cx + 1, y: cy + 1))
        path.addQuadCurve(to: CGPoint(x: cx - s, y: cy),
                          control: CGPoint(x: cx - 1, y: cy + 1))
        path.addQuadCurve(to: CGPoint(x: cx, y: cy - s),
                          control: CGPoint(x: cx - 1, y: cy - 1))
        path.closeSubpath()
    }
    ctx.fill(star, with: .color(Palette.treasure))
}

/// 카드 가운데 핍의 중심과 크기. 그리기와 자체 검사가 같은 값을 쓴다.
///
/// 모든 랭크에서 첫 핍이 코너 인덱스(랭크 글리프 실제 bbox + 작은 무늬 10.2pt)와
/// 최소 3pt(`CardCornerIndex.minClearance`) 떨어지도록 여백을 정한다.
/// - 4~6: 핍 20pt·여백 29×31 → 첫 핍이 (19, 21)에서 시작. 목업은 세로 29지만
///   Georgia Bold `4`의 실제 글리프 bbox가 넓어 29면 대각 여백이 2.9pt로 모자란다.
/// - 7~10: 핍 15/14pt·가로 25·세로 32 → 첫 핍이 (17.5, 25)에서 시작(무늬와 3pt).
func pipLayout(rank: Rank, in rect: CGRect,
               horizontal: Bool = false) -> (centers: [CGPoint], size: CGFloat) {
    guard rank.rawValue <= 10, let table = pips[rank.rawValue] else { return ([], 0) }
    let size = pipSize[rank.rawValue] ?? 20
    let inset: CGFloat
    let insetY: CGFloat
    switch rank.rawValue {
    case 7...10:
        inset = 25
        insetY = 32
    case 4...6:
        inset = 29
        insetY = horizontal ? 32 : 31
    default:
        inset = 26
        // 가로 인덱스(B)의 무늬가 2·3의 위쪽 핍과 bbox로 겹치지 않게 8pt 내린다.
        insetY = horizontal && (rank.rawValue == 2 || rank.rawValue == 3) ? 34 : 26
    }
    let ax0 = rect.minX + inset, ay0 = rect.minY + insetY
    let ax1 = rect.maxX - inset, ay1 = rect.maxY - insetY
    return (table.map {
        CGPoint(x: ax0 + (ax1 - ax0) * $0.0, y: ay0 + (ay1 - ay0) * $0.1)
    }, size)
}
