public enum Suit: Int, CaseIterable, Codable, Hashable, Sendable {
    case spades, hearts, clubs, diamonds

    public var isBlack: Bool { self == .spades || self == .clubs }

    public var symbol: String {
        switch self {
        case .spades: "♠"
        case .hearts: "♥"
        case .clubs: "♣"
        case .diamonds: "♦"
        }
    }
}

public struct Card: Hashable, Codable, Identifiable, Sendable, CustomStringConvertible {
    /// 1 (ace) through 13 (king).
    public let rank: Int
    public let suit: Suit

    public init(rank: Int, suit: Suit) {
        precondition((1...13).contains(rank), "rank must be 1...13")
        self.rank = rank
        self.suit = suit
    }

    /// Stable index in 0..<52.
    public var id: Int { suit.rawValue * 13 + rank - 1 }

    public var rankLabel: String {
        switch rank {
        case 1: "A"
        case 11: "J"
        case 12: "Q"
        case 13: "K"
        default: String(rank)
        }
    }

    public var description: String { rankLabel + suit.symbol }

    public static let aceOfSpadesPoints = 50

    /// Classic scoring: only black cards count.
    /// Black 2-9 score face value, black 10-K score 10, the ace of spades scores 50.
    /// Every red card and the ace of clubs score nothing.
    /// With rule mods on, `points(ruleMods:)` makes the ace of clubs worth half the ace of spades.
    public var points: Int { points(ruleMods: false) }

    public func points(ruleMods: Bool) -> Int {
        guard suit.isBlack else { return 0 }
        switch rank {
        case 1:
            if suit == .spades { return Self.aceOfSpadesPoints }
            return ruleMods ? Self.aceOfSpadesPoints / 2 : 0
        case 2...9: return rank
        default: return 10
        }
    }

    /// Ace through nine capture a card that sums with them to ten.
    /// Tens and picture cards capture only their own rank.
    public func captures(_ other: Card) -> Bool {
        if rank >= 10 || other.rank >= 10 { return rank == other.rank }
        return rank + other.rank == 10
    }

    /// Ranks that capture their own rank: 5, 10, J, Q, K.
    public var pairsWithOwnRank: Bool { rank == 5 || rank >= 10 }

    public static let fullDeck: [Card] = Suit.allCases.flatMap { suit in
        (1...13).map { Card(rank: $0, suit: suit) }
    }

    /// Sum of classic `points` across the whole deck, before rule mods.
    public static let totalPoints = 218

    /// Deck total with or without the ace-of-clubs mod. Multiplier marks are not included.
    public static func totalPoints(ruleMods: Bool) -> Int {
        totalPoints + (ruleMods ? aceOfSpadesPoints / 2 : 0)
    }
}
