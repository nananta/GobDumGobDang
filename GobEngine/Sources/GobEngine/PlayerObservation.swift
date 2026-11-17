/// A card played from the hand, and the table card it captures (nil when nothing can be captured).
public struct Move: Sendable, Hashable {
    public let card: Card
    public let target: Card?

    public init(card: Card, target: Card? = nil) {
        self.card = card
        self.target = target
    }
}

/// Everything one player is entitled to know: their own hand, the table, every capture pile,
/// and how many cards the others hold. Opponents' hands and the stock order are not included,
/// so an AI that decides from an `PlayerObservation` cannot peek.
public struct PlayerObservation: Sendable {
    public let player: Int
    public let playerCount: Int
    public let dealer: Int
    public let hand: [Card]
    public let layout: [Card]
    public let captured: [[Card]]
    public let handCounts: [Int]
    public let stockCount: Int
    /// Cards hidden from this player: the other hands plus the stock, in no meaningful order.
    public let unseen: [Card]
    /// Points already scored, including multiplier bonuses from earlier captures.
    public let scores: [Int]
    /// ×2 and ×3 marks on cards this player can see, keyed by `Card.id`.
    public let multipliers: [Int: Int]
    /// ×2 and ×3 marks still sitting on cards this player cannot see.
    public let hiddenMultipliers: [Int]
    /// Whether this deal uses the ace-of-clubs score and the multiplier marks.
    public let ruleMods: Bool

    /// Every legal play. A card that can capture must capture, with one move per possible target.
    public var legalMoves: [Move] {
        hand.flatMap { card -> [Move] in
            let options = layout.filter { card.captures($0) }
            return options.isEmpty ? [Move(card: card)] : options.map { Move(card: card, target: $0) }
        }
    }

    /// Builds one full game state consistent with this observation by dealing the unseen cards
    /// at random into the other hands and the stock.
    func determinize<G: RandomNumberGenerator>(using generator: inout G) -> RoundState {
        var pool = unseen.shuffled(using: &generator)
        var hands = Array(repeating: [Card](), count: playerCount)
        hands[player] = hand
        for other in 0..<playerCount where other != player {
            hands[other] = Array(pool.suffix(handCounts[other]))
            pool.removeLast(handCounts[other])
        }

        var assigned = multipliers
        let visible = Set(hand.map(\.id)).union(layout.map(\.id))
        var carriers = (hands.flatMap { $0 } + pool).filter { assigned[$0.id] == nil && !visible.contains($0.id) }
        carriers.shuffle(using: &generator)
        for (card, factor) in zip(carriers, hiddenMultipliers.shuffled(using: &generator)) {
            assigned[card.id] = factor
        }

        return RoundState(
            playerCount: playerCount,
            dealer: dealer,
            hands: hands,
            layout: layout,
            stock: pool,
            captured: captured,
            current: player,
            phase: .playing,
            multipliers: assigned,
            ruleMods: ruleMods,
            awarded: scores
        )
    }
}

extension RoundState {
    public func observation(for player: Int) -> PlayerObservation {
        var visible = Set(hands[player])
        visible.formUnion(layout)
        for pile in captured { visible.formUnion(pile) }
        if case .resolvingFlip(let card) = phase { visible.insert(card) }
        let visibleIDs = Set(visible.map(\.id))

        var shownMarks: [Int: Int] = [:]
        var hiddenMarks: [Int] = []
        for (id, factor) in multipliers {
            if visibleIDs.contains(id) {
                shownMarks[id] = factor
            } else {
                hiddenMarks.append(factor)
            }
        }

        return PlayerObservation(
            player: player,
            playerCount: playerCount,
            dealer: dealer,
            hand: hands[player],
            layout: layout,
            captured: captured,
            handCounts: hands.map(\.count),
            stockCount: stock.count,
            unseen: Card.fullDeck.filter { !visible.contains($0) },
            scores: scores,
            multipliers: shownMarks,
            hiddenMultipliers: hiddenMarks,
            ruleMods: ruleMods
        )
    }
}
