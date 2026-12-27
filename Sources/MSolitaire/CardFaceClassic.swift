// CardFaceClassic.swift — 카드 앞면 클래식(이전 디자인).
//
// 흰 바탕·회색 테두리·시스템 산세리프 13pt 코너 인덱스·글자 코트(K/Q/J)·
// 이전 핍 배치. v0.9.2까지의 `CardArt.swift` 렌더를 그대로 옮겨 온다.

import SwiftUI
import AppKit
import MSolitaireKit

enum CardFonts {
    static let corner = Font.system(size: ClassicCardCornerIndex.fontSize, weight: .bold)
    static let court = Font.system(size: 30, weight: .bold)
}

/// 클래식 코너 인덱스(랭크 숫자 + 작은 무늬)의 기준 좌표와 점유 영역.
enum ClassicCardCornerIndex {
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
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        return CGRect(x: rect.minX + rankOrigin.x * sx, y: rect.minY + rankOrigin.y * sy,
                      width: size.width * sx, height: size.height * sy)
    }

    /// 모서리 작은 무늬가 차지하는 정사각형(모든 무늬 글리프의 단위 bbox는 ±0.5).
    static func suitRect(in rect: CGRect) -> CGRect {
        let sx = rect.width / Metrics.cardW
        let sy = rect.height / Metrics.cardH
        let cx = rect.minX + suitCenter.x * sx
        let cy = rect.minY + suitCenter.y * sy
        return CGRect(x: cx - suitSize * sx / 2, y: cy - suitSize * sy / 2,
                      width: suitSize * sx, height: suitSize * sy)
    }

    /// 반대편(오른쪽 아래) 모서리로 180° 뒤집은 사각형.
    static func mirrored(_ box: CGRect, in rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + rect.maxX - box.maxX,
               y: rect.minY + rect.maxY - box.maxY,
               width: box.width, height: box.height)
    }
}

/// 클래식 앞면의 무늬·핍 경로를 카드 표준 크기(원점 0,0)로 한 번 만들어 둔다.
struct ClassicCardFaceGeometry {
    let size: CGSize
    let cornerSuitTop: Path
    let cornerSuitBottom: Path
    let body: Path
    let centerSuit: Path?
    let isCourt: Bool
}

enum ClassicCardFaceGeometryCache {
    private final class Storage: @unchecked Sendable {
        private let lock = NSLock()
        private var cache: [Int: ClassicCardFaceGeometry] = [:]

        func geometry(rank: Rank, suit: Suit) -> ClassicCardFaceGeometry {
            let key = rank.rawValue * 4 + suit.rawValue
            lock.lock()
            defer { lock.unlock() }
            if let hit = cache[key] { return hit }

            let size = CGSize(width: Metrics.cardW, height: Metrics.cardH)
            let rect = CGRect(origin: .zero, size: size)
            let top = suitPath(suit,
                               cx: ClassicCardCornerIndex.suitCenter.x,
                               cy: ClassicCardCornerIndex.suitCenter.y,
                               size: ClassicCardCornerIndex.suitSize) ?? Path()
            let bottom = suitPath(suit,
                                  cx: size.width - ClassicCardCornerIndex.suitCenter.x,
                                  cy: size.height - ClassicCardCornerIndex.suitCenter.y,
                                  size: ClassicCardCornerIndex.suitSize) ?? Path()
            let isCourt = rank == .king || rank == .queen || rank == .jack
            let body: Path
            let center: Path?
            if isCourt {
                let inner = CGRect(x: 14, y: 16,
                                   width: size.width - 28, height: size.height - 32)
                body = Path(roundedRect: inner, cornerRadius: 5)
                center = suitPath(suit, cx: rect.midX, cy: rect.midY + 26, size: 20)
            } else {
                let layout = classicPipLayout(rank: rank, in: rect)
                var pips = Path()
                for point in layout.centers {
                    if let pip = suitPath(suit, cx: point.x, cy: point.y, size: layout.size) {
                        pips.addPath(pip)
                    }
                }
                body = pips
                center = nil
            }
            let geometry = ClassicCardFaceGeometry(size: size, cornerSuitTop: top,
                                                   cornerSuitBottom: bottom, body: body,
                                                   centerSuit: center, isCourt: isCourt)
            cache[key] = geometry
            return geometry
        }

        func count() -> Int {
            lock.lock()
            defer { lock.unlock() }
            return cache.count
        }
    }

    private static let storage = Storage()

    static func geometry(rank: Rank, suit: Suit) -> ClassicCardFaceGeometry {
        storage.geometry(rank: rank, suit: suit)
    }

    /// 자체 검사용: 캐시에 올라간 클래식 앞면 기하 개수.
    static func cachedGeometryCount() -> Int {
        storage.count()
    }
}

func drawClassicCardFace(_ ctx: inout GraphicsContext, card: Card, rect: CGRect,
                         treasure: Bool = false) {
    let color = card.isRed ? Palette.red : Palette.black
    let x = rect.minX, y = rect.minY
    let frame = cardRect(rect)
    ctx.fill(frame, with: .color(Palette.cardFace))
    ctx.stroke(frame, with: .color(Palette.cardLine), lineWidth: 1)

    let geometry = ClassicCardFaceGeometryCache.geometry(rank: card.rank, suit: card.suit)
    let transform: CGAffineTransform
    if rect.width == geometry.size.width && rect.height == geometry.size.height {
        transform = CGAffineTransform(translationX: x, y: y)
    } else {
        transform = CGAffineTransform(translationX: x, y: y)
            .scaledBy(x: rect.width / geometry.size.width,
                      y: rect.height / geometry.size.height)
    }

    ctx.draw(Text(card.rank.label).font(CardFonts.corner).foregroundStyle(color),
             at: CGPoint(x: x + ClassicCardCornerIndex.rankOrigin.x,
                         y: y + ClassicCardCornerIndex.rankOrigin.y), anchor: .topLeading)
    ctx.fill(geometry.cornerSuitTop.applying(transform), with: .color(color))
    ctx.draw(Text(card.rank.label).font(CardFonts.corner).foregroundStyle(color),
             at: CGPoint(x: x + rect.width - ClassicCardCornerIndex.rankOrigin.x,
                         y: y + rect.height - ClassicCardCornerIndex.rankOrigin.y),
             anchor: .bottomTrailing)
    ctx.fill(geometry.cornerSuitBottom.applying(transform), with: .color(color))

    if geometry.isCourt {
        ctx.stroke(geometry.body.applying(transform), with: .color(color), lineWidth: 1)
        ctx.draw(Text(card.rank.label).font(CardFonts.court).foregroundStyle(color),
                 at: CGPoint(x: rect.midX, y: rect.midY - 14), anchor: .center)
        if let center = geometry.centerSuit {
            ctx.fill(center.applying(transform), with: .color(color))
        }
    } else {
        // 핍은 카드마다 한 Path로 합쳐 한 번만 채운다.
        ctx.fill(geometry.body.applying(transform), with: .color(color))
    }

    if treasure { drawTreasureMark(&ctx, rect: rect) }
}

/// 클래식 핍 배치(이전 디자인 그대로).
///
/// - 4~6: 핍 20pt·여백 29 → 첫 핍 왼쪽 끝 19pt.
/// - 7·8: 핍 15pt·가로 24·세로 32.
/// - 9·10: 핍 14pt·가로 24·세로 32.
func classicPipLayout(rank: Rank, in rect: CGRect) -> (centers: [CGPoint], size: CGFloat) {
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
