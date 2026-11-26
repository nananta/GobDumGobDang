import SwiftUI
import GobEngine

/// The table. Every one of the 52 cards is a single view for the whole round, positioned from
/// its zone, so moving a card between zones is what animates it.
struct GameView: View {
    let model: GameViewModel
    let onRematch: () -> Void
    let onExit: () -> Void

    @AppStorage(SettingsKey.cardSize) private var cardSize = CardSize.standard
    @AppStorage(SettingsKey.deckStyle) private var deckStyle = DeckStyle.red
    @AppStorage(SettingsKey.tableColor) private var tableColor = TableColor.pond
    @AppStorage(SettingsKey.pointBadges) private var showsPoints = true
    @AppStorage(SettingsKey.hints) private var showsHints = true
    @AppStorage(SettingsKey.fastAnimations) private var fastAnimations = false

    @State private var drag: DragState?
    @State private var sheet: GameSheet?
    @State private var isConfirmingExit = false

    private struct DragState {
        let card: Card
        var translation: CGSize
    }

    private enum GameSheet: Identifiable {
        case rules, settings
        case captured(seat: Int)

        var id: String {
            switch self {
            case .rules: "rules"
            case .settings: "settings"
            case .captured(let seat): "captured-\(seat)"
            }
        }
    }

    private static let tableSpace = "table"

    var body: some View {
        GeometryReader { proxy in
            let metrics = TableMetrics(
                size: proxy.size,
                seatCount: model.seats.count,
                slotCount: model.slots.count,
                cardScale: cardSize.scale,
                humanSeat: model.localSeat
            )
            ZStack {
                TableMat(metrics: metrics, stockCount: model.round.stock.count, felt: tableColor)
                    .contentShape(Rectangle())
                    .onTapGesture { model.deselect() }

                header(metrics)
                opponentBadges(metrics)
                humanBar(metrics)
                cards(metrics)
                handMultiplierLabels(metrics)

                ForEach(model.stamps) { stamp in
                    MultiplierStampView(multiplier: stamp.multiplier)
                        .position(metrics.slotCenter(stamp.slot))
                        .zIndex(2050)
                }

                ForEach(model.pops) { pop in
                    ScorePopView(points: pop.points, multiplier: pop.multiplier)
                        .fixedSize()
                        .position(metrics.slotCenter(pop.slot))
                        .zIndex(2100)
                }
            }
            .coordinateSpace(.named(Self.tableSpace))
        }
        .background { PondBackground(scene: .table) }
        .overlay {
            if model.stage == .roundOver || model.stage == .matchOver {
                RoundSummaryView(
                    model: model,
                    onNextRound: { model.nextRound() },
                    onRematch: onRematch,
                    onExit: onExit
                )
                .transition(.opacity)
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .rules:
                RulesView()
            case .settings:
                SettingsView()
            case .captured(let seat):
                CapturedCardsView(model: model, focusSeat: seat)
            }
        }
        .alert("Leave this match?", isPresented: $isConfirmingExit) {
            Button("Leave", role: .destructive, action: onExit)
            Button("Keep playing", role: .cancel) {}
        } message: {
            Text("The match will not be saved.")
        }
        .onAppear {
            model.fastAnimations = fastAnimations
            model.start()
        }
        .onChange(of: fastAnimations) { _, isFast in
            model.fastAnimations = isFast
        }
        .onDisappear { model.stop() }
    }

    // MARK: Chrome

