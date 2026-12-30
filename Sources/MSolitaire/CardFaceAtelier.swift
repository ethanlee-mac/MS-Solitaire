// CardFaceAtelier.swift — 카드 앞면 v3 "Atelier Modern".
//
// 아이보리 3스톱 종이·얇은 엣지·뾰족한 무늬·축소 핍·New York 세리프 13.5pt 인덱스·
// 얇은 코트 패널(K/Q/J 2톤 심볼릭 인물). 실제 보드·드래그·모션·미리보기는
// `CardFaceImage`가 한 번 구운 3x CGImage 캐시만 그리고, 이 파일의 벡터는 그 굽기와
// 자체 검사에서만 쓰인다. 설계 정본은 `docs/DESIGN.md` §2·계획서 §3.

import SwiftUI
import AppKit
import CoreText
import MSolitaireKit

// MARK: - 무늬

/// Atelier 전용 무늬 경로. 기존 `SuitArt.paths`(레터프레스)는 건드리지 않고
/// 단위(±0.5) 공간의 4개 경로만 따로 둔다.
enum AtelierSuitArt {
    static let spadeStemHalfTop: CGFloat = 0.07
    static let spadeStemHalfBottom: CGFloat = 0.09
    static let clubCircleRadius: CGFloat = 0.21

    static let unitPaths: [Suit: Path] = [
        .hearts: heartPath(),
        .spades: spadePath(),
        .clubs: clubPath(),
        .diamonds: diamondPath(),
    ]

    /// 단위 경로를 절대 좌표로 변환한다. 카드 기하는 캐시하지 않는다.
    static func path(_ suit: Suit, cx: CGFloat, cy: CGFloat, size: CGFloat) -> Path? {
        guard let unit = unitPaths[suit] else { return nil }
        let transform = CGAffineTransform(translationX: cx, y: cy).scaledBy(x: size, y: size)
        return unit.applying(transform)
    }

    /// 뾰족한 하트 단일 닫힌 경로. 꼭짓점은 뾰족하게 두고 곡선은 폴리라인으로 편다.
    private static func heartPath() -> Path {
        let bottom = CGPoint(x: 0, y: 0.50)
        var p = Path()
        p.move(to: bottom)
        addCubicLines(&p, from: bottom,
                      control1: CGPoint(x: 0.16, y: 0.34),
                      control2: CGPoint(x: 0.46, y: 0.12),
                      to: CGPoint(x: 0.46, y: -0.12))
        addCubicLines(&p, from: CGPoint(x: 0.46, y: -0.12),
                      control1: CGPoint(x: 0.46, y: -0.36),
                      control2: CGPoint(x: 0.32, y: -0.47),
                      to: CGPoint(x: 0.22, y: -0.40))
        addCubicLines(&p, from: CGPoint(x: 0.22, y: -0.40),
                      control1: CGPoint(x: 0.12, y: -0.34),
                      control2: CGPoint(x: 0.04, y: -0.22),
                      to: CGPoint(x: 0, y: -0.14))
        addCubicLines(&p, from: CGPoint(x: 0, y: -0.14),
                      control1: CGPoint(x: -0.04, y: -0.22),
                      control2: CGPoint(x: -0.12, y: -0.34),
                      to: CGPoint(x: -0.22, y: -0.40))
        addCubicLines(&p, from: CGPoint(x: -0.22, y: -0.40),
                      control1: CGPoint(x: -0.32, y: -0.47),
                      control2: CGPoint(x: -0.46, y: -0.36),
                      to: CGPoint(x: -0.46, y: -0.12))
        addCubicLines(&p, from: CGPoint(x: -0.46, y: -0.12),
                      control1: CGPoint(x: -0.46, y: 0.12),
                      control2: CGPoint(x: -0.16, y: 0.34),
                      to: bottom)
        p.closeSubpath()
        return p
    }

