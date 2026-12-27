// CardBackArt.swift — 카드 뒷면 8종(letterpress v2).
//
// 공통 2중 프레임·패턴 필드·메달리온 위에 패턴별 문양을 얹는다. 실제 보드에서는
// `CardBackImage`가 2x 비트맵으로 한 번 구워 캐시하고, 설정 미리보기만 벡터로 그린다.

import SwiftUI
import MSolitaireKit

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
    var g = ctx
    g.translateBy(x: rect.minX, y: rect.minY)
    g.scaleBy(x: rect.width / 80, y: rect.height / 112)

    // 바탕: 위는 mid, 42% 아래부터 deep(세로 그라디언트).
    let base = Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: 79, height: 111), cornerRadius: 7)
    g.fill(base, with: .linearGradient(
        Gradient(stops: [
            .init(color: theme.mid, location: 0),
            .init(color: theme.deep, location: 0.42),
            .init(color: theme.deep, location: 1),
        ]),
        startPoint: CGPoint(x: 40, y: 0),
        endPoint: CGPoint(x: 40, y: 112)))
    g.stroke(base, with: .color(theme.deep), lineWidth: 1)

    let outerLine = Path(roundedRect: CGRect(x: 3.4, y: 3.4, width: 73.2, height: 105.2),
                         cornerRadius: 4.8)
    g.stroke(outerLine, with: .color(theme.hilite.opacity(0.55)), lineWidth: 0.8)

    let field = Path(roundedRect: CGRect(x: 6.6, y: 6.6, width: 66.8, height: 98.8), cornerRadius: 4)
    g.fill(field, with: .color(theme.deep.opacity(0.28)))
    g.stroke(field, with: .color(theme.line.opacity(0.8)), lineWidth: 0.6)

    var clipped = g
    clipped.clip(to: Path(roundedRect: CGRect(x: 7, y: 7, width: 66, height: 98), cornerRadius: 4))
    drawBackPattern(&clipped, style: style, theme: theme)
    drawBackMedallion(&g, style: style, theme: theme)

    let innerOuter = Path(roundedRect: CGRect(x: 17.5, y: 17.5, width: 45, height: 77), cornerRadius: 4)
    g.stroke(innerOuter, with: .color(theme.hilite.opacity(0.7)), lineWidth: 0.8)
    let innerInner = Path(roundedRect: CGRect(x: 19.4, y: 19.4, width: 41.2, height: 73.2),
                         cornerRadius: 3)
    g.stroke(innerInner, with: .color(theme.line.opacity(0.6)), lineWidth: 0.5)
}

