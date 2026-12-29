// AccessibilityText.swift — VoiceOver가 읽는 카드·자리·판 문구(현지화).

import Foundation
import MSolitaireKit

enum AccessibilityText {
    static var boardHint: String { L("a11y.board.hint") }
    static var cardHint: String { L("a11y.card.hint") }

    static func pileName(_ pile: PileID) -> String {
        switch pile.kind {
        case .stock: return L("a11y.pile.stock")
        case .waste: return L("a11y.pile.waste")
        case .foundation: return LF("a11y.pile.foundation", pile.index + 1)
        case .tableau: return LF("a11y.pile.tableau", pile.index + 1)
        case .freeCell: return LF("a11y.pile.freeCell", pile.index + 1)
        case .pyramid: return LF("a11y.pile.pyramid", pile.index + 1)
        case .peak: return LF("a11y.pile.peak", pile.index + 1)
        }
    }

    static func suitName(_ suit: Suit) -> String {
        switch suit {
        case .clubs: return L("suit.clubs")
        case .diamonds: return L("suit.diamonds")
        case .hearts: return L("suit.hearts")
        case .spades: return L("suit.spades")
        }
    }

    static func rankName(_ rank: Rank) -> String {
        switch rank {
        case .ace: return L("a11y.rank.ace")
        case .jack: return L("a11y.rank.jack")
        case .queen: return L("a11y.rank.queen")
        case .king: return L("a11y.rank.king")
        default: return String(rank.rawValue)
        }
    }

    static func cardLabel(card: Card, pile: PileID, faceUp: Bool) -> String {
        let place = pileName(pile)
        guard faceUp else { return LF("a11y.card.faceDown", place) }
        return LF("a11y.card.faceUp", place, rankName(card.rank), suitName(card.suit))
    }

    static func cardLabel(for spot: CardSpot) -> String {
        cardLabel(card: spot.card, pile: spot.pile, faceUp: spot.card.isFaceUp)
    }
}