    /// 스페이드: 하트 반전 실루엣 + 가는 줄기. 머리·줄기를 한 Path의 두 하위 경로로
    /// 넣고 한 번에 채운다(불리언 합집합 금지 — 래스터화 구멍 방지).
    private static func spadePath() -> Path {
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 0)
        var p = heartPath().applying(flip)
        p.addPath(slimStem(halfTop: spadeStemHalfTop, halfBottom: spadeStemHalfBottom,
                           top: 0.05, bottom: 0.48))
        return p
    }

    /// 클럽: 반지름 0.21 원 3개 + 줄기. 한 Path, 닫힌 구멍 0.
    private static func clubPath() -> Path {
        var p = Path()
        let r = clubCircleRadius
        for (x, y) in [(CGFloat(0), CGFloat(-0.20)),
                       (CGFloat(-0.24), CGFloat(0.09)),
                       (CGFloat(0.24), CGFloat(0.09))] {
            p.addPath(polygonCircle(cx: x, cy: y, r: r))
        }
        p.addPath(slimStem(halfTop: 0.075, halfBottom: 0.10, top: -0.04, bottom: 0.48))
        return p
    }

    /// 꼭짓점은 뾰족하고 변만 살짝 볼록한 다이아몬드(면적비 ≈0.52).
    private static func diamondPath() -> Path {
        let top = CGPoint(x: 0, y: -0.5), right = CGPoint(x: 0.5, y: 0)
        let bottom = CGPoint(x: 0, y: 0.5), left = CGPoint(x: -0.5, y: 0)
        var p = Path()
        p.move(to: top)
        addQuadLines(&p, from: top, control: CGPoint(x: 0.28, y: -0.25), to: right)
        addQuadLines(&p, from: right, control: CGPoint(x: 0.25, y: 0.28), to: bottom)
        addQuadLines(&p, from: bottom, control: CGPoint(x: -0.28, y: 0.25), to: left)
        addQuadLines(&p, from: left, control: CGPoint(x: -0.25, y: -0.28), to: top)
        p.closeSubpath()
        return p
    }

    /// 위가 좁고 아래로 가늘게 퍼지는 줄기. 최대 전폭은 `halfBottom * 2`.
    /// 머리·원과 같은 감기 방향(0이 아닌 채움 규칙에서 겹침이 채워짐).
    private static func slimStem(halfTop: CGFloat, halfBottom: CGFloat,
                                 top: CGFloat, bottom: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: -halfTop, y: top))
        p.addLine(to: CGPoint(x: halfTop, y: top))
        addQuadLines(&p, from: CGPoint(x: halfTop, y: top),
                     control: CGPoint(x: halfBottom, y: (top + bottom) / 2),
                     to: CGPoint(x: halfBottom, y: bottom))
        addQuadLines(&p, from: CGPoint(x: halfBottom, y: bottom),
                     control: CGPoint(x: 0, y: bottom + 0.015),
                     to: CGPoint(x: -halfBottom, y: bottom))
        addQuadLines(&p, from: CGPoint(x: -halfBottom, y: bottom),
                     control: CGPoint(x: -halfBottom, y: (top + bottom) / 2),
                     to: CGPoint(x: -halfTop, y: top))
        p.closeSubpath()
        return p
    }
}

// MARK: - 코너 인덱스

/// Atelier 코너 인덱스(New York 계열 시스템 세리프 Semibold 13.5pt,
/// 실패 시 Georgia-Bold 폴백). 좌상단 기준, 우하단은 카드 중심 180° 회전.
enum AtelierCornerIndex {
    static let fontSize: CGFloat = 13.5
    static let rankOrigin = CGPoint(x: 4.8, y: 13.2)
    static let suitCenter = CGPoint(x: 9.5, y: 23.5)
    static let suitSize: CGFloat = 8.5
    static let minClearance: CGFloat = 3
    static let courtClearance: CGFloat = 1.5
    static let stackedStrip: CGFloat = 28
    static let courtPanel = CGRect(x: 17, y: 15, width: 44, height: 81)
    static let courtPanelRadius: CGFloat = 5
    static let courtInnerPanel = CGRect(x: 19, y: 17, width: 40, height: 77)
    static let courtInnerRadius: CGFloat = 3.5

