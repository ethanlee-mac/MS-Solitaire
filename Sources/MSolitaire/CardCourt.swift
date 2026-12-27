// CardCourt.swift — 코트 카드(K/Q/J)의 심볼릭 아트.
//
// `_workspace/card-mockup-v2.html`의 `courtTop` SVG(경로·원·타원·작은 무늬)를
// SwiftUI Path로 옮긴 것이다. 카드마다 다시 만들지 않고 CardFaceGeometryCache가
// (랭크, 무늬)별로 한 번만 만들어 둔다.

import SwiftUI
import MSolitaireKit

enum CourtPaint {
    case inkFill
    case inkStroke(CGFloat)
    case goldFill
    case goldStroke(CGFloat)
    case paperFill
    case paperStroke(CGFloat)
}

struct CourtOp {
    let path: Path
    let paint: CourtPaint
    let opacity: CGFloat
    let roundCap: Bool

    init(_ path: Path, _ paint: CourtPaint, opacity: CGFloat = 1, roundCap: Bool = false) {
        self.path = path
        self.paint = paint
        self.opacity = opacity
        self.roundCap = roundCap
    }
}

/// `svgPath`가 읽는 최소 SVG 경로 명령(M/L/H/V/C/Q/Z 및 상대 명령).
private struct SVGScanner {
    let chars: [Character]
    var index = 0

    init(_ text: String) { chars = Array(text) }

    mutating func skipSeparators() {
        while index < chars.count, chars[index] == " " || chars[index] == "," ||
                chars[index] == "\n" || chars[index] == "\t" {
            index += 1
        }
    }

    mutating func hasMore() -> Bool {
        skipSeparators()
        return index < chars.count
    }

    func peekIsCommand() -> Bool {
        var i = index
        while i < chars.count, chars[i] == " " || chars[i] == "," ||
                chars[i] == "\n" || chars[i] == "\t" {
            i += 1
        }
        return i < chars.count && chars[i].isLetter
    }

    mutating func nextCommand() -> Character? {
        skipSeparators()
        guard index < chars.count, chars[index].isLetter else { return nil }
        let c = chars[index]
        index += 1
        return c
    }

    mutating func nextNumber() -> CGFloat? {
        skipSeparators()
        guard index < chars.count else { return nil }
        let start = index
        if chars[index] == "-" || chars[index] == "+" { index += 1 }
        var sawDigit = false
        while index < chars.count {
            let ch = chars[index]
            if ch.isNumber {
                sawDigit = true
                index += 1
            } else if ch == "." {
                index += 1
            } else {
                break
            }
        }
        guard sawDigit, let value = Double(String(chars[start..<index])) else { return nil }
        return CGFloat(value)
    }
}

/// SVG 경로 문자열을 SwiftUI Path로 바꾼다. 곡선은 미리 촘촘한 폴리라인으로 편다
/// (Canvas 타일 캐시에서 곡선 채움 가장자리에 생기는 흰 틈을 피한다).
func svgPath(_ d: String) -> Path {
    var scanner = SVGScanner(d)
    var path = Path()
    var current = CGPoint.zero
    var subpathStart = CGPoint.zero
    var command: Character = "M"

    func point(_ dx: CGFloat = 0, _ dy: CGFloat = 0, relative: Bool) -> CGPoint? {
        guard let x = scanner.nextNumber(), let y = scanner.nextNumber() else { return nil }
        return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
    }
    func number() -> CGFloat? { scanner.nextNumber() }

    while scanner.hasMore() {
        if scanner.peekIsCommand() {
            guard let next = scanner.nextCommand() else { break }
            command = next
        }
        switch command {
        case "M", "m":
            let relative = command == "m"
            guard let p = point(relative: relative) else { return path }
            current = p
            subpathStart = p
            path.move(to: p)
            command = relative ? "l" : "L"
        case "L", "l":
            guard let p = point(relative: command == "l") else { return path }
            path.addLine(to: p)
            current = p
        case "H", "h":
            guard let x = number() else { return path }
            current = CGPoint(x: command == "h" ? current.x + x : x, y: current.y)
            path.addLine(to: current)
        case "V", "v":
            guard let y = number() else { return path }
            current = CGPoint(x: current.x, y: command == "v" ? current.y + y : y)
            path.addLine(to: current)
        case "Q", "q":
            let relative = command == "q"
            guard let cx = number(), let cy = number(),
                  let x = number(), let y = number() else { return path }
            let control = relative ? CGPoint(x: current.x + cx, y: current.y + cy)
                                   : CGPoint(x: cx, y: cy)
            let end = relative ? CGPoint(x: current.x + x, y: current.y + y)
                               : CGPoint(x: x, y: y)
            addQuadLines(&path, from: current, control: control, to: end)
            current = end
        case "C", "c":
            let relative = command == "c"
            guard let c1x = number(), let c1y = number(),
                  let c2x = number(), let c2y = number(),
                  let x = number(), let y = number() else { return path }
            let c1 = relative ? CGPoint(x: current.x + c1x, y: current.y + c1y)
                              : CGPoint(x: c1x, y: c1y)
            let c2 = relative ? CGPoint(x: current.x + c2x, y: current.y + c2y)
                              : CGPoint(x: c2x, y: c2y)
            let end = relative ? CGPoint(x: current.x + x, y: current.y + y)
                               : CGPoint(x: x, y: y)
            addCubicLines(&path, from: current, control1: c1, control2: c2, to: end)
            current = end
        case "Z", "z":
            path.closeSubpath()
            current = subpathStart
        default:
            return path
        }
    }
    return path
}

