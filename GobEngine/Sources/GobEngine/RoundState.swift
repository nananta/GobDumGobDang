/// A capture made by a card played from the hand or flipped from the stock.
public struct Capture: Sendable, Equatable {
    public let player: Int
    /// The card that made the capture.
    public let card: Card
    /// The table cards it took: one, or three when the fourth card of a rank sweeps the other three.
    public let taken: [Card]
    /// Product of the ×2 and ×3 marks on the cards in this match. 1 when none were marked.
    public let multiplier: Int
    /// Base points of every card in the match, multiplied by `multiplier`.
    public let points: Int
}

public enum RuleViolation: Error, Equatable, Sendable {
    case wrongPhase
    case cardNotInHand
    /// The card can capture something on the table, so a target must be named.
    case captureRequired
    case invalidTarget
}

/// One deal of Gob Dum Gob Dang, from the opening layout until every card has been captured.
///
/// Each turn has two steps: the current player plays a card from the hand, then flips the top
/// card of the stock. Either card captures one table card if it can, otherwise it stays on the table.
public struct RoundState: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// The current player must play a card from the hand.
        case playing
        /// The current player must flip the top card of the stock.
        case flipping
        /// The flipped card is waiting to capture or to be added to the table.
        case resolvingFlip(Card)
        case finished
    }

    public static let supportedPlayerCounts = 2...4
    public static let layoutSize = 4

    public let playerCount: Int
    public let dealer: Int
    public internal(set) var hands: [[Card]]
    /// Face-up cards on the table.
    public internal(set) var layout: [Card]
    /// Face-down draw pile. The last element is the top card.
    public internal(set) var stock: [Card]
    public internal(set) var captured: [[Card]]
    public internal(set) var current: Int
    public internal(set) var phase: Phase
    /// Set when the opening layout was four of a kind that could never be captured in play;
    /// the dealer takes those cards before the first turn.
    public let openingCapture: [Card]
    /// ×2 or ×3 marks dealt onto six cards, keyed by `Card.id`. Unmarked cards are absent.
    /// Empty when this deal was played without rule mods.
    public let multipliers: [Int: Int]
    /// Ace of clubs scores half the ace of spades, and six cards carry ×2 or ×3 marks.
    public let ruleMods: Bool
    /// Points each player has scored, including multiplier bonuses. A bonus depends on which
    /// cards were captured together, so this cannot be rebuilt from the captured piles alone.
    var awarded: [Int]

    /// Twenty-four cards are always dealt out, so each player gets 24 / playerCount.
    public static func handSize(playerCount: Int) -> Int { 24 / playerCount }

    /// Deals from an ordered deck: hands first (one card at a time, starting left of the dealer),
    /// then four cards to the table. The rest becomes the stock.
    public init(playerCount: Int, dealer: Int, deck: [Card], multipliers: [Int: Int] = [:], ruleMods: Bool = true) {
        precondition(Self.supportedPlayerCounts.contains(playerCount), "2 to 4 players")
        precondition((0..<playerCount).contains(dealer), "dealer out of range")
        precondition(Set(deck).count == 52 && deck.count == 52, "deck must be 52 distinct cards")

        let handSize = Self.handSize(playerCount: playerCount)
        let first = (dealer + 1) % playerCount
        var hands = Array(repeating: [Card](), count: playerCount)
        for index in 0..<(handSize * playerCount) {
            hands[(first + index) % playerCount].append(deck[index])
        }
        let dealt = handSize * playerCount
        var layout = Array(deck[dealt..<(dealt + Self.layoutSize)])
        var captured = Array(repeating: [Card](), count: playerCount)

        var openingCapture: [Card] = []
        if let rank = layout.first?.rank, layout[0].pairsWithOwnRank, layout.allSatisfy({ $0.rank == rank }) {
            openingCapture = layout
            captured[dealer] = layout
            layout = []
        }

        self.playerCount = playerCount
        self.dealer = dealer
        self.hands = hands.map { $0.sorted(by: Self.handOrder) }
        self.layout = layout
        self.stock = Array(deck[(dealt + Self.layoutSize)...].reversed())
        self.captured = captured
        var awarded = Array(repeating: 0, count: playerCount)
        if !openingCapture.isEmpty {
            awarded[dealer] = Self.matchScore(of: openingCapture, multipliers: multipliers, ruleMods: ruleMods).points
        }

        self.current = first
        self.phase = .playing
        self.openingCapture = openingCapture
        self.multipliers = ruleMods ? multipliers : [:]
        self.ruleMods = ruleMods
        self.awarded = awarded
    }

    public static func deal<G: RandomNumberGenerator>(
        playerCount: Int,
        dealer: Int,
        ruleMods: Bool = true,
        using generator: inout G
    ) -> RoundState {
        let deck = Card.fullDeck.shuffled(using: &generator)
        var multipliers: [Int: Int] = [:]
        if ruleMods {
            var order = Array(deck.indices)
            order.shuffle(using: &generator)
            for index in order.prefix(3) { multipliers[deck[index].id] = 2 }
            for index in order.dropFirst(3).prefix(3) { multipliers[deck[index].id] = 3 }
        }
        return RoundState(
            playerCount: playerCount,
            dealer: dealer,
            deck: deck,
            multipliers: multipliers,
            ruleMods: ruleMods
        )
    }

    init(
        playerCount: Int,
        dealer: Int,
        hands: [[Card]],
        layout: [Card],
        stock: [Card],
        captured: [[Card]],
        current: Int,
        phase: Phase,
        multipliers: [Int: Int] = [:],
        ruleMods: Bool = true,
        awarded: [Int]? = nil
    ) {
        self.playerCount = playerCount
        self.dealer = dealer
        self.hands = hands
        self.layout = layout
        self.stock = stock
        self.captured = captured
        self.current = current
        self.phase = phase
        self.openingCapture = []
        self.multipliers = ruleMods ? multipliers : [:]
        self.ruleMods = ruleMods
        self.awarded = awarded ?? captured.map { pile in
            pile.reduce(0) { $0 + $1.points(ruleMods: ruleMods) }
        }
    }

    static func handOrder(_ a: Card, _ b: Card) -> Bool {
        a.rank != b.rank ? a.rank < b.rank : a.suit.rawValue < b.suit.rawValue
    }

    // MARK: Queries

    public var isFinished: Bool { phase == .finished }

    public func score(of player: Int) -> Int { awarded[player] }

    /// What `card` scores on this deal.
    public func points(of card: Card) -> Int { card.points(ruleMods: ruleMods) }

    /// The ×2 or ×3 on `card`, if this deal marked it.
    public func multiplier(for card: Card) -> Int? {
        guard ruleMods else { return nil }
        return multipliers[card.id]
    }

    /// Points a match of `cards` scores: their base points times every mark on them.
    public func matchScore(of cards: [Card]) -> (points: Int, multiplier: Int) {
        Self.matchScore(of: cards, multipliers: multipliers, ruleMods: ruleMods)
    }

    static func matchScore(
        of cards: [Card],
        multipliers: [Int: Int],
        ruleMods: Bool
    ) -> (points: Int, multiplier: Int) {
        let multiplier = ruleMods ? cards.reduce(1) { $0 * (multipliers[$1.id] ?? 1) } : 1
        let base = cards.reduce(0) { $0 + $1.points(ruleMods: ruleMods) }
        return (base * multiplier, multiplier)
    }

    public var scores: [Int] { (0..<playerCount).map(score(of:)) }

    /// Table cards that `card` could capture.
    public func captureOptions(for card: Card) -> [Card] {
        layout.filter { card.captures($0) }
    }

    /// The most valuable table card `card` could capture, if any.
    public func bestTarget(for card: Card) -> Card? {
        Self.bestTarget(for: card, in: layout, multipliers: multipliers, ruleMods: ruleMods)
    }

    /// Everything taken when `card` captures `target`. Normally just the target; when three cards
    /// of a self-pairing rank are on the table, the fourth takes all three.
    public func cardsTaken(by card: Card, capturing target: Card) -> [Card] {
        let options = captureOptions(for: card)
        return card.pairsWithOwnRank && options.count == 3 ? options : [target]
    }

    static func bestTarget(
        for card: Card,
        in layout: [Card],
        multipliers: [Int: Int] = [:],
        ruleMods: Bool = true
    ) -> Card? {
        var best: Card?
        var bestPoints = Int.min
        for candidate in layout where card.captures(candidate) {
            let points = matchScore(of: [card, candidate], multipliers: multipliers, ruleMods: ruleMods).points
            if best == nil || points > bestPoints {
                best = candidate
                bestPoints = points
            }
        }
        return best
    }

    // MARK: Moves

    /// Plays `card` from the current player's hand. Capturing is compulsory when possible, so
    /// `target` must name a capturable table card whenever one exists.
    @discardableResult
    public mutating func play(_ card: Card, capturing target: Card? = nil) throws(RuleViolation) -> Capture? {
        guard phase == .playing else { throw .wrongPhase }
        guard let index = hands[current].firstIndex(of: card) else { throw .cardNotInHand }
        try validate(target, for: card)
        hands[current].remove(at: index)
        let capture = place(card, capturing: target)
        phase = .flipping
        return capture
    }

    /// Turns over the top stock card. It then waits in `.resolvingFlip` for `resolveFlip`.
    @discardableResult
    public mutating func flip() throws(RuleViolation) -> Card {
        guard phase == .flipping, let card = stock.popLast() else { throw .wrongPhase }
        phase = .resolvingFlip(card)
        return card
    }

    /// Completes the turn: the flipped card captures `target`, or joins the table if nothing matches.
    @discardableResult
    public mutating func resolveFlip(capturing target: Card? = nil) throws(RuleViolation) -> Capture? {
        guard case .resolvingFlip(let card) = phase else { throw .wrongPhase }
        try validate(target, for: card)
        let capture = place(card, capturing: target)
        advanceTurn()
        return capture
    }

    private func validate(_ target: Card?, for card: Card) throws(RuleViolation) {
        let options = captureOptions(for: card)
        if let target {
            guard options.contains(target) else { throw .invalidTarget }
        } else if !options.isEmpty {
            throw .captureRequired
        }
    }

    private mutating func place(_ card: Card, capturing target: Card?) -> Capture? {
        guard let target else {
            layout.append(card)
            return nil
        }
        let taken = cardsTaken(by: card, capturing: target)
        layout.removeAll { taken.contains($0) }
        captured[current].append(card)
        captured[current].append(contentsOf: taken)
        let match = Self.matchScore(of: [card] + taken, multipliers: multipliers, ruleMods: ruleMods)
        awarded[current] += match.points
        return Capture(
            player: current,
            card: card,
            taken: taken,
            multiplier: match.multiplier,
            points: match.points
        )
    }

    private mutating func advanceTurn() {
        current = (current + 1) % playerCount
        phase = hands[current].isEmpty ? .finished : .playing
    }

    // MARK: Unchecked fast paths for simulation

    /// Plays without validation. The caller guarantees the move is legal.
    mutating func applyUnchecked(_ move: Move) {
        if let index = hands[current].firstIndex(of: move.card) {
            hands[current].remove(at: index)
        }
        _ = place(move.card, capturing: move.target)
        phase = .flipping
    }

    /// Flips the stock and resolves it, taking the most valuable capture available.
    mutating func flipAndResolveUnchecked() {
        guard let card = stock.popLast() else {
            phase = .finished
            return
        }
        _ = place(card, capturing: bestTarget(for: card))
        advanceTurn()
    }
}