    struct Glyph {
        let path: Path
        let bounds: CGRect
    }

    /// New York 계열 시스템 세리프 Semibold. 디자인 지정을 못 만들면 Georgia-Bold.
    static func serifFont(size: CGFloat = fontSize) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .semibold)
        if let descriptor = base.fontDescriptor.withDesign(.serif),
           let font = NSFont(descriptor: descriptor, size: size) {
            return font
        }
        return NSFont(name: "Georgia-Bold", size: size)
            ?? NSFont.systemFont(ofSize: size, weight: .bold)
    }

    static func makeGlyph(_ rank: Rank, font: NSFont) -> Glyph {
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: rank.label, attributes: attributes))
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
                let transform = CGAffineTransform(
                    a: 1, b: 0, c: 0, d: -1,
                    tx: rankOrigin.x + positions[i].x,
                    ty: rankOrigin.y - positions[i].y)
                path.addPath(Path(cgPath), transform: transform)
            }
        }
        return Glyph(path: path, bounds: path.cgPath.boundingBoxOfPath)
    }

    private static let glyphs: [Int: Glyph] = {
        let font = serifFont()
        var map: [Int: Glyph] = [:]
        for rank in Rank.allCases {
            map[rank.rawValue] = makeGlyph(rank, font: font)
        }
        return map
    }()

    static func glyph(_ rank: Rank) -> Glyph {
        if let hit = glyphs[rank.rawValue] { return hit }
        return makeGlyph(rank, font: serifFont())
    }

    static var bottomTransform: CGAffineTransform {
        CGAffineTransform(translationX: Metrics.cardW, y: Metrics.cardH).scaledBy(x: -1, y: -1)
    }

    static func rankRect(_ rank: Rank, in rect: CGRect) -> CGRect {
        let box = glyph(rank).bounds
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        return CGRect(x: rect.minX + box.minX * sx, y: rect.minY + box.minY * sy,
                      width: box.width * sx, height: box.height * sy)
    }

    static func suitRect(in rect: CGRect) -> CGRect {
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        let cx = rect.minX + suitCenter.x * sx
        let cy = rect.minY + suitCenter.y * sy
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

// MARK: - 핍 배치

/// Atelier 핍 크기·중심. 축소 핍으로 겹침 가독성을 높인다.
struct AtelierPipLayout {
    let centers: [CGPoint]
    let size: CGFloat

    static func size(for rank: Rank) -> CGFloat {
        switch rank.rawValue {
        case 1: return 30
        case 2, 3: return 22
        case 4...6: return 17
        case 7, 8: return 13
        case 9, 10: return 12
        default: return 0
        }
    }

    /// 카드 표준 80×112 기준 좌표를 rect로 비례 변환한다.
    static func layout(_ rank: Rank, in rect: CGRect) -> AtelierPipLayout {
        let size = size(for: rank)
        guard size > 0 else { return AtelierPipLayout(centers: [], size: 0) }
        let points: [(CGFloat, CGFloat)]
        switch rank.rawValue {
        case 1:
            points = [(40, 56)]
        case 2:
            points = [(40, 34), (40, 78)]
        case 3:
            points = [(40, 30.5), (40, 56), (40, 81.5)]
        case 4:
            points = [(26, 34), (54, 34), (26, 78), (54, 78)]
        case 5:
            points = [(26, 34), (54, 34), (40, 56), (26, 78), (54, 78)]
        case 6:
            points = [(26, 34), (54, 34), (26, 56), (54, 56), (26, 78), (54, 78)]
        case 7:
            points = [(24, 34), (56, 34), (24, 56), (40, 56), (56, 56),
                      (24, 78), (56, 78)]
        case 8:
            points = [(24, 28), (56, 28), (40, 42), (24, 56), (56, 56),
                      (40, 70), (24, 84), (56, 84)]
        case 9:
            points = [(24, 30), (56, 30), (24, 47.33), (56, 47.33), (40, 56),
                      (24, 64.67), (56, 64.67), (24, 82), (56, 82)]
        case 10:
            points = [(24, 30), (56, 30), (40, 38.67), (24, 47.33), (56, 47.33),
                      (24, 64.67), (56, 64.67), (40, 73.33), (24, 82), (56, 82)]
        default:
            points = []
        }
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        let centers = points.map {
            CGPoint(x: rect.minX + $0.0 * sx, y: rect.minY + $0.1 * sy)
        }
        return AtelierPipLayout(centers: centers, size: size * min(sx, sy))
    }

    static func layout(_ rank: Rank) -> AtelierPipLayout {
        layout(rank, in: CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH))
    }
}

