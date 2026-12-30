// CardArt.swift — 카드 앞면·뒷면·빈 자리를 Canvas로 직접 그린다(이미지 파일 없음).
//
// 2026-12-27 카드 아트 v2(letterpress): 아이보리 종이·골드 이중 프레임·Georgia Bold
// 세리프 인덱스·심볼릭 코트·뒷면 8종(월계수·오로라). 설계 정본은 `docs/DESIGN.md` §2.

import SwiftUI
import AppKit
import CoreText
import MSolitaireKit

enum CardFaceStyle: String, CaseIterable {
    /// 이전(v0.9.2까지) 클래식 — 흰 바탕·산세리프 13pt·글자 코트. 기본값.
    case classic
    /// 레터프레스 A안 — 세로 세리프 인덱스(Georgia Bold 16pt).
    case letterpress
    /// 레터프레스 B안 — 가로 세리프 인덱스(Georgia Bold 17pt + 옆 무늬 12.4pt).
    case letterpressHorizontal
    /// 아틀리에 모던 — 아이보리 종이·잉크·세리프 13.5pt 인덱스·축소 핍·얇은 코트 패널. 새 기본값.
    case atelier

    var titleKey: String {
        switch self {
        case .classic: return "face.classic"
        case .letterpress: return "face.letterpress"
        case .letterpressHorizontal: return "face.letterpress.horizontal"
        case .atelier: return "face.atelier"
        }
    }

    init(setting: String) {
        self = CardFaceStyle(rawValue: setting) ?? .classic
    }
}

/// 카드 모서리 인덱스(랭크 글리프 + 작은 무늬)의 기준 좌표와 점유 영역.
/// 그리기와 핍 배치·자체 검사가 모두 이 값을 쓴다.
enum CardCornerIndex {
    /// 랭크 글리프 서체(Georgia Bold). 없으면 시스템 볼드로 폴백한다.
    static let fontName = "Georgia-Bold"
    static let fontSize: CGFloat = 16
    /// 랭크 글리프의 기준선 왼쪽 시작점(카드 좌표, y는 아래로 증가).
    static let rankOrigin = CGPoint(x: 6.3, y: 15.8)
    /// 작은 무늬의 중심과 크기(단위 bbox ±0.5). 8♦의 첫 핍과 3pt 여백을 지키려고
    /// 목업의 9.7에서 0.3pt 왼쪽으로 옮겼다.
    static let suitCenter = CGPoint(x: 9.4, y: 22.7)
    static let suitSize: CGFloat = 10.2
    /// 코너 인덱스와 핍 사이에 반드시 비워야 하는 최소 여백(pt).
    static let minClearance: CGFloat = 3
    /// 종이 안쪽 골드 헤어라인 프레임의 인셋과 모서리 반지름.
    static let hairlineInset: CGFloat = 3.4
    static let hairlineRadius: CGFloat = 4.8
    /// 겹친 열에서 보이는 상단 스트립 높이(클론다이크·프리셀·유콘 28pt).
    static let stackedStrip: CGFloat = 28

    /// 아래 모서리 인덱스는 카드 중심(40,56) 기준 180° 회전이다.
    static var bottomTransform: CGAffineTransform {
        CGAffineTransform(translationX: Metrics.cardW, y: Metrics.cardH).scaledBy(x: -1, y: -1)
    }

    /// 랭크 글리프가 실제로 차지하는 사각형. `10`처럼 두 자리 숫자의 폭까지 반영한다.
    static func rankRect(_ rank: Rank, in rect: CGRect) -> CGRect {
        let box = CardFaceGeometryCache.rankGlyphBounds(rank)
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        return CGRect(x: rect.minX + box.minX * sx, y: rect.minY + box.minY * sy,
                      width: box.width * sx, height: box.height * sy)
    }

    /// 모서리 작은 무늬가 차지하는 정사각형(모든 무늬 글리프의 단위 bbox는 ±0.5).
    static func suitRect(in rect: CGRect) -> CGRect {
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        let cx = rect.minX + suitCenter.x * sx
        let cy = rect.minY + suitCenter.y * sy
        let halfW = suitSize * sx / 2
        let halfH = suitSize * sy / 2
        return CGRect(x: cx - halfW, y: cy - halfH, width: halfW * 2, height: halfH * 2)
    }

