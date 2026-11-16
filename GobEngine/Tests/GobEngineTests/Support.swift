@testable import GobEngine

func card(_ text: String) -> Card {
    let suits: [Character: Suit] = ["♠": .spades, "♥": .hearts, "♣": .clubs, "♦": .diamonds]
    let ranks = ["A": 1, "J": 11, "Q": 12, "K": 13]
    let label = String(text.dropLast())
    return Card(rank: ranks[label] ?? Int(label)!, suit: suits[text.last!]!)
}

func cards(_ text: String) -> [Card] {
    text.split(separator: " ").map { card(String($0)) }
}

/// A two-player round with player 0 to move, where the listed cards are forced into place and
/// the rest of the deck fills the gaps in standard order.
func stackedRound(hand0: String = "", layout: String, stockTop: String = "") -> RoundState {
    let hand0 = cards(hand0)
    let layout = cards(layout)
    let stockTop = cards(stockTop)
    precondition(layout.count == RoundState.layoutSize)

    let placed = Set(hand0 + layout + stockTop)
    var filler = Card.fullDeck.filter { !placed.contains($0) }

    var deck: [Card] = []
    var mine = hand0
    for index in 0..<24 {
        // Player 0 is left of dealer 1, so receives the even-numbered cards.
        if index.isMultiple(of: 2), !mine.isEmpty {
            deck.append(mine.removeFirst())
        } else {
            deck.append(filler.removeFirst())
        }
    }
    deck += layout
    deck += stockTop
    deck += filler
    return RoundState(playerCount: 2, dealer: 1, deck: deck)
}

/// A two-player position partway through a round with player 0 to move, holding exactly `hand0`.
/// The opponent holds as many cards, the stock has one flip per remaining play, and every other
/// card has already been captured.
func midRound(hand0: String, layout: String) -> RoundState {
    let hand0 = cards(hand0)
    let layout = cards(layout)
    var filler = Card.fullDeck.filter { !(hand0 + layout).contains($0) }
    let hand1 = Array(filler.prefix(hand0.count))
    filler.removeFirst(hand0.count)
    let stock = Array(filler.prefix(hand0.count * 2))
    filler.removeFirst(hand0.count * 2)
    return RoundState(
        playerCount: 2,
        dealer: 1,
        hands: [hand0, hand1],
        layout: layout,
        stock: stock,
        captured: [filler, []],
        current: 0,
        phase: .playing
    )
}

/// Plays a round to the end with the given AI in each seat and returns the final state.
func playRound<G: RandomNumberGenerator>(
    players: [AIPlayer],
    dealer: Int,
    using generator: inout G
) throws -> RoundState {
    var state = RoundState.deal(playerCount: players.count, dealer: dealer, using: &generator)
    while !state.isFinished {
        let seat = state.current
        let move = players[seat].chooseMove(for: state.observation(for: seat), using: &generator)
        try state.play(move.card, capturing: move.target)
        let flipped = try state.flip()
        let target = players[seat].chooseFlipTarget(among: state.captureOptions(for: flipped), using: &generator)
        try state.resolveFlip(capturing: target)
    }
    return state
}
