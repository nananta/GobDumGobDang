import Testing
@testable import GobEngine

@Suite struct ObservationTests {
    @Test func hidesOpponentHandsAndStockOrder() {
        var generator = SeededGenerator(seed: 11)
        let round = RoundState.deal(playerCount: 3, dealer: 0, using: &generator)
        let view = round.observation(for: 1)

        #expect(view.hand == round.hands[1])
        #expect(view.handCounts == [8, 8, 8])
        #expect(view.stockCount == 24)
        #expect(view.unseen.count == 8 + 8 + 24)
        #expect(Set(view.unseen).isDisjoint(with: view.hand + view.layout))
        // Hidden cards are listed in deck order, which says nothing about where they are.
        #expect(view.unseen == view.unseen.sorted { $0.id < $1.id })
    }

    @Test func sampledDealsAgreeWithEverythingThePlayerCanSee() {
        var generator = SeededGenerator(seed: 12)
        let round = RoundState.deal(playerCount: 4, dealer: 2, using: &generator)
        let view = round.observation(for: round.current)

        for _ in 0..<50 {
            let world = view.determinize(using: &generator)
            #expect(world.hands[view.player] == view.hand)
            #expect(world.layout == view.layout)
            #expect(world.hands.map(\.count) == view.handCounts)
            #expect(world.stock.count == view.stockCount)
            #expect(Set(world.hands.flatMap { $0 } + world.layout + world.stock).count == 52)
            #expect(world.scores == view.scores)
            for (id, factor) in view.multipliers {
                #expect(world.multipliers[id] == factor)
            }
            #expect(world.multipliers.values.sorted() == [2, 2, 2, 3, 3, 3])
        }
    }

    @Test func hiddenMultiplierMarksStayHidden() {
        var generator = SeededGenerator(seed: 5)
        let round = RoundState.deal(playerCount: 2, dealer: 0, using: &generator)
        let view = round.observation(for: 0)
        let visible = Set((view.hand + view.layout + view.captured.flatMap { $0 }).map(\.id))
        #expect(view.multipliers.keys.allSatisfy { visible.contains($0) })
        #expect(view.multipliers.count + view.hiddenMultipliers.count == 6)
        #expect((Array(view.multipliers.values) + view.hiddenMultipliers).sorted() == [2, 2, 2, 3, 3, 3])
    }
}

@Suite struct AIPlayerTests {
    @Test(arguments: Difficulty.allCases)
    func playsLegalRoundsAtEveryTableSize(difficulty: Difficulty) throws {
        var generator = SeededGenerator(seed: 21)
        for players in 2...4 {
            let seats = Array(repeating: AIPlayer(difficulty: difficulty, samples: 12), count: players)
            for game in 0..<20 {
                let round = try playRound(players: seats, dealer: game % players, using: &generator)
                #expect(round.scores.reduce(0, +) >= Card.totalPoints(ruleMods: round.ruleMods))
            }
        }
    }

    @Test func mediumPrefersAMultipliedCapture() {
        var generator = SeededGenerator(seed: 3)
        let round = midRound(hand0: "7♣", layout: "3♠ 3♥ K♦ Q♦", multipliers: ["3♥": 3])
        let move = AIPlayer(difficulty: .medium).chooseMove(for: round.observation(for: 0), using: &generator)
        // 7 + 0, times 3, beats 7 + 3 with no mark.
        #expect(move == Move(card: card("7♣"), target: card("3♥")))
    }

    @Test func mediumTakesTheRichestCapture() {
        var generator = SeededGenerator(seed: 3)
        let round = midRound(hand0: "7♥ 9♥ K♥", layout: "3♠ A♠ K♦ 2♦")
        let move = AIPlayer(difficulty: .medium).chooseMove(for: round.observation(for: 0), using: &generator)
        #expect(move == Move(card: card("9♥"), target: card("A♠")))
    }

    @Test func hardKeepsTheAceOfSpadesOffTheTable() {
        let round = midRound(hand0: "A♠ 4♥ 6♦", layout: "Q♠ Q♥ Q♣ J♦")
        for seed in 0..<20 {
            var generator = SeededGenerator(seed: UInt64(seed))
            let move = AIPlayer(difficulty: .hard).chooseMove(for: round.observation(for: 0), using: &generator)
            #expect(move.card != card("A♠"))
        }
    }

    @Test func flipTargetsFavourTheValuableCardExceptOnEasy() {
        var generator = SeededGenerator(seed: 9)
        let options = cards("3♥ 3♠ 3♦")
        #expect(AIPlayer(difficulty: .medium).chooseFlipTarget(among: options, using: &generator) == card("3♠"))
        #expect(AIPlayer(difficulty: .hard).chooseFlipTarget(among: options, using: &generator) == card("3♠"))
        #expect(AIPlayer(difficulty: .medium).chooseFlipTarget(
            among: cards("3♥ 3♠"),
            capturing: card("7♣"),
            multipliers: [card("3♥").id: 3],
            using: &generator
        ) == card("3♥"))
        #expect(AIPlayer(difficulty: .hard).chooseFlipTarget(among: [], using: &generator) == nil)
        let easyPicks = Set((0..<40).compactMap { _ in
            AIPlayer(difficulty: .easy).chooseFlipTarget(among: options, using: &generator)
        })
        #expect(easyPicks.count > 1)
    }
}

@Suite struct DifficultyTests {
    /// Share of all points won by `strong` over a series of two-player rounds against `weak`,
    /// swapping seats and the deal every round.
    private func pointShare(
        _ strong: AIPlayer,
        over weak: AIPlayer,
        rounds: Int,
        seed: UInt64
    ) throws -> Double {
        var generator = SeededGenerator(seed: seed)
        var strongPoints = 0
        var pot = 0
        for game in 0..<rounds {
            let strongSeat = game % 2
            let seats = strongSeat == 0 ? [strong, weak] : [weak, strong]
            let round = try playRound(players: seats, dealer: (game / 2) % 2, using: &generator)
            strongPoints += round.score(of: strongSeat)
            pot += round.scores.reduce(0, +)
        }
        return Double(strongPoints) / Double(pot)
    }

    // Measured over 1,500 rounds in a release build: medium takes about 62% of the points from
    // easy, and hard (200 samples) about 53% from medium. The game is mostly luck, so the margins
    // here are deliberately loose; the seeds are fixed, so the results are repeatable.

    @Test func mediumOutscoresEasy() throws {
        let share = try pointShare(AIPlayer(difficulty: .medium), over: AIPlayer(difficulty: .easy), rounds: 600, seed: 31)
        #expect(share > 0.57)
    }

    @Test func hardOutscoresMedium() throws {
        let share = try pointShare(
            AIPlayer(difficulty: .hard, samples: 30),
            over: AIPlayer(difficulty: .medium),
            rounds: 160,
            seed: 32
        )
        #expect(share > 0.51)
    }
}