    /// 반대편(오른쪽 아래) 모서리로 180° 뒤집은 사각형.
    static func mirrored(_ box: CGRect, in rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + rect.maxX - box.maxX,
               y: rect.minY + rect.maxY - box.maxY,
               width: box.width, height: box.height)
    }
}

/// 레터프레스 가로 인덱스(B안): 랭크 17pt + 바로 오른쪽 작은 무늬 12.4pt.
enum CardCornerIndexWide {
    static let fontSize: CGFloat = 17
    /// 랭크 글리프의 기준선 왼쪽 시작점.
    static let rankOrigin = CGPoint(x: 6.2, y: 16.2)
    static let suitSize: CGFloat = 12.4
    static let suitCenterY: CGFloat = 10.4
    /// 랭크 글리프 advance 끝과 작은 무늬 bbox 왼쪽 사이 간격.
    static let suitGap: CGFloat = 1.7
    static let minClearance: CGFloat = 3

    /// 무늬의 가로 중심은 랭크 폭에 따라 달라진다(`10`이 가장 넓다).
    static func suitCenterX(_ rank: Rank) -> CGFloat {
        CardFaceGeometryCache.wideSuitCenterX(rank)
    }

    static func rankRect(_ rank: Rank, in rect: CGRect) -> CGRect {
        let box = CardFaceGeometryCache.wideRankBounds(rank)
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        return CGRect(x: rect.minX + box.minX * sx, y: rect.minY + box.minY * sy,
                      width: box.width * sx, height: box.height * sy)
    }

    static func suitRect(_ rank: Rank, in rect: CGRect) -> CGRect {
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        let cx = rect.minX + suitCenterX(rank) * sx
        let cy = rect.minY + suitCenterY * sy
        let halfW = suitSize * sx / 2
        let halfH = suitSize * sy / 2
        return CGRect(x: cx - halfW, y: cy - halfH, width: halfW * 2, height: halfH * 2)
    }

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

func addQuadLines(_ path: inout Path, from p0: CGPoint, control c: CGPoint,
                          to p1: CGPoint, segments: Int = curveSegments) {
    for i in 1...segments {
        let t = CGFloat(i) / CGFloat(segments)
        path.addLine(to: lerp(lerp(p0, c, t), lerp(c, p1, t), t))
    }
}

func addCubicLines(_ path: inout Path, from p0: CGPoint, control1 c1: CGPoint,
                           control2 c2: CGPoint, to p1: CGPoint,
                           segments: Int = curveSegments) {
    for i in 1...segments {
        let t = CGFloat(i) / CGFloat(segments)
        let a = lerp(p0, c1, t), b = lerp(c1, c2, t), c = lerp(c2, p1, t)
        path.addLine(to: lerp(lerp(a, b, t), lerp(b, c, t), t))
    }
}

/// 원도 곡선 대신 다각형으로 만든다. 원호 렌더링에 남는 틈을 피한다.
func polygonCircle(cx: CGFloat, cy: CGFloat, r: CGFloat) -> Path {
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
    // 빈 자리는 카드보다 살짝 둥글고 얇은 선으로 절제해 둔다(Metrics.cardRadius 불변).
    let path = Path(roundedRect: rect, cornerRadius: 8)
    ctx.fill(path, with: .color(theme.slotFill))
    ctx.stroke(path, with: .color(theme.slotLine), lineWidth: 1.25)
    if let symbol {
        ctx.draw(Text(symbol).font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(theme.slotLine.opacity(0.65)),
                 at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center)
    }
}

func drawHighlight(_ ctx: inout GraphicsContext, rect: CGRect, color: Color = Palette.accent,
                   lineWidth: CGFloat = 3, halo: Bool = false) {
    let outer = rect.insetBy(dx: -2, dy: -2)
    let path = Path(roundedRect: outer, cornerRadius: Metrics.cardRadius + 2)
    if halo {
        // 색선 바깥 0.5pt씩 흰 할로를 깔아 어두운 탁자와 종이 위 모두에서 경계를 분리한다.
        ctx.stroke(path, with: .color(Color.white.opacity(0.65)), lineWidth: lineWidth + 1)
    }
    ctx.stroke(path, with: .color(color), lineWidth: lineWidth)
}