    private func header(_ metrics: TableMetrics) -> some View {
        HStack(spacing: 8) {
            CircleIconButton(systemName: "xmark", label: "Leave match") {
                if model.stage == .matchOver { onExit() } else { isConfirmingExit = true }
            }
            Spacer()
            VStack(spacing: 1) {
                Text(model.config.rounds > 1 ? "ROUND \(model.roundNumber) OF \(model.config.rounds)" : "SINGLE ROUND")
                    .font(.ui(12, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Theme.gold)
                Text(model.place == .solo
                     ? "\(model.config.difficulty.title) · \(model.config.difficulty.thaiTitle)"
                     : model.place.title)
                    .font(.ui(11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .accessibilityElement(children: .combine)
            Spacer()
            CircleIconButton(systemName: "questionmark", label: "How to play") { sheet = .rules }
            CircleIconButton(systemName: "gearshape.fill", label: "Settings") { sheet = .settings }
        }
        .padding(.horizontal, 12)
        .frame(width: metrics.header.width, height: metrics.header.height)
        .position(x: metrics.header.midX, y: metrics.header.midY)
    }

    private func opponentBadges(_ metrics: TableMetrics) -> some View {
        ForEach(model.seats.filter { !$0.isLocal }) { seat in
            Button {
                sheet = .captured(seat: seat.id)
            } label: {
                badge(for: seat, metrics: metrics)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows captured cards")
            .position(metrics.opponentBadgeCenter(seat: seat.id))
        }
    }

    private func humanBar(_ metrics: TableMetrics) -> some View {
        let human = model.seats[model.localSeat]
        return HStack(spacing: 8) {
            Button {
                sheet = .captured(seat: human.id)
            } label: {
                badge(for: human, metrics: metrics)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows captured cards")

            StatusPill(status: model.status, isYourTurn: model.activeSeat == model.localSeat) {
                model.playSelected()
            }
                .frame(maxWidth: .infinity)

            // Room for the player's capture pile, which is drawn in the card layer.
            Color.clear.frame(width: metrics.pileWidth + 14)
        }
        .padding(.horizontal, 12)
        .frame(width: metrics.humanBar.width, height: metrics.humanBar.height)
        .position(x: metrics.humanBar.midX, y: metrics.humanBar.midY)
    }

    private func badge(for seat: Seat, metrics: TableMetrics) -> some View {
        PlayerBadge(
            seat: seat,
            avatarSize: metrics.avatar,
            points: model.shownScores[seat.id],
            total: model.shownTotal(of: seat.id),
            showsTotal: model.roundNumber > 1,
            isActive: model.activeSeat == seat.id,
            isThinking: model.thinkingSeat == seat.id
        )
    }

    // MARK: Cards

    private func cards(_ metrics: TableMetrics) -> some View {
        let targets = model.targetCards
        let hints = showsHints ? model.capturingHandCards : []
        return ForEach(Card.fullDeck) { card in
            let zone = model.zones[card.id]
            let placement = placement(for: card, in: zone, metrics: metrics, hints: hints)
            PlayingCardView(
                card: card,
                width: metrics.card.width,
                faceUp: placement.faceUp,
                deck: deckStyle,
                showsPoints: showsPoints,
                multiplier: model.round.multiplier(for: card),
                pointValue: model.round.points(of: card),
                bursts: model.bursting.contains(card.id),
                glow: glow(for: card, in: zone, targets: targets, hints: hints),
                dimmed: isDimmed(card, in: zone, targets: targets),
                castsShadow: castsShadow(in: zone),
                accessibility: accessibility(for: card, in: zone, targets: targets)
            )
            .onTapGesture { tap(card, in: zone) }
            .gesture(dragGesture(for: card, metrics: metrics), isEnabled: isInHumanHand(zone))
            .scaleEffect(placement.scale)
            .rotationEffect(placement.rotation)
            .position(placement.center)
            .zIndex(placement.z)
        }
    }

    /// Cards farther left in the fan sit under the next card, which hides the stamp in the middle.
    /// A label above the covered card stays readable.
    private func handMultiplierLabels(_ metrics: TableMetrics) -> some View {
        let hints = showsHints ? model.capturingHandCards : []
        return ForEach(Card.fullDeck) { card in
            if let factor = model.round.multiplier(for: card),
               case .hand(let seat, let index, let count) = model.zones[card.id],
               seat == model.localSeat,
               index < count - 1 {
                let placement = placement(for: card, in: model.zones[card.id], metrics: metrics, hints: hints)
                let labelSize = metrics.card.width * 0.55
                let cardTop = placement.center.y - metrics.card.height * placement.scale / 2
                // The next card covers the right side, so hang the label on the visible left edge.
                let cardLeft = placement.center.x - metrics.card.width * placement.scale / 2
                MultiplierBadge(factor: factor, size: labelSize)
                    .position(x: cardLeft + labelSize * 0.34, y: cardTop - labelSize * 0.36)
                    .zIndex(1400)
                    .allowsHitTesting(false)
            }
        }
    }

    /// The zone's resting placement, adjusted for what the player is doing with the card.
    private func placement(
        for card: Card,
        in zone: CardZone,
        metrics: TableMetrics,
        hints: Set<Int>
    ) -> Placement {
        var placement = metrics.placement(for: card, in: zone)
        if model.elevated.contains(card.id) { placement.z += 500 }
        guard isInHumanHand(zone) else { return placement }

        if let drag, drag.card == card {
            placement.center.x += drag.translation.width
            placement.center.y += drag.translation.height
            placement.rotation = .zero
            placement.scale = 1.1
            placement.z = 1500
        } else if model.selected == card {
            placement.center.y -= metrics.card.height * 0.3
            placement.scale = 1.06
        } else if hints.contains(card.id) {
            placement.center.y -= 10
        }
        return placement
    }

    private func isInHumanHand(_ zone: CardZone) -> Bool {
        if case .hand(let seat, _, _) = zone { return seat == model.localSeat }
        return false
    }

    private func glow(for card: Card, in zone: CardZone, targets: Set<Int>, hints: Set<Int>) -> CardGlow {
        if case .layout = zone, targets.contains(card.id) { return .target }
        if isInHumanHand(zone), hints.contains(card.id), model.selected != card { return .hint }
        return .none
    }

    /// While the player is choosing a capture, table cards that are not options fall back.
    private func isDimmed(_ card: Card, in zone: CardZone, targets: Set<Int>) -> Bool {
        guard case .layout = zone, !targets.isEmpty else { return false }
        return !targets.contains(card.id)
    }

    /// Only the bottom card of the draw pile casts a shadow, or the pile turns into a dark smear.
    private func castsShadow(in zone: CardZone) -> Bool {
        if case .stock(let depth) = zone { return depth == 0 }
        return true
    }

    /// Face-down piles and capture heaps stay out of the accessibility tree; the stock label
    /// and the player badges describe them.
    private func accessibility(for card: Card, in zone: CardZone, targets: Set<Int>) -> CardAccessibility? {
        switch zone {
        case .hand(let seat, _, _) where seat == model.localSeat:
            .hand
        case .layout:
            targets.contains(card.id) ? .target : .table
        case .reveal, .striking:
            .flipped
        case .hand, .stock, .pile:
            nil
        }
    }

    private func tap(_ card: Card, in zone: CardZone) {
        switch zone {
        case .hand(let seat, _, _) where seat == model.localSeat:
            model.tapHandCard(card)
        case .layout:
            model.tapTableCard(card)
        case .pile(let seat, _):
            sheet = .captured(seat: seat)
        case .hand, .stock, .reveal, .striking:
            break
        }
    }

    /// Dragging a card up out of the hand plays it. Dropping it on a card it can capture takes
    /// that card; dropping it anywhere else on the table plays it if there is nothing to choose.
    private func dragGesture(for card: Card, metrics: TableMetrics) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(Self.tableSpace))
            .onChanged { value in
                guard model.canPlay(card) else { return }
                model.select(card)
                drag = DragState(card: card, translation: value.translation)
            }
            .onEnded { value in
                guard drag?.card == card else { return }
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { drag = nil }
                guard value.location.y < metrics.humanBar.minY else { return }

                let reach = metrics.card.height * 0.75
                let nearest = model.round.captureOptions(for: card)
                    .compactMap { option -> (card: Card, distance: CGFloat)? in
                        guard let slot = model.slots.firstIndex(of: option) else { return nil }
                        let center = metrics.slotCenter(slot)
                        return (option, hypot(center.x - value.location.x, center.y - value.location.y))
                    }
                    .filter { $0.distance < reach }
                    .min { $0.distance < $1.distance }

                if let nearest {
                    model.play(card, capturing: nearest.card)
                } else {
                    model.playIfUnambiguous(card)
                }
            }
    }
}