// MARK: - 코트 아트

enum AtelierCourtPaint {
    case inkFill
    case paperFill
    case inkStroke(CGFloat)
    case brassStroke(CGFloat)
}

struct AtelierCourtOp {
    let path: Path
    let paint: AtelierCourtPaint
}

/// K/Q/J 심볼릭 인물. 기존 `CardCourt`/`CourtOp`를 재사용하지 않고
/// 2톤(잉크/종이) 실루엣 + 얇은 브라스 강조선 1개로 단순화한다.
/// 좌표는 카드 표준 80×112, 상단 인물은 y 17~55 안에 둔다(반전 미러는 57~94).
enum AtelierCourtArt {
    static func ops(rank: Rank, suit: Suit) -> [AtelierCourtOp] {
        switch rank {
        case .king: return kingOps()
        case .queen: return queenOps()
        case .jack: return jackOps()
        default: return []
        }
    }

    private static func oval(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    /// 어깨: 목까지 이어지는 단순한 실루엣.
    private static func shoulders(top: CGFloat = 40.6, halfTop: CGFloat = 3.4,
                                  halfBottom: CGFloat = 13.5, bottom: CGFloat = 54) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 40 - halfTop - 0.4, y: top))
        p.addLine(to: CGPoint(x: 40 + halfTop + 0.4, y: top))
        p.addLine(to: CGPoint(x: 40 + halfTop + 0.2, y: top + 3.4))
        addCubicLines(&p, from: CGPoint(x: 40 + halfTop + 0.2, y: top + 3.4),
                      control1: CGPoint(x: 40 + 8.6, y: top + 4.4),
                      control2: CGPoint(x: 40 + 12.0, y: top + 7.0),
                      to: CGPoint(x: 40 + halfBottom, y: bottom))
        p.addLine(to: CGPoint(x: 40 - halfBottom, y: bottom))
        addCubicLines(&p, from: CGPoint(x: 40 - halfBottom, y: bottom),
                      control1: CGPoint(x: 40 - 12.0, y: top + 7.0),
                      control2: CGPoint(x: 40 - 8.6, y: top + 4.4),
                      to: CGPoint(x: 40 - halfTop - 0.2, y: top + 3.4))
        p.closeSubpath()
        return p
    }

    private static func paperCollar() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 36.7, y: 44.4))
        p.addLine(to: CGPoint(x: 43.3, y: 44.4))
        p.addLine(to: CGPoint(x: 40, y: 49.6))
        p.closeSubpath()
        return p
    }

    private static func kingOps() -> [AtelierCourtOp] {
        var ops: [AtelierCourtOp] = [
            AtelierCourtOp(path: shoulders(), paint: .inkFill),
            AtelierCourtOp(path: paperCollar(), paint: .paperFill),
            AtelierCourtOp(path: oval(cx: 40, cy: 34.2, rx: 5.4, ry: 6.4), paint: .paperFill),
            AtelierCourtOp(path: oval(cx: 40, cy: 34.2, rx: 5.4, ry: 6.4),
                           paint: .inkStroke(0.8)),
        ]
        // 3점 왕관
        var crown = Path()
        crown.move(to: CGPoint(x: 32.8, y: 28.8))
        crown.addLine(to: CGPoint(x: 30.3, y: 20.2))
        crown.addLine(to: CGPoint(x: 35.4, y: 23.6))
        crown.addLine(to: CGPoint(x: 40, y: 17.4))
        crown.addLine(to: CGPoint(x: 44.6, y: 23.6))
        crown.addLine(to: CGPoint(x: 49.7, y: 20.2))
        crown.addLine(to: CGPoint(x: 47.2, y: 28.8))
        crown.closeSubpath()
        ops.append(AtelierCourtOp(path: crown, paint: .inkFill))
        var band = Path()
        band.move(to: CGPoint(x: 33.2, y: 27.4))
        band.addLine(to: CGPoint(x: 46.8, y: 27.4))
        ops.append(AtelierCourtOp(path: band, paint: .brassStroke(0.6)))
        return ops
    }

    private static func queenOps() -> [AtelierCourtOp] {
        var ops: [AtelierCourtOp] = [
            AtelierCourtOp(path: shoulders(top: 41.2, halfTop: 3.1, halfBottom: 12.8),
                           paint: .inkFill),
            // 머리카락 실루엣
            AtelierCourtOp(path: oval(cx: 40, cy: 33.4, rx: 7.1, ry: 7.7), paint: .inkFill),
        ]
        var neck = Path()
        neck.move(to: CGPoint(x: 37.4, y: 39.6))
        neck.addLine(to: CGPoint(x: 42.6, y: 39.6))
        neck.addLine(to: CGPoint(x: 42.6, y: 44.0))
        neck.addLine(to: CGPoint(x: 37.4, y: 44.0))
        neck.closeSubpath()
        ops.append(AtelierCourtOp(path: neck, paint: .inkFill))
        ops.append(AtelierCourtOp(path: oval(cx: 40, cy: 34.4, rx: 4.8, ry: 5.9), paint: .paperFill))
        ops.append(AtelierCourtOp(path: oval(cx: 40, cy: 34.4, rx: 4.8, ry: 5.9),
                                  paint: .inkStroke(0.75)))
        ops.append(AtelierCourtOp(path: paperCollar(), paint: .paperFill))
        // 티아라
        var tiara = Path()
        tiara.move(to: CGPoint(x: 33.3, y: 28.4))
        tiara.addLine(to: CGPoint(x: 34.2, y: 22.9))
        tiara.addLine(to: CGPoint(x: 37.4, y: 25.4))
        tiara.addLine(to: CGPoint(x: 40, y: 20.5))
        tiara.addLine(to: CGPoint(x: 42.6, y: 25.4))
        tiara.addLine(to: CGPoint(x: 45.8, y: 22.9))
        tiara.addLine(to: CGPoint(x: 46.7, y: 28.4))
        tiara.closeSubpath()
        ops.append(AtelierCourtOp(path: tiara, paint: .inkFill))
        var accent = Path()
        accent.move(to: CGPoint(x: 33.7, y: 27.5))
        accent.addLine(to: CGPoint(x: 46.3, y: 27.5))
        ops.append(AtelierCourtOp(path: accent, paint: .brassStroke(0.55)))
        // 작은 꽃(머리카락 위)
        for i in 0..<5 {
            let a = CGFloat(i) / 5 * 2 * .pi - .pi / 2
            let path = oval(cx: 46.4 + cos(a) * 1.15, cy: 31.1 + sin(a) * 1.15, rx: 0.95, ry: 0.95)
            ops.append(AtelierCourtOp(path: path, paint: .paperFill))
        }
        ops.append(AtelierCourtOp(path: oval(cx: 46.4, cy: 31.1, rx: 0.8, ry: 0.8),
                                  paint: .inkFill))
        return ops
    }

    private static func jackOps() -> [AtelierCourtOp] {
        var ops: [AtelierCourtOp] = [
            AtelierCourtOp(path: shoulders(top: 41.0, halfTop: 3.2, halfBottom: 13.0),
                           paint: .inkFill),
            AtelierCourtOp(path: oval(cx: 40, cy: 34.4, rx: 5.2, ry: 6.1), paint: .paperFill),
            AtelierCourtOp(path: oval(cx: 40, cy: 34.4, rx: 5.2, ry: 6.1),
                           paint: .inkStroke(0.8)),
            AtelierCourtOp(path: paperCollar(), paint: .paperFill),
        ]
        // 깃털 베레모
        var beret = Path()
        beret.move(to: CGPoint(x: 32.6, y: 28.8))
        addQuadLines(&beret, from: CGPoint(x: 32.6, y: 28.8),
                     control: CGPoint(x: 34.0, y: 22.2),
                     to: CGPoint(x: 40.4, y: 21.2))
        addQuadLines(&beret, from: CGPoint(x: 40.4, y: 21.2),
                     control: CGPoint(x: 46.8, y: 21.8),
                     to: CGPoint(x: 47.4, y: 27.4))
        addQuadLines(&beret, from: CGPoint(x: 47.4, y: 27.4),
                     control: CGPoint(x: 44.0, y: 25.4),
                     to: CGPoint(x: 40.0, y: 27.2))
        addQuadLines(&beret, from: CGPoint(x: 40.0, y: 27.2),
                     control: CGPoint(x: 36.0, y: 25.6),
                     to: CGPoint(x: 32.6, y: 28.8))
        beret.closeSubpath()
        ops.append(AtelierCourtOp(path: beret, paint: .inkFill))
        var feather = Path()
        feather.move(to: CGPoint(x: 45.6, y: 22.6))
        addQuadLines(&feather, from: CGPoint(x: 45.6, y: 22.6),
                     control: CGPoint(x: 48.8, y: 18.6),
                     to: CGPoint(x: 51.2, y: 18.0))
        addQuadLines(&feather, from: CGPoint(x: 51.2, y: 18.0),
                     control: CGPoint(x: 49.2, y: 22.0),
                     to: CGPoint(x: 45.6, y: 22.6))
        feather.closeSubpath()
        ops.append(AtelierCourtOp(path: feather, paint: .inkFill))
        var band = Path()
        band.move(to: CGPoint(x: 33.4, y: 27.7))
        addQuadLines(&band, from: CGPoint(x: 33.4, y: 27.7),
                     control: CGPoint(x: 40.0, y: 25.4),
                     to: CGPoint(x: 46.8, y: 27.6))
        ops.append(AtelierCourtOp(path: band, paint: .brassStroke(0.55)))
        return ops
    }
}

