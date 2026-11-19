import Foundation
import GobEngine

/// One person at a shared table, identified the same way on every phone.
nonisolated struct TablePerson: Codable, Equatable, Sendable {
    var token: String
    var name: String
}

/// What phones send each other. The deal seed makes every copy of the round identical,
/// so later messages only need to name the card that was played.
nonisolated enum TableMessage: Codable, Sendable {
    case hello(token: String, name: String)
    /// Seat order. The first person deals and leads the bookkeeping.
    case roster(people: [TablePerson], rounds: Int)
    case deal(seed: UInt64, round: Int, dealer: Int, ruleMods: Bool)
    case play(card: Int, target: Int?)
    case flip(target: Int?)
    /// Ask the host for the next deal, or a fresh match.
    case again
    case leave(name: String)
}

extension Card {
    static func with(id: Int) -> Card? {
        guard (0..<52).contains(id), let suit = Suit(rawValue: id / 13) else { return nil }
        return Card(rank: id % 13 + 1, suit: suit)
    }
}

nonisolated enum TablePlace: String, Sendable {
    case solo, nearby, online

    var title: String {
        switch self {
        case .solo: "Solo"
        case .nearby: "Nearby"
        case .online: "Online"
        }
    }
}
