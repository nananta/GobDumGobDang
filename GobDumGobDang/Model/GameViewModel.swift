import SwiftUI
import GobEngine

/// Where a card currently sits on screen. The engine owns the rules; this is the visual state
/// that lags behind it while cards are in flight.
nonisolated enum CardZone: Equatable, Sendable {
    /// Face down in the draw pile. Depth 0 is the bottom card.
    case stock(depth: Int)
    case hand(seat: Int, index: Int, count: Int)
    /// Face up on the table, in a fixed grid slot.
    case layout(slot: Int)
    /// Just flipped from the stock and shown beside it.
    case reveal
    /// Resting on the table card it is about to capture.
    case striking(slot: Int)
    case pile(seat: Int, index: Int)
}

/// A "+10" that floats up from a capture.
struct ScorePop: Identifiable, Equatable {
    let id = UUID()
    let points: Int
    /// Product of the marks in the capture. 1 when the match was unmarked.
    let multiplier: Int
    let slot: Int
}

/// The × mark that flashes on a multiplied capture, before the points pop.
struct MultiplierStamp: Identifiable, Equatable {
    let id = UUID()
    let multiplier: Int
    let slot: Int
}

struct Standing: Identifiable, Equatable {
    let seat: Seat
    let roundPoints: Int
    let total: Int

    var id: Int { seat.id }
}

/// Runs a match against the AI and sequences every animation step.
///
/// Each move is applied to the engine first, then replayed visually by moving cards between zones.
/// The loop in `advance()` keeps going until it needs the player, then returns; the player's tap
/// starts it again.
@Observable
final class GameViewModel {
    enum Stage: Equatable {
        case dealing, playing, roundOver, matchOver
    }

    /// What the game is waiting for the player to do.
    enum Prompt: Equatable {
        case none
        case playCard
        /// The flipped card matches table cards of different value; the player picks one.
        case flipTarget(card: Card, options: [Card])
    }

    enum Status: Hashable {
        case message(String)
        /// A tappable shortcut for the selected card.
        case action(String)
    }

    let config: MatchConfig
    let seats: [Seat]
    /// The person holding this phone. Solo play is always seat 0.
    let localSeat: Int
    let isHost: Bool
    let isMultiplayer: Bool
    let place: TablePlace
    let publicName: String
    private let sharedRuleMods: Bool?

    private(set) var round: RoundState
    private(set) var roundNumber = 1
    /// Match points from completed rounds.
    private(set) var carriedTotals: [Int]
    /// Indexed by `Card.id`.
    private(set) var zones: [CardZone]
    /// Table grid. A captured card leaves a hole so the others do not shuffle around.
    private(set) var slots: [Card?] = []
    /// Cards in flight, drawn above everything else.
    private(set) var elevated: Set<Int> = []
    private(set) var stage = Stage.dealing
    private(set) var prompt = Prompt.none
    private(set) var selected: Card?
    private(set) var thinkingSeat: Int?
    /// Round scores as displayed, updated when captured cards land rather than when the engine scores them.
    private(set) var shownScores: [Int]
    private(set) var pops: [ScorePop] = []
    /// × stamps in flight. They finish before the points pop so they cannot cover it.
    private(set) var stamps: [MultiplierStamp] = []
    /// Cards whose multiplier just fired, so the table can flash them.
    private(set) var bursting: Set<Int> = []

    var fastAnimations = false
    private(set) var notice: String?

    @ObservationIgnored private let ai: AIPlayer
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored var transport: (any TableTransport)?
    @ObservationIgnored private var inbox: [TableMessage] = []
    @ObservationIgnored private var waiter: (matches: (TableMessage) -> Bool, continuation: CheckedContinuation<TableMessage, Error>)?
    @ObservationIgnored private var queuedDeal: (seed: UInt64, round: Int, dealer: Int, ruleMods: Bool)?
    @ObservationIgnored private var againWaiting = false

    convenience init(config: MatchConfig) {
        let seats = Seat.table(opponents: config.opponents)
        let round = Self.makeRound(seats: seats.count, dealer: seats.count - 1, seed: nil, ruleMods: nil)
        self.init(
            config: config,
            seats: seats,
            localSeat: 0,
            round: round,
            isHost: true,
            isMultiplayer: false,
            place: .solo,
            publicName: "You",
            sharedRuleMods: nil
        )
    }