// MARK: - 그리기

/// Atelier 앞면을 벡터로 그린다. 실제 보드에서는 `CardFaceImage`가 한 번 구워 캐시한
/// 결과만 사용하고, 이 함수는 굽기와 자체 검사에서만 호출된다.
func drawAtelierCardFaceVector(_ ctx: inout GraphicsContext, card: Card,
                               rect: CGRect, treasure: Bool) {
    let color = card.isRed ? Palette.atelierRed : Palette.atelierInk
    let standard = CGRect(x: 0, y: 0, width: Metrics.cardW, height: Metrics.cardH)

    var g = ctx
    g.translateBy(x: rect.minX, y: rect.minY)
    g.scaleBy(x: rect.width / Metrics.cardW, y: rect.height / Metrics.cardH)

    // 1) 종이 — 아이보리 3스톱 세로 그라디언트.
    let body = Path(roundedRect: standard.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 7)
    g.fill(body, with: .linearGradient(
        Gradient(stops: [
            .init(color: Palette.atelierPaperTop, location: 0),
            .init(color: Palette.atelierPaper, location: 0.55),
            .init(color: Palette.atelierPaperBottom, location: 1),
        ]),
        startPoint: CGPoint(x: 40, y: 0),
        endPoint: CGPoint(x: 40, y: 112)))

    // 2) 엣지 — 0.75pt 외곽 + 상단 0.5pt 하이라이트 + 하단 0.75pt 그늘.
    g.stroke(body, with: .color(Palette.atelierEdge), lineWidth: 0.75)
    g.stroke(body, with: .linearGradient(
        Gradient(colors: [Palette.atelierEdgeLight, Palette.atelierEdgeLight.opacity(0)]),
        startPoint: CGPoint(x: 40, y: 0), endPoint: CGPoint(x: 40, y: 12)),
        lineWidth: 0.5)
    g.stroke(body, with: .linearGradient(
        Gradient(colors: [Palette.atelierEdgeShade.opacity(0), Palette.atelierEdgeShade]),
        startPoint: CGPoint(x: 40, y: 98), endPoint: CGPoint(x: 40, y: 112)),
        lineWidth: 0.75)

    // 3) 몸통.
    if card.rank == .ace {
        let ring = polygonCircle(cx: 40, cy: 56, r: 20)
        g.stroke(ring, with: .color(color.opacity(0.35)), lineWidth: 0.45)
        if let suit = AtelierSuitArt.path(card.suit, cx: 40, cy: 56, size: 30) {
            g.fill(suit, with: .color(color))
        }
    } else if card.rank.rawValue > 10 {
        drawAtelierCourt(&g, rank: card.rank, suit: card.suit, ink: color)
    } else {
        let layout = AtelierPipLayout.layout(card.rank, in: standard)
        var pips = Path()
        for center in layout.centers {
            if let pip = AtelierSuitArt.path(card.suit, cx: center.x, cy: center.y,
                                             size: layout.size) {
                pips.addPath(pip)
            }
        }
        g.fill(pips, with: .color(color))
    }

    // 4) 코너 인덱스 — 좌상단 + 카드 중심 180° 미러.
    let glyph = AtelierCornerIndex.glyph(card.rank)
    let suitTop = AtelierSuitArt.path(card.suit,
                                      cx: AtelierCornerIndex.suitCenter.x,
                                      cy: AtelierCornerIndex.suitCenter.y,
                                      size: AtelierCornerIndex.suitSize) ?? Path()
    let bottom = AtelierCornerIndex.bottomTransform
    g.fill(glyph.path, with: .color(color))
    g.fill(suitTop, with: .color(color))
    g.fill(glyph.path.applying(bottom), with: .color(color))
    g.fill(suitTop.applying(bottom), with: .color(color))

    // 5) 보물 표시.
    if treasure { drawTreasureMark(&g, rect: standard) }
}

