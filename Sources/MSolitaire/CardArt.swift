// CardArt.swift — 카드 앞면·뒷면·빈 자리를 Canvas로 직접 그린다(이미지 파일 없음).

import SwiftUI
import AppKit
import MSolitaireKit

enum CardFonts {
    static let corner = Font.system(size: CardCornerIndex.fontSize, weight: .bold)
    static let court = Font.system(size: 30, weight: .bold)
}

/// 카드 모서리 인덱스(랭크 숫자 + 작은 무늬)의 기준 좌표와 점유 영역.
/// 그리기와 핍 배치·자체 검사가 모두 이 값을 쓴다.
enum CardCornerIndex {
    static let fontSize: CGFloat = 13
    static let rankOrigin = CGPoint(x: 7, y: 5)
    static let suitCenter = CGPoint(x: 9, y: 26.5)
    static let suitSize: CGFloat = 9
    /// 코너 인덱스와 핍 사이에 반드시 비워야 하는 최소 여백(pt).
    static let minClearance: CGFloat = 3

    /// 랭크 라벨이 실제로 차지하는 사각형. `10`처럼 두 자리 숫자의 폭까지 반영한다.
    static func rankRect(_ rank: Rank, in rect: CGRect) -> CGRect {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
        let size = (rank.label as NSString).size(withAttributes: [.font: font])
        return CGRect(x: rect.minX + rankOrigin.x, y: rect.minY + rankOrigin.y,
                      width: size.width, height: size.height)
    }

    /// 모서리 작은 무늬가 차지하는 정사각형(모든 무늬 글리프의 단위 bbox는 ±0.5).
    static func suitRect(in rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + suitCenter.x - suitSize / 2,
               y: rect.minY + suitCenter.y - suitSize / 2,
               width: suitSize, height: suitSize)
    }

    /// 반대편(오른쪽 아래) 모서리로 180° 뒤집은 사각형.
    static func mirrored(_ box: CGRect, in rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + rect.maxX - box.maxX,
               y: rect.minY + rect.maxY - box.maxY,
               width: box.width, height: box.height)
    }
}

// MARK: - 곡선을 미리 잘게 펴기
//
// Canvas는 경로를 그릴 때 곡선을 화면 배율에 맞춰 내부에서 다시 폴리라인으로
// 편다. 이때 가장자리의 안티에일리어싱과 내부 삼각형의 편차가 남으면, 곡선을
// 따라 **가장자리 안쪽으로 1~4px짜리 흰 틈**이 생긴다. 참고 PNG(ImageRenderer)와
// 창을 크게 띄운 표본에서는 재현되지 않고 실제 창에서만, 그것도 위치(서브픽셀
// 위상)에 따라 나타났다. 원인은 그리기 단계이므로, 곡선을 단위(0~1) 공간에서
// 미리 촘촘한 폴리라인으로 펴 두면 렌더러가 편차를 만들 여지가 사라진다.
// (20pt 핍 기준 남는 오차는 0.01px 수준이다.)

private let curveSegments = 16
private let circleSegments = 40

private func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
}

private func addQuadLines(_ path: inout Path, from p0: CGPoint, control c: CGPoint,
                          to p1: CGPoint, segments: Int = curveSegments) {
    for i in 1...segments {
        let t = CGFloat(i) / CGFloat(segments)
        path.addLine(to: lerp(lerp(p0, c, t), lerp(c, p1, t), t))
    }
}

private func addCubicLines(_ path: inout Path, from p0: CGPoint, control1 c1: CGPoint,
                           control2 c2: CGPoint, to p1: CGPoint,
                           segments: Int = curveSegments) {
    for i in 1...segments {
        let t = CGFloat(i) / CGFloat(segments)
        let a = lerp(p0, c1, t), b = lerp(c1, c2, t), c = lerp(c2, p1, t)
        path.addLine(to: lerp(lerp(a, b, t), lerp(b, c, t), t))
    }
}

