import Testing
@testable import GobEngine

@Suite struct CardTests {
    @Test func deckHasFiftyTwoDistinctCards() {
        #expect(Card.fullDeck.count == 52)
        #expect(Set(Card.fullDeck.map(\.id)) == Set(0..<52))
    }

    @Test func onlyBlackCardsScore() {
        #expect(card("A♠").points == 50)
        #expect(card("A♣").points == 0)
        #expect(card("A♣").points(ruleMods: true) == card("A♠").points / 2)
        #expect(card("2♠").points == 2)
        #expect(card("9♣").points == 9)
        #expect(card("10♠").points == 10)
        #expect(card("K♣").points == 10)
        for red in Card.fullDeck where !red.suit.isBlack {
            #expect(red.points == 0)
        }
        #expect(Card.fullDeck.reduce(0) { $0 + $1.points } == Card.totalPoints)
        #expect(Card.fullDeck.reduce(0) { $0 + $1.points(ruleMods: true) } == Card.totalPoints(ruleMods: true))
    }

    @Test func numberCardsCaptureWhenTheySumToTen() {
        #expect(card("A♥").captures(card("9♠")))
        #expect(card("9♠").captures(card("A♥")))
        #expect(card("3♦").captures(card("7♣")))
        #expect(card("5♥").captures(card("5♠")))
        #expect(!card("4♥").captures(card("5♠")))
        #expect(!card("6♥").captures(card("6♠")))
    }

    @Test func tensAndPicturesCaptureOnlyTheirOwnRank() {
        #expect(card("10♥").captures(card("10♠")))
        #expect(card("K♥").captures(card("K♠")))
        #expect(!card("J♥").captures(card("Q♠")))
        #expect(!card("10♥").captures(card("K♠")))
        // A ten never completes a sum, even though a hypothetical zero would.
        #expect(!card("10♥").captures(card("A♠")))
        #expect(!card("A♠").captures(card("10♥")))
    }
}

@Suite struct DealTests {
    @Test(arguments: [(2, 12), (3, 8), (4, 6)])
    func dealsTwentyFourCardsBetweenThePlayers(players: Int, handSize: Int) {
        var generator = SeededGenerator(seed: 7)
        let round = RoundState.deal(playerCount: players, dealer: 0, using: &generator)
        #expect(round.hands.count == players)
        #expect(round.hands.allSatisfy { $0.count == handSize })
        #expect(round.stock.count == 24)
        #expect(round.layout.count + round.openingCapture.count == 4)
        let all = round.hands.flatMap { $0 } + round.layout + round.stock + round.captured.flatMap { $0 }
        #expect(Set(all).count == 52)
    }

    @Test func playerLeftOfTheDealerLeads() {
        var generator = SeededGenerator(seed: 1)
        #expect(RoundState.deal(playerCount: 3, dealer: 0, using: &generator).current == 1)
        #expect(RoundState.deal(playerCount: 3, dealer: 2, using: &generator).current == 0)
    }

    @Test func dealerTakesAnOpeningFourOfAKindThatCouldNeverBeCaptured() {
        let round = stackedRound(layout: "K♠ K♥ K♣ K♦")
        #expect(round.layout.isEmpty)
        #expect(round.openingCapture.count == 4)
        #expect(round.captured[1].count == 4)
        #expect(round.score(of: 1) == 20)
    }

    @Test func fourAcesOnTheTableStayBecauseNinesCanStillCaptureThem() {
        let round = stackedRound(layout: "A♠ A♥ A♣ A♦")
        #expect(round.layout.count == 4)
        #expect(round.openingCapture.isEmpty)
    }
}

@Suite struct TurnTests {
    @Test func aTurnIsAPlayThenAFlip() throws {
        var round = stackedRound(hand0: "7♣", layout: "3♠ 3♥ K♦ Q♦", stockTop: "2♥")
        #expect(round.current == 0)
        #expect(round.captureOptions(for: card("7♣")) == cards("3♠ 3♥"))

        let capture = try #require(try round.play(card("7♣"), capturing: card("3♠")))
        #expect(capture.taken == cards("3♠"))
        #expect(capture.points == 10)
        #expect(round.layout == cards("3♥ K♦ Q♦"))
        #expect(round.captured[0] == cards("7♣ 3♠"))
        #expect(round.phase == .flipping)

        let flipped = try round.flip()
        #expect(flipped == card("2♥"))
        #expect(round.phase == .resolvingFlip(card("2♥")))

        let flipCapture = try round.resolveFlip()
        #expect(flipCapture == nil)
        #expect(round.layout == cards("3♥ K♦ Q♦ 2♥"))
        #expect(round.current == 1)
        #expect(round.phase == .playing)
        #expect(round.score(of: 0) == 10)
    }

    @Test func aFlippedCardCapturesToo() throws {
        var round = stackedRound(hand0: "4♥", layout: "3♠ J♦ K♦ Q♦", stockTop: "J♠")
        try round.play(card("4♥"))
        try round.flip()
        let capture = try #require(try round.resolveFlip(capturing: card("J♦")))
        #expect(capture.card == card("J♠"))
        #expect(capture.points == 10)
        #expect(round.captured[0] == cards("J♠ J♦"))
    }