    /// A table shared with other phones. `seed` deals the same cards on every one of them.
    convenience init(
        config: MatchConfig,
        seats: [Seat],
        localSeat: Int,
        seed: UInt64,
        dealer: Int,
        ruleMods: Bool,
        place: TablePlace,
        publicName: String
    ) {
        let round = Self.makeRound(seats: seats.count, dealer: dealer, seed: seed, ruleMods: ruleMods)
        self.init(
            config: config,
            seats: seats,
            localSeat: localSeat,
            round: round,
            isHost: localSeat == 0,
            isMultiplayer: true,
            place: place,
            publicName: publicName,
            sharedRuleMods: ruleMods
        )
    }

    private init(
        config: MatchConfig,
        seats: [Seat],
        localSeat: Int,
        round: RoundState,
        isHost: Bool,
        isMultiplayer: Bool,
        place: TablePlace,
        publicName: String,
        sharedRuleMods: Bool?
    ) {
        self.config = config
        self.seats = seats
        self.localSeat = localSeat
        self.isHost = isHost
        self.isMultiplayer = isMultiplayer
        self.place = place
        self.publicName = publicName
        self.sharedRuleMods = sharedRuleMods
        self.round = round
        carriedTotals = Array(repeating: 0, count: seats.count)
        shownScores = Array(repeating: 0, count: seats.count)
        zones = Self.stockZones(for: round)
        ai = AIPlayer(difficulty: config.difficulty)
    }

    // MARK: Derived state for the views

    var activeSeat: Int? { stage == .playing ? round.current : nil }

    func shownTotal(of seat: Int) -> Int { carriedTotals[seat] + shownScores[seat] }

    /// Table cards the player can take right now, given the selected card or the pending flip.
    var targetCards: Set<Int> {
        switch prompt {
        case .none:
            return []
        case .playCard:
            guard let selected else { return [] }
            return Set(round.captureOptions(for: selected).map(\.id))
        case .flipTarget(_, let options):
            return Set(options.map(\.id))
        }
    }

    /// Cards in the player's hand that would capture something, for the hint lift.
    var capturingHandCards: Set<Int> {
        guard prompt == .playCard else { return [] }
        let hand = round.hands[localSeat]
        return Set(hand.filter { !round.captureOptions(for: $0).isEmpty }.map(\.id))
    }

    var status: Status {
        if let notice { return .message(notice) }
        switch stage {
        case .dealing:
            return .message("Dealing…")
        case .roundOver, .matchOver:
            return .message("Round complete")
        case .playing:
            break
        }
        switch prompt {
        case .flipTarget(let card, _):
            return .message("\(card.label) can take either · tap one")
        case .playCard:
            guard let card = selected else { return .message("Your turn · choose a card") }
            let options = round.captureOptions(for: card)
            guard let best = round.bestTarget(for: card) else {
                return .action("Place \(card.label) on the table")
            }
            if needsChoice(for: card, among: options) {
                return .message("Tap a glowing card to capture")
            }
            let taken = round.cardsTaken(by: card, capturing: best)
            let match = round.matchScore(of: [card] + taken)
            let names = taken.count == 1 ? best.label : "all three"
            guard match.points > 0 else { return .action("Capture \(names)") }
            let mark = match.multiplier > 1 ? " · ×\(match.multiplier)" : ""
            return .action("Capture \(names)\(mark) · +\(match.points)")
        case .none:
            if let thinkingSeat { return .message("\(seats[thinkingSeat].name) is thinking…") }
            return .message(round.current == localSeat ? "Your turn" : "\(seats[round.current].name)'s turn")
        }
    }

    var standings: [Standing] {
        seats.map { seat in
            Standing(
                seat: seat,
                roundPoints: round.score(of: seat.id),
                total: carriedTotals[seat.id] + round.score(of: seat.id)
            )
        }
        .sorted { ($0.total, $0.roundPoints) > ($1.total, $1.roundPoints) }
    }

    /// Seats with the most points this round.
    var roundLeaders: [Seat] {
        let best = round.scores.max() ?? 0
        return seats.filter { round.score(of: $0.id) == best }
    }

    /// Seats with the most points across the match so far.
    var matchLeaders: [Seat] {
        let totals = standings
        let best = totals.map(\.total).max() ?? 0
        return totals.filter { $0.total == best }.map(\.seat)
    }

    var humanWonMatch: Bool {
        stage == .matchOver && matchLeaders.map(\.id) == [localSeat]
    }