// MARK: - 작은 도형 도우미

func courtCircle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
    polygonCircle(cx: cx, cy: cy, r: r)
}

/// 축이 (rx, ry)이고 중심 (cx, cy)에서 `degrees`만큼 돌린 타원.
func courtEllipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat,
                  degrees: CGFloat = 0) -> Path {
    let segments = 40
    let angle = degrees * .pi / 180
    let cosA = cos(angle), sinA = sin(angle)
    var path = Path()
    for i in 0..<segments {
        let t = CGFloat(i) / CGFloat(segments) * 2 * .pi
        let x = cos(t) * rx, y = sin(t) * ry
        let p = CGPoint(x: cx + x * cosA - y * sinA, y: cy + x * sinA + y * cosA)
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

/// 꼭짓점이 뾰족한 직선 마름모(뒷면 메달리온·에이스 장식용).
func courtDiamond(cx: CGFloat, cy: CGFloat, half: CGFloat) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: cx, y: cy - half))
    path.addLine(to: CGPoint(x: cx + half, y: cy))
    path.addLine(to: CGPoint(x: cx, y: cy + half))
    path.addLine(to: CGPoint(x: cx - half, y: cy))
    path.closeSubpath()
    return path
}

/// 카드 중심(40,56) 기준 180° 회전. 아래쪽 코트 아트·인덱스에 쓴다.
func rotated180AboutCenter(_ path: Path, cx: CGFloat = 40, cy: CGFloat = 56) -> Path {
    path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: cx * 2, ty: cy * 2))
}

/// 카드 중심(40,56) 기준 확대/축소.
func scaledAboutCenter(_ path: Path, scale: CGFloat, cx: CGFloat = 40, cy: CGFloat = 56) -> Path {
    path.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                    tx: cx * (1 - scale), ty: cy * (1 - scale)))
}

// MARK: - 코트 아트

enum CourtArt {
    /// 한 코트 카드의 장식 목록(정방향 1벌, 0.95배율은 호출부에서 적용).
    static func ops(rank: Rank, suit: Suit) -> [CourtOp] {
        switch rank {
        case .king: return king(suit: suit)
        case .queen: return queen(suit: suit)
        case .jack: return jack(suit: suit)
        default: return []
        }
    }

    private static func inkFill(_ d: String) -> CourtOp { CourtOp(svgPath(d), .inkFill) }
    private static func inkStroke(_ d: String, _ width: CGFloat,
                                  round: Bool = false) -> CourtOp {
        CourtOp(svgPath(d), .inkStroke(width), roundCap: round)
    }
    private static func goldFill(_ d: String) -> CourtOp { CourtOp(svgPath(d), .goldFill) }
    private static func goldStroke(_ d: String, _ width: CGFloat,
                                   round: Bool = false) -> CourtOp {
        CourtOp(svgPath(d), .goldStroke(width), roundCap: round)
    }
    private static func goldCircle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CourtOp {
        CourtOp(courtCircle(cx, cy, r), .goldFill)
    }
    private static func inkCircle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CourtOp {
        CourtOp(courtCircle(cx, cy, r), .inkFill)
    }
    private static func paperCircle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CourtOp {
        CourtOp(courtCircle(cx, cy, r), .paperFill)
    }