    @Test func capturingIsCompulsory() {
        var round = stackedRound(hand0: "7♣", layout: "3♠ 3♥ K♦ Q♦")
        #expect(throws: RuleViolation.captureRequired) { try round.play(card("7♣")) }
        #expect(throws: RuleViolation.invalidTarget) { try round.play(card("7♣"), capturing: card("K♦")) }
        #expect(throws: RuleViolation.cardNotInHand) { try round.play(card("3♠")) }
        #expect(round.phase == .playing)
        #expect(round.hands[0].contains(card("7♣")))
    }

    @Test func stepsMustHappenInOrder() throws {
        var round = stackedRound(hand0: "4♥", layout: "3♠ J♦ K♦ Q♦", stockTop: "2♥")
        #expect(throws: RuleViolation.wrongPhase) { try round.flip() }
        #expect(throws: RuleViolation.wrongPhase) { try round.resolveFlip() }
        try round.play(card("4♥"))
        #expect(throws: RuleViolation.wrongPhase) { try round.play(round.hands[0][0]) }
    }

    @Test func aCardCapturesOnlyOneCardEvenWhenSeveralMatch() throws {
        var round = stackedRound(hand0: "7♣", layout: "3♠ 3♥ 3♦ Q♦")
        let capture = try #require(try round.play(card("7♣"), capturing: card("3♥")))
        #expect(capture.taken == cards("3♥"))
        #expect(round.layout == cards("3♠ 3♦ Q♦"))
    }

    @Test func theFourthCardOfASelfPairingRankSweepsTheOtherThree() throws {
        var round = stackedRound(hand0: "5♣", layout: "5♠ 5♥ 5♦ 9♦")
        let capture = try #require(try round.play(card("5♣"), capturing: card("5♥")))
        #expect(capture.taken == cards("5♠ 5♥ 5♦"))
        #expect(capture.points == 10)
        #expect(round.layout == cards("9♦"))
    }
}

@Suite struct MultiplierTests {
    @Test func eachDealMarksThreeDoublesAndThreeTriples() {
        var generator = SeededGenerator(seed: 4)
        for _ in 0..<30 {
            let round = RoundState.deal(playerCount: 2, dealer: 0, using: &generator)
            #expect(round.multipliers.values.sorted() == [2, 2, 2, 3, 3, 3])
            #expect(Set(round.multipliers.keys).count == 6)
        }
    }

    @Test func aMarkMultipliesEveryPointInTheCapture() throws {
        var round = stackedRound(hand0: "7♣", layout: "3♠ 3♥ K♦ Q♦", multipliers: ["7♣": 2])
        let capture = try #require(try round.play(card("7♣"), capturing: card("3♠")))
        #expect(capture.multiplier == 2)
        #expect(capture.points == 20)
        #expect(round.score(of: 0) == 20)
    }

    @Test func marksOnBothCardsMultiplyTogether() throws {
        var round = stackedRound(hand0: "7♣", layout: "3♠ 3♥ K♦ Q♦", multipliers: ["7♣": 2, "3♥": 3])
        let capture = try #require(try round.play(card("7♣"), capturing: card("3♥")))
        // 7 from the club and 0 from the heart, times 2 times 3.
        #expect(capture.multiplier == 6)
        #expect(capture.points == 42)
    }

    @Test func aSweepMultipliesByEveryMarkItCollects() throws {
        var round = stackedRound(hand0: "5♣", layout: "5♠ 5♥ 5♦ 9♦", multipliers: ["5♣": 2, "5♠": 3])
        let capture = try #require(try round.play(card("5♣"), capturing: card("5♥")))
        #expect(capture.taken == cards("5♠ 5♥ 5♦"))
        #expect(capture.multiplier == 6)
        #expect(capture.points == 60)
    }

    @Test func anOpeningFourOfAKindIsMultipliedToo() {
        let round = stackedRound(layout: "K♠ K♥ K♣ K♦", multipliers: ["K♠": 2])
        #expect(round.score(of: 1) == 40)
    }

    @Test func turningRuleModsOffDealsClassicScoring() throws {
        var generator = SeededGenerator(seed: 8)
        let dealt = RoundState.deal(playerCount: 2, dealer: 0, ruleMods: false, using: &generator)
        #expect(dealt.multipliers.isEmpty)
        #expect(dealt.points(of: card("A♣")) == 0)

        var round = stackedRound(hand0: "9♠", layout: "A♣ A♥ K♦ Q♦", ruleMods: false)
        let capture = try #require(try round.play(card("9♠"), capturing: card("A♣")))
        #expect(capture.points == 9)

        let seats = [AIPlayer(difficulty: .easy), AIPlayer(difficulty: .easy)]
        let finished = try playRound(players: seats, dealer: 0, ruleMods: false, using: &generator)
        #expect(finished.scores.reduce(0, +) == Card.totalPoints)
    }
}

@Suite struct FullRoundTests {
    @Test(arguments: 2...4)
    func everyCardEndsUpCaptured(players: Int) throws {
        var generator = SeededGenerator(seed: UInt64(players))
        let seats = Array(repeating: AIPlayer(difficulty: .easy), count: players)
        for game in 0..<1000 {
            let round = try playRound(players: seats, dealer: game % players, using: &generator)
            #expect(round.layout.isEmpty)
            #expect(round.stock.isEmpty)
            #expect(round.hands.allSatisfy { $0.isEmpty })
            #expect(Set(round.captured.flatMap { $0 }).count == 52)
            #expect(round.scores.reduce(0, +) >= Card.totalPoints(ruleMods: round.ruleMods))
        }
    }
}