/// 원도 곡선 대신 다각형으로 만든다. 원호 렌더링에 남는 틈을 피한다.
private func polygonCircle(cx: CGFloat, cy: CGFloat, r: CGFloat) -> Path {
    var path = Path()
    for i in 0..<circleSegments {
        let angle = CGFloat(i) / CGFloat(circleSegments) * 2 * .pi
        let point = CGPoint(x: cx + r * cos(angle), y: cy + r * sin(angle))
        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    path.closeSubpath()
    return path
}

func smoothClosedPath(_ points: [CGPoint]) -> Path {
    var path = Path()
    let n = points.count
    guard n >= 3 else { return path }
    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
    var current = mid(points[n - 1], points[0])
    path.move(to: current)
    for i in 0..<n {
        let end = mid(points[i], points[(i + 1) % n])
        addQuadLines(&path, from: current, control: points[i], to: end)
        current = end
    }
    path.closeSubpath()
    return path
}

/// 무늬 한 벌을 원점·크기 1 기준으로 **한 번만** 만들어 둔다.
///
/// 스페이드·클럽은 머리와 줄기를 각각 따로 채우면 두 도형이 만나는 경계에
/// 가는 틈(밝은 선)이 생길 수 있다. 실제 창에서는 캔버스가 타일로 래스터화되며
/// 이 틈이 "핍 가운데 둥근 테두리"처럼 보였다. 그래서 두 도형을 합집합으로
/// 합쳐 **한 개의 닫힌 경로**로 채운다. 합집합은 시작할 때 한 번만 계산한다.
enum SuitArt {
    static let paths: [Suit: Path] = {
        var map: [Suit: Path] = [:]
        map[.diamonds] = diamondPath()
        map[.hearts] = smoothClosedPath([
            CGPoint(x: 0, y: 0.45),
            CGPoint(x: -0.50, y: 0.00), CGPoint(x: -0.45, y: -0.30),
            CGPoint(x: -0.18, y: -0.34), CGPoint(x: 0, y: -0.12),
            CGPoint(x: 0.18, y: -0.34), CGPoint(x: 0.45, y: -0.30),
            CGPoint(x: 0.50, y: 0.00),
        ])
        map[.spades] = spadePath()
        map[.clubs] = clubPath()
        return map
    }()

    /// 마름모(♦). 꼭짓점 4개를 곡선으로 이으면 원과 구분되지 않아(면적비 0.73),
    /// 꼭짓점은 뾰족하게 두고 변만 살짝 볼록하게 휜다. 면적비 ≈0.55.
    static func diamondPath() -> Path {
        let top = CGPoint(x: 0, y: -0.5), right = CGPoint(x: 0.5, y: 0)
        let bottom = CGPoint(x: 0, y: 0.5), left = CGPoint(x: -0.5, y: 0)
        var path = Path()
        path.move(to: top)
        addQuadLines(&path, from: top, control: CGPoint(x: 0.18, y: -0.18), to: right)
        addQuadLines(&path, from: right, control: CGPoint(x: 0.18, y: 0.18), to: bottom)
        addQuadLines(&path, from: bottom, control: CGPoint(x: -0.18, y: 0.18), to: left)
        addQuadLines(&path, from: left, control: CGPoint(x: -0.18, y: -0.18), to: top)
        path.closeSubpath()
        return path
    }

    private static func spadeHead() -> Path {
        let top = CGPoint(x: 0, y: -0.50)
        var head = Path()
        head.move(to: top)
        addCubicLines(&head, from: top, control1: CGPoint(x: 0.12, y: -0.34),
                      control2: CGPoint(x: 0.46, y: -0.13), to: CGPoint(x: 0.46, y: 0.03))
        addCubicLines(&head, from: CGPoint(x: 0.46, y: 0.03),
                      control1: CGPoint(x: 0.46, y: 0.24),
                      control2: CGPoint(x: 0.18, y: 0.22), to: CGPoint(x: 0, y: 0.11))
        addCubicLines(&head, from: CGPoint(x: 0, y: 0.11),
                      control1: CGPoint(x: -0.18, y: 0.22),
                      control2: CGPoint(x: -0.46, y: 0.24), to: CGPoint(x: -0.46, y: 0.03))
        addCubicLines(&head, from: CGPoint(x: -0.46, y: 0.03),
                      control1: CGPoint(x: -0.46, y: -0.13),
                      control2: CGPoint(x: -0.12, y: -0.34), to: top)
        head.closeSubpath()
        return head
    }

    private static func stem(halfTop: CGFloat, halfBottom: CGFloat,
                             top: CGFloat, bottom: CGFloat,
                             bulge: CGFloat, flare: CGFloat = 0) -> Path {
        var stem = Path()
        stem.move(to: CGPoint(x: -halfTop, y: top))
        stem.addLine(to: CGPoint(x: halfTop, y: top))
        if flare > 0 {
            // 옆선을 바깥으로 부풀린다. 아래 원의 가장자리와 스치는 높이에서
            // 폭이 모자라면 그 사이에 1px 흰 구멍이 남기 때문이다.
            addQuadLines(&stem, from: CGPoint(x: halfTop, y: top),
                         control: CGPoint(x: halfBottom + flare, y: (top + bottom) / 2),
                         to: CGPoint(x: halfBottom, y: bottom))
        } else {
            stem.addLine(to: CGPoint(x: halfBottom, y: bottom))
        }
        addQuadLines(&stem, from: CGPoint(x: halfBottom, y: bottom),
                     control: CGPoint(x: 0, y: bulge), to: CGPoint(x: -halfBottom, y: bottom))
        if flare > 0 {
            addQuadLines(&stem, from: CGPoint(x: -halfBottom, y: bottom),
                         control: CGPoint(x: -(halfBottom + flare), y: (top + bottom) / 2),
                         to: CGPoint(x: -halfTop, y: top))
        } else {
            stem.addLine(to: CGPoint(x: -halfTop, y: top))
        }
        stem.closeSubpath()
        return stem
    }

    private static func spadePath() -> Path {
        // 머리와 줄기를 **한 Path의 두 하위 경로**로 넣고 한 번에 채운다.
        // 두 도형이 넉넉히 겹치므로(줄기 꼭대기 -0.12) 이음매가 생기지 않고,
        // 불리언 합집합과 달리 래스터화(타일·배율)에 따라 구멍이 생기지 않는다.
        var path = spadeHead()
        path.addPath(stem(halfTop: 0.15, halfBottom: 0.20,
                          top: -0.12, bottom: 0.48, bulge: 0.36))
        return path
    }

    private static func clubPath() -> Path {
        let r: CGFloat = 0.23
        // 세 원과 줄기를 한 Path에 담는다. 모두 같은 방향(시계)으로 감기므로
        // 0이 아닌 채움 규칙에서 겹친 부분이 그대로 채워진다(합집합과 같은 결과).
        var path = Path()
        for (dx, dy) in [(0.0, -0.21), (-0.27, 0.10), (0.27, 0.10)] {
            path.addPath(polygonCircle(cx: dx, cy: dy, r: r))
        }
        // 줄기 꼭대기를 위 원 안쪽(-0.06)까지 올리고, 옆선은 살짝 부풀린다.
        // 아래 두 원의 가장자리는 y≈0.31에서 줄기 변과 스치는데, 곧은 변이면
        // 그 사이에 0.5px도 안 되는 틈이 남아 확대 화면에서 1px 흰 구멍이 된다.
        path.addPath(stem(halfTop: 0.15, halfBottom: 0.20,
                          top: -0.06, bottom: 0.48, bulge: 0.37, flare: 0.035))
        return path
    }
}

/// 무늬 글리프를 **절대 좌표 Path**로 만든다.
///
/// 예전에는 `ctx.translateBy` + `ctx.scaleBy` 후 단위 Path를 채웠다. 그러면
/// 글리프마다 변환된 CTM으로 따로 래스터화되고, 실제 창(Canvas 타일 + 2x 백킹 +
/// 보드 스케일)에서는 채움 경계가 타일/픽셀 격자에 스냅되며 글리프 bbox 밖으로
/// 1px 남는 잉크가 생겼다(4♦ 상단 핍의 세로 막대). 변환을 Path에 미리 적용해
/// 두면 그리기 상태가 글리프마다 달라지지 않고, 여러 글리프를 한 Path로 합쳐
/// 한 번에 채울 수 있다(`SuitArt`의 스페이드·클럽 합치기와 같은 이유).
func suitPath(_ suit: Suit, cx: CGFloat, cy: CGFloat, size: CGFloat) -> Path? {
    guard let unit = SuitArt.paths[suit] else { return nil }
    let transform = CGAffineTransform(translationX: cx, y: cy).scaledBy(x: size, y: size)
    return unit.applying(transform)
}

func drawSuit(_ ctx: inout GraphicsContext, suit: Suit, cx: CGFloat, cy: CGFloat,
              size: CGFloat, color: Color) {
    guard let path = suitPath(suit, cx: cx, cy: cy, size: size) else { return }
    ctx.fill(path, with: .color(color))
}

func cardRect(_ rect: CGRect) -> Path {
    Path(roundedRect: rect, cornerRadius: Metrics.cardRadius)
}

func drawSlot(_ ctx: inout GraphicsContext, rect: CGRect, theme: TableTheme, symbol: String? = nil) {
    let path = cardRect(rect)
    ctx.fill(path, with: .color(theme.slotFill))
    ctx.stroke(path, with: .color(theme.slotLine), lineWidth: 2)
    if let symbol {
        ctx.draw(Text(symbol).font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(theme.slotLine.opacity(0.65)),
                 at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }
}

func drawHighlight(_ ctx: inout GraphicsContext, rect: CGRect, color: Color = Palette.accent,
                   lineWidth: CGFloat = 3) {
    let outer = rect.insetBy(dx: -2, dy: -2)
    ctx.stroke(Path(roundedRect: outer, cornerRadius: Metrics.cardRadius + 2),
               with: .color(color), lineWidth: lineWidth)
}

/// 카드 앞면의 무늬·핍 경로를 카드 표준 크기(원점 0,0)로 한 번 만들어 둔다.
/// 매 프레임 글리프마다 Path를 새로 만들지 않고 rect로 변환만 적용해 그린다.
struct CardFaceGeometry {
    let size: CGSize
    let cornerSuitTop: Path
    let cornerSuitBottom: Path
    let body: Path
    let centerSuit: Path?
    let isCourt: Bool
}

enum CardFaceGeometryCache {
    private final class Storage: @unchecked Sendable {
        private let lock = NSLock()
        private var cache: [Int: CardFaceGeometry] = [:]

        func geometry(rank: Rank, suit: Suit) -> CardFaceGeometry {
            // 카드 id와 같은 방식(rank.rawValue * 4 + suit.rawValue)으로 키를 만든다.
            let key = rank.rawValue * 4 + suit.rawValue
            lock.lock()
            defer { lock.unlock() }
            if let hit = cache[key] { return hit }

            let size = CGSize(width: Metrics.cardW, height: Metrics.cardH)
            let rect = CGRect(origin: .zero, size: size)
            let top = suitPath(suit,
                               cx: CardCornerIndex.suitCenter.x,
                               cy: CardCornerIndex.suitCenter.y,
                               size: CardCornerIndex.suitSize) ?? Path()
            let bottom = suitPath(suit,
                                  cx: size.width - CardCornerIndex.suitCenter.x,
                                  cy: size.height - CardCornerIndex.suitCenter.y,
                                  size: CardCornerIndex.suitSize) ?? Path()
            let isCourt = rank.rawValue > 10
            let body: Path
            let center: Path?
            if isCourt {
                let inner = CGRect(x: 14, y: 16,
                                   width: size.width - 28, height: size.height - 32)
                body = Path(roundedRect: inner, cornerRadius: 5)
                center = suitPath(suit, cx: rect.midX, cy: rect.midY + 26, size: 20)
            } else {
                let layout = pipLayout(rank: rank, in: rect)
                var pips = Path()
                for point in layout.centers {
                    if let pip = suitPath(suit, cx: point.x, cy: point.y, size: layout.size) {
                        pips.addPath(pip)
                    }
                }
                body = pips
                center = nil
            }
            let geometry = CardFaceGeometry(size: size, cornerSuitTop: top,
                                            cornerSuitBottom: bottom, body: body,
                                            centerSuit: center, isCourt: isCourt)
            cache[key] = geometry
            return geometry
        }
    }

    private static let storage = Storage()

    static func geometry(rank: Rank, suit: Suit) -> CardFaceGeometry {
        storage.geometry(rank: rank, suit: suit)
    }
}

func drawCardFace(_ ctx: inout GraphicsContext, card: Card, rect: CGRect,
                  treasure: Bool = false) {
    let color = card.isRed ? Palette.red : Palette.black
    let x = rect.minX, y = rect.minY
    let frame = cardRect(rect)
    ctx.fill(frame, with: .color(Palette.cardFace))
    ctx.stroke(frame, with: .color(Palette.cardLine), lineWidth: 1)

    let geometry = CardFaceGeometryCache.geometry(rank: card.rank, suit: card.suit)
    let transform: CGAffineTransform
    if rect.width == geometry.size.width && rect.height == geometry.size.height {
        transform = CGAffineTransform(translationX: x, y: y)
    } else {
        transform = CGAffineTransform(translationX: x, y: y)
            .scaledBy(x: rect.width / geometry.size.width,
                      y: rect.height / geometry.size.height)
    }

    // 모서리 인덱스는 `CardCornerIndex` 기준 좌표를 쓰고, `pipLayout`이 모든 랭크에서
    // 이 영역(랭크 실제 폭 + 작은 무늬 bbox)과 최소 3pt 여백을 확보한다.
    // 특히 `10`은 두 자리 숫자라 오른쪽으로 넓게 퍼지므로 9·10의 첫 핍을 아래로 내렸다.
    ctx.draw(Text(card.rank.label).font(CardFonts.corner).foregroundStyle(color),
             at: CGPoint(x: x + CardCornerIndex.rankOrigin.x,
                         y: y + CardCornerIndex.rankOrigin.y), anchor: .topLeading)
    ctx.fill(geometry.cornerSuitTop.applying(transform), with: .color(color))
    ctx.draw(Text(card.rank.label).font(CardFonts.corner).foregroundStyle(color),
             at: CGPoint(x: x + rect.width - CardCornerIndex.rankOrigin.x,
                         y: y + rect.height - CardCornerIndex.rankOrigin.y), anchor: .bottomTrailing)
    ctx.fill(geometry.cornerSuitBottom.applying(transform), with: .color(color))

    if geometry.isCourt {
        ctx.stroke(geometry.body.applying(transform), with: .color(color), lineWidth: 1)
        ctx.draw(Text(card.rank.label).font(CardFonts.court).foregroundStyle(color),
                 at: CGPoint(x: rect.midX, y: rect.midY - 14), anchor: .center)
        if let center = geometry.centerSuit {
            ctx.fill(center.applying(transform), with: .color(color))
        }
    } else {
        // 핍은 카드마다 **한 Path로 합쳐 한 번만** 채운다. 핍별 fill은 실제 창에서
        // 채움 경계가 서로 다른 타일에 걸리며 이음매·잔여 잉크를 만들었다.
        // 모든 글리프가 같은 방향으로 감기므로 0이 아닌 채움에서 합집합이 된다.
        ctx.fill(geometry.body.applying(transform), with: .color(color))
    }

    if treasure { drawTreasureMark(&ctx, rect: rect) }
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
/// 모든 랭크에서 첫 핍이 코너 인덱스(랭크 라벨 실제 폭 + 작은 무늬 9pt)와
/// 최소 3pt(`CardCornerIndex.minClearance`) 떨어지도록 여백을 정한다.
/// - 4~6: 핍 20pt·여백 29 → 첫 핍 왼쪽 끝 19pt(한 자리 숫자 오른쪽 끝 ~15.8pt와 3pt 이상).
/// - 7·8: 핍 15pt·가로 24·세로 32 → 첫 핍이 (16.5, 24.5)에서 시작(무늬와 3pt, 숫자와 3.5pt).
///   중심 간격 16pt > 핍 15pt로 이웃 핍도 겹치지 않는다.
/// - 9·10: 핍 14pt·가로 24·세로 32 → `10` 오른쪽 끝(~22.4pt)보다 첫 핍 위쪽(25pt)이 4pt 아래다.
///   예전 세로 여백 26은 첫 핍 위쪽이 19pt라 `10` 숫자와 1~2pt까지 붙었다.
///   좌우 간격 16pt > 핍 14pt로 가운데 열과도 2pt 떨어진다.
func pipLayout(rank: Rank, in rect: CGRect) -> (centers: [CGPoint], size: CGFloat) {
    guard rank.rawValue <= 10, let table = pips[rank.rawValue] else { return ([], 0) }
    let size = pipSize[rank.rawValue] ?? 20
    let inset: CGFloat
    let insetY: CGFloat
    switch rank.rawValue {
    case 7...10:
        inset = 24
        insetY = 32
    case 4...6:
        inset = 29
        insetY = 29
    default:
        inset = 26
        insetY = 26
    }
    let ax0 = rect.minX + inset, ay0 = rect.minY + insetY
    let ax1 = rect.maxX - inset, ay1 = rect.maxY - insetY
    return (table.map {
        CGPoint(x: ax0 + (ax1 - ax0) * $0.0, y: ay0 + (ay1 - ay0) * $0.1)
    }, size)
}

/// 뒷면을 한 번 비트맵으로 구워 캐시한다.
///
/// 실제 창에서는 Canvas의 벡터 도형이 타일 단위로 캐시되었다가 앞면 카드 위에
/// 늦게 합성되는 결함이 반복되었다(붉은 링 → 흰 틈 → 검은 마름모). 도형을
/// 고치는 대신, 뒷면 도형을 매 프레임 그리지 않고 완성된 이미지 한 장으로
/// 바꿔 그 재합성 경로 자체를 없앤다.
@MainActor
enum CardBackImage {
    private static var cache: [String: CGImage] = [:]

    private static func key(style: String, theme: BackTheme, size: CGSize,
                            scale: CGFloat) -> String {
        let pixelW = Int((size.width * scale).rounded())
        let pixelH = Int((size.height * scale).rounded())
        return "\(style)|\(theme.titleKey)|\(pixelW)x\(pixelH)"
    }

    /// 이미 구워 둔 비트맵만 찾는다. 없으면 nil(그리기를 유발하지 않는다).
    static func cached(style: String, theme: BackTheme, size: CGSize,
                       displayScale: CGFloat) -> CGImage? {
        cache[key(style: style, theme: theme, size: size, scale: max(displayScale, 2))]
    }

    static func image(style: String, theme: BackTheme, size: CGSize,
                      displayScale: CGFloat) -> CGImage? {
        // 창 배율이 1x여도 2x로 구워 두어, 창을 키우거나 카드가 애니메이션으로
        // 확대될 때 흐려지지 않게 한다.
        let scale = max(displayScale, 2)
        let key = key(style: style, theme: theme, size: size, scale: scale)
        if let hit = cache[key] { return hit }

        let content = Canvas { context, canvasSize in
            var ctx = context
            drawCardBackVector(&ctx, rect: CGRect(origin: .zero, size: canvasSize),
                               style: style, theme: theme)
        }
        .frame(width: size.width, height: size.height)

        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        renderer.isOpaque = false
        guard let image = renderer.cgImage else { return nil }
        cache[key] = image
        return image
    }
}

func drawCardBack(_ ctx: inout GraphicsContext, rect: CGRect, style: String, theme: BackTheme,
                  image: CGImage? = nil) {
    if let image {
        ctx.draw(Image(decorative: image, scale: 1, orientation: .up), in: rect)
        return
    }
    drawCardBackVector(&ctx, rect: rect, style: style, theme: theme)
}

func drawCardBackVector(_ ctx: inout GraphicsContext, rect: CGRect, style: String,
                        theme: BackTheme) {
    let x = rect.minX, y = rect.minY
    ctx.fill(cardRect(rect), with: .color(theme.deep))
    ctx.stroke(cardRect(rect), with: .color(theme.deep.opacity(0.8)), lineWidth: 1)
    ctx.fill(cardRect(rect.insetBy(dx: 5, dy: 5)), with: .color(theme.mid))

    let x0 = x + 8, y0 = y + 8, x1 = x + rect.width - 8, y1 = y + rect.height - 8
    let cx = rect.midX, cy = rect.midY

    switch style {
    case "rays":
        drawBackRays(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, cx: cx, cy: cy, color: theme.line)
    case "dots":
        drawBackDots(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, line: theme.line, hilite: theme.hilite)
    case "chevron":
        drawBackChevron(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, color: theme.line)
    case "stars":
        drawBackStars(&ctx, x0: x0, y0: y0, x1: x1, y1: y1,
                      line: theme.line, hilite: theme.hilite)
    case "waves", "aurora":
        drawBackWaves(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, color: theme.line)
    default:
        drawBackLattice(&ctx, x0: x0, y0: y0, x1: x1, y1: y1, color: theme.line)
    }

    let inner = CGRect(x: x + 17, y: y + 17, width: rect.width - 34, height: rect.height - 34)
    ctx.stroke(Path(roundedRect: inner, cornerRadius: 4), with: .color(theme.hilite), lineWidth: 1)

    switch style {
    case "rays", "waves", "aurora":
        // 1pt 테두리 대신 두 겹 채움으로 경계를 만든다. 얇은 획 경로는
        // 실제 창의 타일 캐시에서 앞면 카드 위로 늦게 합성되어, 카드
        // 한가운데에 테두리만 남는 결함이 있었다. 채움은 순서를 지킨다.
        let outer = CGRect(x: cx - 16, y: cy - 16, width: 32, height: 32)
        let core = CGRect(x: cx - 15, y: cy - 15, width: 30, height: 30)
        ctx.fill(Path(ellipseIn: outer), with: .color(theme.hilite))
        ctx.fill(Path(ellipseIn: core), with: .color(theme.deep))
    case "stars":
        drawBackStar(&ctx, cx: cx, cy: cy, size: 17, color: theme.hilite)
        drawBackStar(&ctx, cx: cx, cy: cy, size: 9, color: theme.deep)
    default:
        // 가운데 문양도 마름모. 예전 4점 곡선은 원으로 보였다.
        // 테두리는 획이 아니라 바깥 채움(밝은 색) + 안쪽 채움(어두운 색)으로
        // 만든다. 1pt 획은 앞면으로 뒤집힌 카드 위에 다시 나타났다.
        let emblem = SuitArt.diamondPath()
            .applying(CGAffineTransform(translationX: cx, y: cy).scaledBy(x: 38, y: 38))
        let core = SuitArt.diamondPath()
            .applying(CGAffineTransform(translationX: cx, y: cy).scaledBy(x: 35, y: 35))
        ctx.fill(emblem, with: .color(theme.hilite))
        ctx.fill(core, with: .color(theme.deep))
    }
}

private func drawBackLattice(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                             x1: CGFloat, y1: CGFloat, color: Color) {
    let step: CGFloat = 11
    let width = x1 - x0, height = y1 - y0
    var path = Path()
    let count = Int((width + height) / step) + 2
    for d in 0..<count {
        let start = x0 + CGFloat(d) * step - height
        path.move(to: CGPoint(x: start, y: y0))
        path.addLine(to: CGPoint(x: start + height, y: y1))
        path.move(to: CGPoint(x: start, y: y1))
        path.addLine(to: CGPoint(x: start + height, y: y0))
    }
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: width, height: height)))
    inner.stroke(path, with: .color(color), lineWidth: 1)
}

