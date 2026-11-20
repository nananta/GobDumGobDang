import Foundation
import GobEngine

nonisolated enum FrogStyle: String, CaseIterable, Sendable {
    case jade, black, red, gold
}

/// A player at the table. In a solo match seat 0 is the person holding the phone.
nonisolated struct Seat: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let frog: FrogStyle
    /// The person holding this phone. Remote players are human too, but they are not local.
    let isLocal: Bool

    var isHuman: Bool { isLocal }

    /// Dum (ดำ, black), Dang (แดง, red) and Thong (ทอง, gold) join in that order.
    static func table(opponents: Int) -> [Seat] {
        let everyone = [
            Seat(id: 0, name: "You", frog: .jade, isLocal: true),
            Seat(id: 1, name: "Dum", frog: .black, isLocal: false),
            Seat(id: 2, name: "Dang", frog: .red, isLocal: false),
            Seat(id: 3, name: "Thong", frog: .gold, isLocal: false),
        ]
        return Array(everyone.prefix(opponents + 1))
    }

    /// People around a shared table. Frogs follow seat order so every phone shows the same one.
    static func people(_ names: [String], local: Int) -> [Seat] {
        let frogs: [FrogStyle] = [.jade, .black, .red, .gold]
        return names.enumerated().map { index, name in
            Seat(
                id: index,
                name: index == local ? "You" : name,
                frog: frogs[index % frogs.count],
                isLocal: index == local
            )
        }
    }
}

nonisolated struct MatchConfig: Equatable, Sendable {
    static let opponentChoices = [1, 2, 3]
    static let roundChoices = [1, 3, 5]

    var opponents = 2
    var difficulty = Difficulty.medium
    var rounds = 3
}

extension Difficulty {
    nonisolated var title: String {
        switch self {
        case .easy: "Tadpole"
        case .medium: "Frog"
        case .hard: "Frog King"
        }
    }

    nonisolated var thaiTitle: String {
        switch self {
        case .easy: "ลูกอ๊อด"
        case .medium: "กบ"
        case .hard: "พญากบ"
        }
    }

    nonisolated var blurb: String {
        switch self {
        case .easy: "Plays whatever comes to hand. A gentle way to learn."
        case .medium: "Grabs the richest capture on offer, but is careless about what it leaves behind."
        case .hard: "Counts every card and plays out hundreds of possible deals before each move."
        }
    }
}

/// How big the cards the player reads are drawn: their hand and the face-up cards on the table.
nonisolated enum CardSize: String, CaseIterable, Identifiable, Sendable {
    case standard, large, extraLarge

    var id: Self { self }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .large: "Large"
        case .extraLarge: "Extra large"
        }
    }

    /// Card width as a multiple of the standard card.
    var scale: CGFloat {
        switch self {
        case .standard: 1
        case .large: 1.2
        case .extraLarge: 1.4
        }
    }
}

nonisolated enum SettingsKey {
    static let cardSize = "settings.cardSize"
    static let pointBadges = "settings.pointBadges"
    static let hints = "settings.hints"
    static let fastAnimations = "settings.fastAnimations"
    static let haptics = "settings.haptics"
    static let sound = "settings.sound"
    static let ruleMods = "settings.ruleMods"
    static let deckStyle = "settings.deckStyle"
    static let tableColor = "settings.tableColor"
    static let playerName = "settings.playerName"
    static let opponents = "setup.opponents"
    static let difficulty = "setup.difficulty"
    static let rounds = "setup.rounds"
}

/// Matches played and won against each difficulty, kept in UserDefaults.
nonisolated struct MatchRecord: Equatable, Sendable {
    var played = 0
    var won = 0

    static func load(for difficulty: Difficulty, from defaults: UserDefaults = .standard) -> MatchRecord {
        MatchRecord(
            played: defaults.integer(forKey: key("played", difficulty)),
            won: defaults.integer(forKey: key("won", difficulty))
        )
    }

    static func add(won: Bool, against difficulty: Difficulty, to defaults: UserDefaults = .standard) {
        var record = load(for: difficulty, from: defaults)
        record.played += 1
        if won { record.won += 1 }
        defaults.set(record.played, forKey: key("played", difficulty))
        defaults.set(record.won, forKey: key("won", difficulty))
    }

    private static func key(_ field: String, _ difficulty: Difficulty) -> String {
        "record.\(difficulty.rawValue).\(field)"
    }
}
