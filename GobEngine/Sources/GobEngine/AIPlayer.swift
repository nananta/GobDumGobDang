public enum Difficulty: String, CaseIterable, Codable, Sendable {
    case easy, medium, hard
}

/// A computer opponent. It decides only from an `PlayerObservation`, so it never sees hidden cards.
public struct AIPlayer: Sendable {
    public let difficulty: Difficulty
    /// How many random deals of the hidden cards the hard level plays out for each decision.
    public var samples: Int

    public init(difficulty: Difficulty, samples: Int = 200) {
        self.difficulty = difficulty
        self.samples = samples
    }

    public func chooseMove<G: RandomNumberGenerator>(
        for observation: PlayerObservation,
        using generator: inout G
    ) -> Move {
        let moves = observation.legalMoves
        precondition(!moves.isEmpty, "no cards left to play")
        switch difficulty {
        case .easy:
            return moves.randomElement(using: &generator)!
        case .medium:
            return Self.greedyMove(for: observation, using: &generator)
        case .hard:
            return simulatedMove(for: observation, using: &generator)
        }
    }

    /// Picks which table card a flipped stock card captures. Returns nil when there are no options.
    public func chooseFlipTarget<G: RandomNumberGenerator>(
        among options: [Card],
        using generator: inout G
    ) -> Card? {
        switch difficulty {
        case .easy:
            return options.randomElement(using: &generator)
        case .medium, .hard:
            // Every option has the same rank, so taking the most valuable one is never worse.
            return options.max { $0.points < $1.points }
        }
    }

    // MARK: Medium: take the most points available right now

    /// Captures for the most points if any capture is possible. With nothing to capture it throws
    /// a card without thinking about what that hands to the next player.
    static func greedyMove<G: RandomNumberGenerator>(
        for observation: PlayerObservation,
        using generator: inout G
    ) -> Move {
        let scored = observation.hand.map { card in
            (move: bestMove(with: card, on: observation.layout), value: immediateValue(of: card, on: observation.layout))
        }
        let best = scored.map(\.value).max()!
        guard best >= captureBonus else {
            return scored.randomElement(using: &generator)!.move
        }
        return scored.filter { $0.value == best }.randomElement(using: &generator)!.move
    }

    private static let captureBonus = 1000

    /// Any capture outranks any discard. Captures rank by points gained, discards by points given up.
    private static func immediateValue(of card: Card, on layout: [Card]) -> Int {
        let options = layout.filter { card.captures($0) }
        guard let best = options.max(by: { $0.points < $1.points }) else { return -card.points }
        let sweep = card.pairsWithOwnRank && options.count == 3
        let takenPoints = sweep ? options.reduce(0) { $0 + $1.points } : best.points
        return captureBonus + card.points + takenPoints
    }

    private static func bestMove(with card: Card, on layout: [Card]) -> Move {
        Move(card: card, target: RoundState.bestTarget(for: card, in: layout))
    }

    // MARK: Hard: sample the hidden cards and play each option out

    /// For each sampled deal of the hidden cards, tries every candidate play and finishes the round
    /// with all players playing greedily. Picks the play with the best average lead over the
    /// strongest opponent. Reusing one deal across all candidates keeps the comparison fair.
    private func simulatedMove<G: RandomNumberGenerator>(
        for observation: PlayerObservation,
        using generator: inout G
    ) -> Move {
        // One candidate per hand card: when a card has several targets, only the most valuable matters.
        let candidates = observation.hand.map { Self.bestMove(with: $0, on: observation.layout) }
        guard candidates.count > 1 else { return candidates[0] }

        var totals = Array(repeating: 0, count: candidates.count)
        for _ in 0..<max(1, samples) {
            let world = observation.determinize(using: &generator)
            for (index, move) in candidates.enumerated() {
                var state = world
                state.applyUnchecked(move)
                Self.playOut(&state)
                totals[index] += Self.lead(of: observation.player, in: state)
            }
        }

        let best = totals.max()!
        let winners = candidates.indices.filter { totals[$0] == best }
        return candidates[winners.randomElement(using: &generator)!]
    }

    /// Finishes the round with every player taking the best immediate capture, without randomness.
    private static func playOut(_ state: inout RoundState) {
        while true {
            switch state.phase {
            case .finished:
                return
            case .playing:
                state.applyUnchecked(rolloutMove(hand: state.hands[state.current], layout: state.layout))
            case .flipping, .resolvingFlip:
                state.flipAndResolveUnchecked()
            }
        }
    }

    private static func rolloutMove(hand: [Card], layout: [Card]) -> Move {
        var bestCard = hand[0]
        var bestValue = Int.min
        for card in hand {
            let value = immediateValue(of: card, on: layout)
            if value > bestValue {
                bestValue = value
                bestCard = card
            }
        }
        return bestMove(with: bestCard, on: layout)
    }

    private static func lead(of player: Int, in state: RoundState) -> Int {
        var mine = 0
        var strongestOther = 0
        for seat in 0..<state.playerCount {
            let score = state.score(of: seat)
            if seat == player {
                mine = score
            } else {
                strongestOther = max(strongestOther, score)
            }
        }
        return mine - strongestOther
    }
}