    /// 세 코트 카드가 함께 쓰는 얼굴 타원(종이색 바탕 + 잉크 테두리).
    private static func face() -> [CourtOp] {
        let ellipse = courtEllipse(cx: 40, cy: 32.8, rx: 5.7, ry: 6.2)
        return [CourtOp(ellipse, .paperFill), CourtOp(ellipse, .inkStroke(0.8))]
    }

    private static func suitPaper(_ suit: Suit, cx: CGFloat, cy: CGFloat, size: CGFloat) -> CourtOp {
        CourtOp(suitPath(suit, cx: cx, cy: cy, size: size) ?? Path(), .paperFill)
    }

    private static func neckRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> [CourtOp] {
        let rect = Path(CGRect(x: x, y: y, width: w, height: h))
        return [CourtOp(rect, .paperFill), CourtOp(rect, .inkStroke(0.55))]
    }

    private static func king(suit: Suit) -> [CourtOp] {
        var ops: [CourtOp] = []
        // 홀 sceptre
        ops.append(goldStroke("M53.4,56 L57.2,32.4", 1.25, round: true))
        ops.append(goldCircle(57.5, 30.6, 1.9))
        // 어깨·가슴
        ops.append(inkFill("M30.8,42.6 Q23.4,45.4 20.4,56 L59.6,56 Q56.6,45.4 49.2,42.6 Q45.2,44.8 40,44.8 Q34.8,44.8 30.8,42.6 Z"))
        ops += neckRect(37.1, 39.2, 5.8, 4.4)
        ops.append(goldStroke("M32.8,43.6 Q36.4,46.4 40,47.1 Q43.6,46.4 47.2,43.6", 0.9))
        ops += face()
        // 머리카락·수염
        ops.append(inkFill("M33.9,32.2 Q33.2,27.4 36.4,25.8 Q34.8,28.4 35.2,31.6 Z"))
        ops.append(inkFill("M46.1,32.2 Q46.8,27.4 43.6,25.8 Q45.2,28.4 44.8,31.6 Z"))
        ops.append(inkFill("M34.4,33.8 C34.6,38.8 36.9,41.2 40,41.2 C43.1,41.2 45.4,38.8 45.6,33.8 C44.2,35.6 42.5,36.5 40,36.5 C37.5,36.5 35.8,35.6 34.4,33.8 Z"))
        ops.append(inkFill("M36.7,32.5 Q40,34.3 43.3,32.5 Q40,33.3 36.7,32.5 Z"))
        // 왕관
        ops.append(inkFill("M29.8,24 L29.8,17 L34.3,20.8 L40,15.5 L45.7,20.8 L50.2,17 L50.2,24 Z"))
        ops.append(CourtOp(Path(roundedRect: CGRect(x: 29.8, y: 23.8, width: 20.4, height: 2.2),
                                cornerRadius: 0.5), .goldFill))
        ops.append(goldCircle(29.8, 16.3, 0.85))
        ops.append(goldCircle(40, 15.5, 0.95))
        ops.append(goldCircle(50.2, 16.3, 0.85))
        ops.append(paperCircle(35, 22.6, 0.55))
        ops.append(paperCircle(40, 22.6, 0.55))
        ops.append(paperCircle(45, 22.6, 0.55))
        ops.append(suitPaper(suit, cx: 40, cy: 51.4, size: 7.6))
        return ops
    }