    // MARK: Lifecycle

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        beginRound()
    }

    func stop() {
        if isMultiplayer { send(.leave(name: publicName)) }
        transport?.close()
        transport = nil
        task?.cancel()
        task = nil
        cancelWait()
    }

    func attach(_ transport: any TableTransport) {
        self.transport = transport
        transport.onMessage = { [weak self] message in
            self?.receive(message)
        }
    }

    func nextRound() {
        guard stage == .roundOver || (isMultiplayer && stage == .matchOver) else { return }
        if isMultiplayer {
            if isHost {
                hostDeal(reset: stage == .matchOver)
            } else {
                send(.again)
            }
            return
        }
        guard stage == .roundOver else { return }
        let number = roundNumber + 1
        // The deal passes to the left each round.
        let dealer = (seats.count - 1 + number - 1) % seats.count
        let next = Self.makeRound(seats: seats.count, dealer: dealer, seed: nil, ruleMods: nil)
        install(next, number: number, resetTotals: false)
    }

    private func beginRound() {
        run {
            try await self.dealCards()
            try await self.advance()
        }
    }

    private func run(_ operation: @escaping () async throws -> Void) {
        task?.cancel()
        task = Task {
            do {
                try await operation()
            } catch is CancellationError {
                // The player left the table, or a phone dropped out.
            } catch {
                if isMultiplayer {
                    abandon("The table got out of step.")
                } else {
                    assertionFailure("Illegal move reached the engine: \(error)")
                }
            }
        }
    }

    // MARK: Player input

    func canPlay(_ card: Card) -> Bool {
        prompt == .playCard && round.hands[localSeat].contains(card)
    }

    /// First tap selects a card and lights up what it can capture. A second tap plays it,
    /// unless the player still has to choose between targets of different value.
    func tapHandCard(_ card: Card) {
        guard canPlay(card) else { return }
        if selected == card {
            playSelected()
        } else {
            select(card)
        }
    }

    func select(_ card: Card) {
        guard canPlay(card), selected != card else { return }
        Haptics.select()
        Sound.select()
        withAnimation(.snappy(duration: 0.22)) { selected = card }
    }

    func deselect() {
        guard selected != nil else { return }
        withAnimation(.snappy(duration: 0.22)) { selected = nil }
    }

    func playSelected() {
        guard let card = selected else { return }
        playIfUnambiguous(card)
    }

    /// Plays `card` when there is nothing to choose: no capture at all, or targets of equal value.
    /// Otherwise leaves it selected so the player can pick a target.
    func playIfUnambiguous(_ card: Card) {
        guard canPlay(card) else { return }
        let options = round.captureOptions(for: card)
        if needsChoice(for: card, among: options) {
            select(card)
        } else {
            submit(Move(card: card, target: round.bestTarget(for: card)))
        }
    }

    func play(_ card: Card, capturing target: Card) {
        guard canPlay(card), round.captureOptions(for: card).contains(target) else { return }
        submit(Move(card: card, target: target))
    }

    func tapTableCard(_ card: Card) {
        switch prompt {
        case .none:
            break
        case .playCard:
            if let selected, round.captureOptions(for: selected).contains(card) {
                submit(Move(card: selected, target: card))
            } else {
                deselect()
            }
        case .flipTarget(_, let options):
            guard options.contains(card) else { return }
            withAnimation(.snappy) { prompt = .none }
            if isMultiplayer { send(.flip(target: card.id)) }
            run {
                try await self.resolveFlip(capturing: card)
                try await self.advance()
            }
        }
    }

    private func submit(_ move: Move) {
        guard prompt == .playCard else { return }
        prompt = .none
        if isMultiplayer { send(.play(card: move.card.id, target: move.target?.id)) }
        run {
            try await self.perform(move)
            try await self.advance()
        }
    }

    /// A choice only matters when the options differ in value. A sweep takes every option anyway.
    private func needsChoice(for card: Card, among options: [Card]) -> Bool {
        guard options.count > 1 else { return false }
        if card.pairsWithOwnRank && options.count == 3 { return false }
        return Set(options.map { round.matchScore(of: [card, $0]).points }).count > 1
    }

    // MARK: Turn loop

    private func advance() async throws {
        while true {
            try Task.checkCancellation()
            let seat = round.current
            switch round.phase {
            case .finished:
                try await finishRound()
                return

            case .playing:
                if seat == localSeat {
                    withAnimation(.snappy) { prompt = .playCard }
                    return
                }
                let move: Move
                if isMultiplayer {
                    move = try await remotePlay()
                } else {
                    move = try await think(for: seat)
                }
                try await perform(move)

            case .flipping:
                try await flipStock()

            case .resolvingFlip(let card):
                let options = round.captureOptions(for: card)
                if needsChoice(for: card, among: options), seat == localSeat {
                    withAnimation(.snappy) { prompt = .flipTarget(card: card, options: options) }
                    return
                }
                let target: Card?
                if !needsChoice(for: card, among: options) {
                    target = round.bestTarget(for: card)
                } else if isMultiplayer {
                    target = try await remoteFlip()
                } else {
                    var generator = SystemRandomNumberGenerator()
                    let known = round.observation(for: seat).multipliers
                    target = ai.chooseFlipTarget(
                        among: options,
                        capturing: card,
                        multipliers: known,
                        ruleMods: round.ruleMods,
                        using: &generator
                    )
                }
                try await resolveFlip(capturing: target)
            }
        }
    }

    /// Picks the AI's move off the main actor, and holds the turn long enough to read as thought.
    private func think(for seat: Int) async throws -> Move {
        withAnimation(.snappy) { thinkingSeat = seat }
        let observation = round.observation(for: seat)
        let ai = self.ai
        let decision = Task.detached(priority: .userInitiated) {
            var generator = SystemRandomNumberGenerator()
            return ai.chooseMove(for: observation, using: &generator)
        }
        try await pause(Double.random(in: 0.65...1.05))
        let move = await decision.value
        try Task.checkCancellation()
        return move
    }

    private func perform(_ move: Move) async throws {
        let seat = round.current
        let capture = try round.play(move.card, capturing: move.target)
        withAnimation(travel) {
            selected = nil
            thinkingSeat = nil
            fanHand(of: seat)
        }
        try await settle(move.card, capture: capture, target: move.target, seat: seat)
    }

    private func flipStock() async throws {
        let card = try round.flip()
        elevated.insert(card.id)
        withAnimation(travel) { zones[card.id] = .reveal }
        Haptics.place()
        Sound.place()
        try await pause(0.85)
    }

    private func resolveFlip(capturing target: Card?) async throws {
        guard case .resolvingFlip(let card) = round.phase else { return }
        let seat = round.current
        let capture = try round.resolveFlip(capturing: target)
        try await settle(card, capture: capture, target: target, seat: seat)
    }

    /// Moves a played or flipped card to its resting place: an empty table slot, or onto the card
    /// it captures and then into the capturing player's pile.
    private func settle(_ card: Card, capture: Capture?, target: Card?, seat: Int) async throws {
        elevated.insert(card.id)
        guard let capture else {
            withAnimation(travel) {
                let slot = slots.firstIndex(of: nil) ?? slots.endIndex
                if slot == slots.endIndex { slots.append(card) } else { slots[slot] = card }
                zones[card.id] = .layout(slot: slot)
            }
            Haptics.place()
            Sound.place()
            try await pause(0.5)
            elevated.remove(card.id)
            return
        }

        let slot = slots.firstIndex(of: target ?? capture.taken[0]) ?? 0
        withAnimation(travel) { zones[card.id] = .striking(slot: slot) }
        try await pause(0.8)
        try await collect(
            [card] + capture.taken,
            for: seat,
            from: slot,
            points: capture.points,
            multiplier: capture.multiplier
        )
    }

    /// Sweeps captured cards into a player's pile and updates the displayed score when they land.
    private func collect(_ cards: [Card], for seat: Int, from slot: Int, points: Int, multiplier: Int) async throws {
        if multiplier > 1, points > 0 {
            showStamp(multiplier, at: slot)
            Haptics.multiplier()
            Sound.multiplier()
            withAnimation(.spring(duration: 0.4 * pace, bounce: 0.6)) {
                bursting = Set(cards.map(\.id))
            }
            // Real time, matching the stamp's own clock, so the × is gone before the points appear.
            try await pause(0.66 / pace)
        }

        let firstIndex = round.captured[seat].count - cards.count
        elevated.formUnion(cards.map(\.id))
        Haptics.capture()
        Sound.capture()
        withAnimation(.spring(duration: 0.5 * pace, bounce: 0.1)) {
            for (offset, card) in cards.enumerated() {
                if let held = slots.firstIndex(of: card) { slots[held] = nil }
                zones[card.id] = .pile(seat: seat, index: firstIndex + offset)
            }
            while slots.last == .some(nil) { slots.removeLast() }
        }
        if points > 0 { showPop(points, multiplier: multiplier, at: slot) }
        try await pause(multiplier > 1 ? 1.15 : 0.5)
        withAnimation(.snappy) { shownScores[seat] = round.score(of: seat) }
        elevated.subtract(cards.map(\.id))
        if !bursting.isEmpty {
            withAnimation(.easeOut(duration: 0.25)) { bursting = [] }
        }
        try await pause(0.2)
    }

    private func finishRound() async throws {
        try await pause(0.6)
        let isLastRound = roundNumber >= config.rounds
        withAnimation(.spring(duration: 0.5)) {
            thinkingSeat = nil
            stage = isLastRound ? .matchOver : .roundOver
        }
        if notice == nil, let queuedDeal {
            let deal = queuedDeal
            self.queuedDeal = nil
            installDeal(deal)
            return
        }
        if againWaiting, notice == nil {
            againWaiting = false
            hostDeal(reset: isLastRound)
            return
        }
        if isLastRound {
            if !isMultiplayer {
                MatchRecord.add(won: humanWonMatch, against: config.difficulty)
            }
            Haptics.finish(won: humanWonMatch)
            Sound.finish(won: humanWonMatch)
        } else {
            Haptics.finish(won: roundLeaders.contains { $0.isHuman })
            Sound.finish(won: roundLeaders.contains { $0.isHuman })
        }
    }

    // MARK: Dealing

    private func dealCards() async throws {
        Sound.deal()
        try await pause(0.7)
        let handSize = RoundState.handSize(playerCount: seats.count)
        let leader = round.current
        for index in 0..<handSize {
            for offset in 0..<seats.count {
                let seat = (leader + offset) % seats.count
                let card = round.hands[seat][index]
                withAnimation(travel) { zones[card.id] = .hand(seat: seat, index: index, count: handSize) }
                try await pause(0.05)
            }
        }
        try await pause(0.3)

        let opening = round.openingCapture.isEmpty ? round.layout : round.openingCapture
        for card in opening {
            withAnimation(travel) {
                slots.append(card)
                zones[card.id] = .layout(slot: slots.count - 1)
            }
            Haptics.place()
            Sound.place()
            try await pause(0.14)
        }
        try await pause(0.4)

        if !round.openingCapture.isEmpty {
            // Four of a kind that nothing could ever capture goes straight to the dealer.
            let match = round.matchScore(of: round.openingCapture)
            try await pause(0.5)
            try await collect(
                round.openingCapture,
                for: round.dealer,
                from: 0,
                points: match.points,
                multiplier: match.multiplier
            )
        }
        withAnimation(.snappy) { stage = .playing }
    }

    private func fanHand(of seat: Int) {
        let hand = round.hands[seat]
        for (index, card) in hand.enumerated() {
            zones[card.id] = .hand(seat: seat, index: index, count: hand.count)
        }
    }

    private static func makeRound(seats: Int, dealer: Int, seed: UInt64?, ruleMods: Bool?) -> RoundState {
        let mods = ruleMods ?? (UserDefaults.standard.object(forKey: SettingsKey.ruleMods) as? Bool ?? true)
        if let seed {
            var generator = SeededGenerator(seed: seed)
            return RoundState.deal(playerCount: seats, dealer: dealer, ruleMods: mods, using: &generator)
        }
        var generator = SystemRandomNumberGenerator()
        return RoundState.deal(playerCount: seats, dealer: dealer, ruleMods: mods, using: &generator)
    }

    /// Every card starts in the draw pile, stacked so that the first card dealt is on top.
    private static func stockZones(for round: RoundState) -> [CardZone] {
        var zones = Array(repeating: CardZone.stock(depth: 0), count: 52)
        for (depth, card) in round.stock.enumerated() {
            zones[card.id] = .stock(depth: depth)
        }
        var dealt: [Card] = []
        let handSize = RoundState.handSize(playerCount: round.playerCount)
        for index in 0..<handSize {
            for offset in 0..<round.playerCount {
                dealt.append(round.hands[(round.current + offset) % round.playerCount][index])
            }
        }
        dealt += round.openingCapture.isEmpty ? round.layout : round.openingCapture
        for (order, card) in dealt.enumerated() {
            zones[card.id] = .stock(depth: 51 - order)
        }
        return zones
    }

    // MARK: Shared table

    private func send(_ message: TableMessage) {
        transport?.send(message)
    }

    func receive(_ message: TableMessage) {
        switch message {
        case .play, .flip:
            if let waiter, waiter.matches(message) {
                self.waiter = nil
                waiter.continuation.resume(returning: message)
            } else {
                inbox.append(message)
            }
        case .deal(let seed, let round, let dealer, let ruleMods):
            guard notice == nil else { return }
            let deal = (seed: seed, round: round, dealer: dealer, ruleMods: ruleMods)
            if stage == .roundOver || stage == .matchOver {
                installDeal(deal)
            } else {
                queuedDeal = deal
            }
        case .again:
            guard isHost, notice == nil else { return }
            switch stage {
            case .roundOver, .matchOver:
                hostDeal(reset: stage == .matchOver)
            case .playing where round.phase == .finished:
                againWaiting = true
            case .dealing, .playing:
                break
            }
        case .leave(let name):
            abandon("\(name) left the table")
        case .hello, .roster:
            break
        }
    }

    private func hostDeal(reset: Bool) {
        let number = reset ? 1 : roundNumber + 1
        let dealer = (seats.count - 1 + number - 1) % seats.count
        let seed = UInt64.random(in: 1...UInt64.max)
        let mods = sharedRuleMods ?? true
        send(.deal(seed: seed, round: number, dealer: dealer, ruleMods: mods))
        installDeal((seed: seed, round: number, dealer: dealer, ruleMods: mods))
    }

    private func installDeal(_ deal: (seed: UInt64, round: Int, dealer: Int, ruleMods: Bool)) {
        let next = Self.makeRound(seats: seats.count, dealer: deal.dealer, seed: deal.seed, ruleMods: deal.ruleMods)
        install(next, number: deal.round, resetTotals: deal.round == 1)
    }

    private func install(_ next: RoundState, number: Int, resetTotals: Bool) {
        if resetTotals {
            carriedTotals = Array(repeating: 0, count: seats.count)
        } else {
            for seat in seats.indices {
                carriedTotals[seat] += round.score(of: seat)
            }
        }
        roundNumber = number
        withAnimation(.spring(duration: 0.6 * pace)) {
            round = next
            zones = Self.stockZones(for: next)
            slots = []
            pops = []
            stamps = []
            bursting = []
            shownScores = Array(repeating: 0, count: seats.count)
            selected = nil
            prompt = .none
            thinkingSeat = nil
            notice = nil
            stage = .dealing
        }
        beginRound()
    }

    private func remotePlay() async throws -> Move {
        let message = try await nextMessage { if case .play = $0 { true } else { false } }
        guard case .play(let cardID, let targetID) = message, let card = Card.with(id: cardID) else {
            throw CancellationError()
        }
        return Move(card: card, target: targetID.flatMap(Card.with(id:)))
    }

    private func remoteFlip() async throws -> Card? {
        let message = try await nextMessage { if case .flip = $0 { true } else { false } }
        guard case .flip(let targetID) = message else { throw CancellationError() }
        return targetID.flatMap(Card.with(id:))
    }

    private func nextMessage(where matches: @escaping (TableMessage) -> Bool) async throws -> TableMessage {
        if let index = inbox.firstIndex(where: matches) {
            return inbox.remove(at: index)
        }
        return try await withCheckedThrowingContinuation { continuation in
            waiter = (matches, continuation)
        }
    }

    private func cancelWait() {
        waiter?.continuation.resume(throwing: CancellationError())
        waiter = nil
    }

    private func abandon(_ reason: String) {
        guard notice == nil else { return }
        notice = reason
        cancelWait()
        task?.cancel()
    }

    // MARK: Timing

    private var pace: Double { fastAnimations ? 0.55 : 1 }

    private var travel: Animation { .spring(duration: 0.45 * pace, bounce: 0.16) }

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(for: .seconds(seconds * pace))
    }

    private func showPop(_ points: Int, multiplier: Int, at slot: Int) {
        let pop = ScorePop(points: points, multiplier: multiplier, slot: slot)
        pops.append(pop)
        let lifetime = multiplier > 1 ? 1.45 : 1.3
        Task {
            try? await Task.sleep(for: .seconds(lifetime))
            pops.removeAll { $0.id == pop.id }
        }
    }

    private func showStamp(_ multiplier: Int, at slot: Int) {
        let stamp = MultiplierStamp(multiplier: multiplier, slot: slot)
        stamps.append(stamp)
        Task {
            try? await Task.sleep(for: .seconds(0.62))
            stamps.removeAll { $0.id == stamp.id }
        }
    }
}