private func courtStar(cx: CGFloat, cy: CGFloat, r: CGFloat,
                       points: Int = 4, inner: CGFloat = 0.28) -> Path {
    var path = Path()
    let total = points * 2
    for i in 0..<total {
        let a = -CGFloat.pi / 2 + CGFloat(i) * CGFloat.pi / CGFloat(points)
        let rr = i % 2 == 0 ? r : r * inner
        let p = CGPoint(x: cx + cos(a) * rr, y: cy + sin(a) * rr)
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

private func drawBackPattern(_ ctx: inout GraphicsContext, style: String, theme: BackTheme) {
    switch style {
    case "lattice":
        var lines = Path()
        var x: CGFloat = -70
        while x <= 150 {
            lines.move(to: CGPoint(x: x, y: 4))
            lines.addLine(to: CGPoint(x: x + 104, y: 108))
            lines.move(to: CGPoint(x: x, y: 108))
            lines.addLine(to: CGPoint(x: x + 104, y: 4))
            x += 8
        }
        ctx.stroke(lines, with: .color(theme.line.opacity(0.75)), lineWidth: 0.7)
    case "rays":
        var lines = Path()
        for d in stride(from: 0, to: 360, by: 12) {
            let a = CGFloat(d) * .pi / 180
            lines.move(to: CGPoint(x: 40, y: 56))
            lines.addLine(to: CGPoint(x: 40 + cos(a) * 85, y: 56 + sin(a) * 85))
        }
        ctx.stroke(lines, with: .color(theme.line.opacity(0.7)), lineWidth: 0.75)
    case "dots":
        var hilite = Path(), line = Path()
        var row = 0
        var y: CGFloat = 12
        while y <= 102 {
            var col = 0
            var x: CGFloat = 10 + (row % 2 == 1 ? 5.25 : 0)
            while x <= 71 {
                let diamond = courtDiamond(cx: x, cy: y, half: 2.4)
                if (row + col) % 2 == 0 { hilite.addPath(diamond) } else { line.addPath(diamond) }
                x += 10.5
                col += 1
            }
            y += 9.5
            row += 1
        }
        ctx.fill(hilite, with: .color(theme.hilite.opacity(0.85)))
        ctx.fill(line, with: .color(theme.line.opacity(0.75)))
    case "chevron":
        var path = Path()
        var y: CGFloat = 8
        while y <= 104 {
            let row = Int(((y - 8) / 8).rounded())
            var x: CGFloat = 4 + (row % 2 == 1 ? -5 : 0)
            while x <= 78 {
                path.move(to: CGPoint(x: x, y: y + 5))
                path.addLine(to: CGPoint(x: x + 5.5, y: y))
                path.addLine(to: CGPoint(x: x + 11, y: y + 5))
                x += 12
            }
            y += 8
        }
        ctx.stroke(path, with: .color(theme.line.opacity(0.75)), lineWidth: 0.8)
    case "stars":
        var hilite = Path(), line = Path()
        var row = 0
        var y: CGFloat = 10
        while y <= 102 {
            var col = 0
            var x: CGFloat = 10 + (row % 2 == 1 ? 5 : 0)
            while x <= 72 {
                let hash = (row * 73 + col * 151 + 17) & 0xFF
                if hash % 5 < 2 {
                    let star = courtStar(cx: x, cy: y, r: hash % 3 == 0 ? 2.3 : 1.6)
                    if hash % 2 == 0 { hilite.addPath(star) } else { line.addPath(star) }
                }
                x += 10.5
                col += 1
            }
            y += 9.5
            row += 1
        }
        ctx.fill(hilite, with: .color(theme.hilite.opacity(0.85)))
        ctx.fill(line, with: .color(theme.line.opacity(0.85)))
    case "waves":
        var path = Path()
        var row = 0
        var y: CGFloat = 8
        while y <= 106 {
            let lift: CGFloat = row % 2 == 0 ? 4 : -4
            var x: CGFloat = 2
            path.move(to: CGPoint(x: x, y: y))
            while x < 82 {
                addQuadLines(&path, from: CGPoint(x: x, y: y),
                             control: CGPoint(x: x + 6, y: y + lift),
                             to: CGPoint(x: x + 12, y: y))
                x += 12
            }
            y += 9
            row += 1
        }
        ctx.stroke(path, with: .color(theme.line.opacity(0.75)), lineWidth: 0.85)
    case "laurel":
        var pins = Path()
        var x: CGFloat = 8
        while x <= 72 {
            pins.move(to: CGPoint(x: x, y: 6))
            pins.addLine(to: CGPoint(x: x, y: 106))
            x += 6
        }
        ctx.stroke(pins, with: .color(theme.hilite.opacity(0.28)), lineWidth: 0.35)
        var hilite = Path(), line = Path()
        for i in 0..<20 {
            let a = CGFloat(i) / 20 * 2 * .pi - .pi / 2
            let r: CGFloat = 17.2
            let cx = 40 + cos(a) * r, cy = 56 + sin(a) * r
            let deg = a * 180 / .pi + 90
            let leaf = courtEllipse(cx: cx, cy: cy, rx: 3.1, ry: 1.15, degrees: deg)
            if i % 2 == 0 { hilite.addPath(leaf) } else { line.addPath(leaf) }
        }
        ctx.fill(hilite, with: .color(theme.hilite.opacity(0.85)))
        ctx.fill(line, with: .color(theme.line.opacity(0.85)))
        ctx.stroke(courtCircle(40, 56, 13.4), with: .color(theme.line.opacity(0.7)), lineWidth: 0.6)
    case "aurora":
        for i in 0..<7 {
            let base = 14 + CGFloat(i) * 13
            let amp = 6 + CGFloat(i % 3) * 2
            var path = Path()
            path.move(to: CGPoint(x: 2, y: base))
            addCubicLines(&path, from: CGPoint(x: 2, y: base),
                          control1: CGPoint(x: 22, y: base - amp),
                          control2: CGPoint(x: 30, y: base + amp),
                          to: CGPoint(x: 44, y: base))
            addCubicLines(&path, from: CGPoint(x: 44, y: base),
                          control1: CGPoint(x: 58, y: base - amp),
                          control2: CGPoint(x: 66, y: base + amp),
                          to: CGPoint(x: 80, y: base - amp * 0.4))
            let color = i % 2 == 0 ? theme.hilite : theme.line
            let width = 3.2 - CGFloat(i % 3) * 0.6
            ctx.stroke(path, with: .color(color.opacity(i % 2 == 0 ? 0.32 : 0.55)),
                       style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    default:
        drawBackPattern(&ctx, style: "lattice", theme: theme)
    }
}

private func drawBackMedallion(_ ctx: inout GraphicsContext, style: String, theme: BackTheme) {
    switch style {
    case "lattice", "chevron", "laurel":
        ctx.fill(courtDiamond(cx: 40, cy: 56, half: 15), with: .color(theme.hilite))
        ctx.fill(courtDiamond(cx: 40, cy: 56, half: 13.6), with: .color(theme.deep))
        ctx.stroke(courtDiamond(cx: 40, cy: 56, half: 10.5),
                   with: .color(theme.line.opacity(0.85)), lineWidth: 0.6)
        ctx.fill(courtDiamond(cx: 40, cy: 56, half: 3.2), with: .color(theme.hilite.opacity(0.9)))
    case "rays":
        ctx.fill(courtCircle(40, 56, 12.4), with: .color(theme.hilite))
        ctx.fill(courtCircle(40, 56, 11.2), with: .color(theme.deep))
        ctx.stroke(courtCircle(40, 56, 8.6), with: .color(theme.line.opacity(0.8)), lineWidth: 0.7)
    case "dots", "waves":
        ctx.fill(courtCircle(40, 56, 12.2), with: .color(theme.hilite))
        ctx.fill(courtCircle(40, 56, 10.9), with: .color(theme.deep))
        if style == "waves" {
            var path = Path()
            path.move(to: CGPoint(x: 33, y: 53))
            addQuadLines(&path, from: CGPoint(x: 33, y: 53), control: CGPoint(x: 36.5, y: 50.5),
                         to: CGPoint(x: 40, y: 53))
            addQuadLines(&path, from: CGPoint(x: 40, y: 53), control: CGPoint(x: 43.5, y: 55.5),
                         to: CGPoint(x: 47, y: 53))
            path.move(to: CGPoint(x: 33, y: 59))
            addQuadLines(&path, from: CGPoint(x: 33, y: 59), control: CGPoint(x: 36.5, y: 56.5),
                         to: CGPoint(x: 40, y: 59))
            addQuadLines(&path, from: CGPoint(x: 40, y: 59), control: CGPoint(x: 43.5, y: 61.5),
                         to: CGPoint(x: 47, y: 59))
            ctx.stroke(path, with: .color(theme.line.opacity(0.85)), lineWidth: 0.8)
        } else {
            ctx.fill(courtDiamond(cx: 40, cy: 52.5, half: 2.2),
                     with: .color(theme.hilite.opacity(0.9)))
            ctx.fill(courtDiamond(cx: 45, cy: 58, half: 2.2), with: .color(theme.line))
            ctx.fill(courtDiamond(cx: 35, cy: 58, half: 2.2), with: .color(theme.line))
        }
    case "stars":
        ctx.fill(courtStar(cx: 40, cy: 56, r: 13.4, points: 4, inner: 0.3),
                 with: .color(theme.hilite))
        ctx.fill(courtStar(cx: 40, cy: 56, r: 11.6, points: 4, inner: 0.3),
                 with: .color(theme.deep))
        ctx.fill(courtStar(cx: 40, cy: 56, r: 5.6, points: 4, inner: 0.3),
                 with: .color(theme.hilite.opacity(0.9)))
    default:
        ctx.fill(courtEllipse(cx: 40, cy: 56, rx: 9.8, ry: 15.2), with: .color(theme.hilite))
        ctx.fill(courtEllipse(cx: 40, cy: 56, rx: 8.6, ry: 14), with: .color(theme.deep))
        ctx.stroke(courtEllipse(cx: 40, cy: 56, rx: 6, ry: 11),
                   with: .color(theme.line.opacity(0.85)), lineWidth: 0.65)
    }
}