private func drawBackRays(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                          x1: CGFloat, y1: CGFloat, cx: CGFloat, cy: CGFloat, color: Color) {
    var path = Path()
    for deg in stride(from: 0, to: 360, by: 12) {
        let rad = CGFloat(deg) * .pi / 180
        let dx = cos(rad), dy = sin(rad)
        let tx = dx > 1e-9 ? (x1 - cx) / dx : (dx < -1e-9 ? (x0 - cx) / dx : 1e9)
        let ty = dy > 1e-9 ? (y1 - cy) / dy : (dy < -1e-9 ? (y0 - cy) / dy : 1e9)
        let t = min(abs(tx), abs(ty))
        path.move(to: CGPoint(x: cx, y: cy))
        path.addLine(to: CGPoint(x: cx + dx * t, y: cy + dy * t))
    }
    ctx.stroke(path, with: .color(color), lineWidth: 1)
}

private func drawBackDots(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                           x1: CGFloat, y1: CGFloat, line: Color, hilite: Color) {
    let stepX: CGFloat = 13, stepY: CGFloat = 10, s: CGFloat = 5
    var row = 0
    var y = y0 + stepY
    while y <= y1 - 3 {
        var x = x0 + 6 + (row % 2 == 1 ? stepX / 2 : 0)
        var col = 0
        while x <= x1 - 4 {
            if x - s >= x0 && x + s <= x1 && y - s >= y0 && y + s <= y1 {
                let fill = (row + col) % 2 == 0 ? hilite : line
                ctx.fill(smoothClosedPath([
                    CGPoint(x: x, y: y - s), CGPoint(x: x + s, y: y),
                    CGPoint(x: x, y: y + s), CGPoint(x: x - s, y: y),
                ]), with: .color(fill))
            }
            x += stepX
            col += 1
        }
        y += stepY
        row += 1
    }
}