private func drawAtelierCourt(_ g: inout GraphicsContext, rank: Rank, suit: Suit,
                              ink: Color) {
    let panel = Path(roundedRect: AtelierCornerIndex.courtPanel,
                     cornerRadius: AtelierCornerIndex.courtPanelRadius)
    g.fill(panel, with: .color(Palette.atelierPaper))
    g.stroke(panel, with: .color(ink), lineWidth: 0.6)

    let innerRect = AtelierCornerIndex.courtInnerPanel
    let inner = Path(roundedRect: innerRect,
                     cornerRadius: AtelierCornerIndex.courtInnerRadius)
    g.stroke(inner, with: .color(Palette.atelierBrass.opacity(0.8)), lineWidth: 0.35)

    let ops = AtelierCourtArt.ops(rank: rank, suit: suit)
    var clipped = g
    clipped.clip(to: inner)
    let mirror = AtelierCornerIndex.bottomTransform
    for op in ops {
        drawAtelierCourtOp(op, in: &clipped, ink: ink)
        drawAtelierCourtOp(AtelierCourtOp(path: op.path.applying(mirror), paint: op.paint),
                           in: &clipped, ink: ink)
    }
}

private func drawAtelierCourtOp(_ op: AtelierCourtOp, in g: inout GraphicsContext,
                                ink: Color) {
    switch op.paint {
    case .inkFill:
        g.fill(op.path, with: .color(ink))
    case .paperFill:
        g.fill(op.path, with: .color(Palette.atelierPaperTop))
    case .inkStroke(let width):
        g.stroke(op.path, with: .color(ink),
                 style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    case .brassStroke(let width):
        g.stroke(op.path, with: .color(Palette.atelierBrass.opacity(0.8)),
                 style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}