    private static func queen(suit: Suit) -> [CourtOp] {
        var ops: [CourtOp] = []
        // 꽃 홀
        ops.append(goldStroke("M25.2,54 Q23.6,43 25.2,35.4", 0.9, round: true))
        ops.append(inkFill("M25.2,45.5 Q28.2,44.6 29.6,46.6 Q27,47.6 25.2,46.4 Z"))
        for i in 0..<5 {
            let a = (-90 + CGFloat(i) * 72) * .pi / 180
            ops.append(inkCircle(25.2 + cos(a) * 1.7, 33.6 + sin(a) * 1.7, 1.35))
        }
        ops.append(goldCircle(25.2, 33.6, 0.85))
        // 머리카락·드레스
        ops.append(inkFill("M33,27.4 Q31.8,34.5 31.6,42.6 Q33.6,45 36.2,43.2 L36.6,31.8 Q37.4,27.8 40,27.8 Q42.6,27.8 43.4,31.8 L43.8,43.2 Q46.4,45 48.4,42.6 Q48.2,34.5 47,27.4 Q44.2,24.8 40,24.8 Q35.8,24.8 33,27.4 Z"))
        ops.append(inkFill("M33,43 Q26.6,45.8 23.2,56 L56.8,56 Q53.4,45.8 47,43 Q44.2,45 40,45 Q35.8,45 33,43 Z"))
        ops += neckRect(37.3, 38.5, 5.4, 4.4)
        ops.append(goldStroke("M33.4,43.8 Q40,48.2 46.6,43.8", 0.9))
        ops.append(suitPaper(suit, cx: 40, cy: 51, size: 7.8))
        ops += face()
        // 앞머리·귀걸이
        ops.append(inkFill("M34.8,30.8 Q35.6,26.6 40,27 Q44.4,26.6 45.2,30.8 Q42.2,28.5 40,29.5 Q37.6,28.5 34.8,30.8 Z"))
        ops.append(goldCircle(34.5, 35.1, 0.78))
        ops.append(goldCircle(45.5, 35.1, 0.78))
        // 티아라
        ops.append(inkFill("M33.8,26.1 L34.9,20.8 L37.4,23.4 L40,19.1 L42.6,23.4 L45.1,20.8 L46.2,26.1 Z"))
        ops.append(CourtOp(Path(roundedRect: CGRect(x: 33.8, y: 25.7, width: 12.4, height: 1.9),
                                cornerRadius: 0.5), .goldFill))
        ops.append(goldCircle(34.9, 19.9, 0.8))
        ops.append(goldCircle(40, 18.1, 1))
        ops.append(goldCircle(45.1, 19.9, 0.8))
        return ops
    }

    private static func jack(suit: Suit) -> [CourtOp] {
        var ops: [CourtOp] = []
        // 깃털 장식
        ops.append(goldStroke("M56.4,56 L56.4,22.6", 1.15, round: true))
        ops.append(goldFill("M56.4,20.2 L58.2,22.4 L56.4,24.6 L54.6,22.4 Z"))
        ops.append(inkFill("M56.4,25.6 L62.4,27.6 L56.4,31 Z"))
        ops.append(goldStroke("M56.4,27.6 L62.4,27.6", 0.55))
        // 가슴
        ops.append(inkFill("M31,42.4 Q24,45.2 21.2,56 L58.8,56 Q56,45.2 49,42.4 Q45.2,44.8 40,45.8 Q34.8,44.8 31,42.4 Z"))
        ops += neckRect(37.2, 38.8, 5.6, 4.4)
        ops.append(goldStroke("M33.6,43.6 L40,48.2 L46.4,43.6", 0.9))
        ops.append(suitPaper(suit, cx: 40, cy: 51.2, size: 7.6))
        ops += face()
        // 머리카락
        ops.append(inkFill("M34.4,31.8 Q33.4,27.8 36.2,26.4 Q35,29 35.4,31.4 Z"))
        ops.append(inkFill("M45.6,31.8 Q46.6,27.8 43.8,26.4 Q45,29 44.6,31.4 Z"))
        // 베레모와 깃털
        ops.append(inkFill("M30.8,25.8 Q29.9,20.4 35.4,18.4 Q42.4,16.3 49.6,19.6 Q53,21.6 51.6,24.6 Q47,23.2 43.2,24 Q37,25.2 32.6,26.2 Z"))
        ops.append(goldStroke("M31.8,25.2 Q39,23.4 46,23.4 Q49,23.6 51.2,24.8", 0.65))
        ops.append(inkFill("M47.6,19.6 Q51.4,14.6 57.8,16 Q53.4,20 49.4,22 Z"))
        ops.append(goldStroke("M49.6,20.8 Q53,17.6 56.4,16.6", 0.5))
        ops.append(goldCircle(40, 20.8, 0.75))
        return ops
    }
}