private func drawBackChevron(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                             x1: CGFloat, y1: CGFloat, color: Color) {
    let stepX: CGFloat = 12, stepY: CGFloat = 9
    var path = Path()
    var row = 0
    var y = y0 + 2
    while y <= y1 {
        var x = x0 + (row % 2 == 0 ? 0 : -6)
        while x <= x1 + 6 {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + 6, y: y + 5))
            path.addLine(to: CGPoint(x: x + 12, y: y))
            x += stepX
        }
        y += stepY
        row += 1
    }
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)))
    inner.stroke(path, with: .color(color), lineWidth: 1)
}

private func drawBackStars(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                           x1: CGFloat, y1: CGFloat, line: Color, hilite: Color) {
    let stepX: CGFloat = 11, stepY: CGFloat = 10
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)))

    var row = 0
    var y = y0 + 4
    while y <= y1 {
        var col = 0
        var x = x0 + 4 + (row % 2 == 0 ? 0 : stepX / 2)
        while x <= x1 {
            let hash = (row &* 73 &+ col &* 151 &+ 17) & 0xFF
            if hash % 5 < 2 {
                drawBackStar(&inner, cx: x, cy: y,
                             size: hash % 3 == 0 ? 3.2 : 2.2,
                             color: hash % 2 == 0 ? hilite : line)
            }
            x += stepX
            col += 1
        }
        y += stepY
        row += 1
    }
}

private func drawBackStar(_ ctx: inout GraphicsContext, cx: CGFloat, cy: CGFloat,
                          size: CGFloat, color: Color) {
    let points = [
        CGPoint(x: cx, y: cy - size),
        CGPoint(x: cx + size * 0.28, y: cy - size * 0.28),
        CGPoint(x: cx + size, y: cy),
        CGPoint(x: cx + size * 0.28, y: cy + size * 0.28),
        CGPoint(x: cx, y: cy + size),
        CGPoint(x: cx - size * 0.28, y: cy + size * 0.28),
        CGPoint(x: cx - size, y: cy),
        CGPoint(x: cx - size * 0.28, y: cy - size * 0.28),
    ]
    var path = Path()
    path.addLines(points)
    path.closeSubpath()
    ctx.fill(path, with: .color(color))
}

private func drawBackWaves(_ ctx: inout GraphicsContext, x0: CGFloat, y0: CGFloat,
                           x1: CGFloat, y1: CGFloat, color: Color) {
    var path = Path()
    var row = 0
    var y = y0 + 2
    while y <= y1 {
        var x = x0 - 10
        path.move(to: CGPoint(x: x, y: y))
        while x < x1 + 10 {
            let lift: CGFloat = row % 2 == 0 ? 4 : -4
            path.addQuadCurve(to: CGPoint(x: x + 12, y: y),
                              control: CGPoint(x: x + 6, y: y + lift))
            x += 12
        }
        y += 9
        row += 1
    }
    var inner = ctx
    inner.clip(to: Path(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)))
    inner.stroke(path, with: .color(color), lineWidth: 1)
}
