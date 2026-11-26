import SwiftUI
import GobEngine

/// Shown over the table between rounds and at the end of the match.
struct RoundSummaryView: View {
    let model: GameViewModel
    let onNextRound: () -> Void
    let onRematch: () -> Void
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isMatchOver: Bool { model.stage == .matchOver }
    private var leaders: [Seat] { isMatchOver ? model.matchLeaders : model.roundLeaders }

    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            if model.humanWonMatch {
                PetalRain().ignoresSafeArea()
            }

            VStack(spacing: 14) {
                crownedFrogs

                VStack(spacing: 5) {
                    Text(headline)
                        .font(.display(28))
                        .foregroundStyle(Theme.goldGradient)
                        .multilineTextAlignment(.center)
                    Text(detail)
                        .font(.ui(14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 8) {
                    ForEach(model.standings) { standing in
                        row(for: standing)
                    }
                }

                if isMatchOver {
                    Button("Play again", action: onRematch)
                        .buttonStyle(GoldButtonStyle())
                    Button("Back to menu", action: onExit)
                        .buttonStyle(GhostButtonStyle())
                } else {
                    Button("Deal round \(model.roundNumber + 1)", action: onNextRound)
                        .buttonStyle(GoldButtonStyle())
                }
            }
            .padding(22)
            .frame(maxWidth: 420)
            .background(PanelBackground(cornerRadius: 28))
            .padding(.horizontal, 20)
        }
    }

    private var headline: String {
        let humanLeads = leaders.contains { $0.isHuman }
        let scope = isMatchOver ? (model.config.rounds > 1 ? "the match" : "the round") : "round \(model.roundNumber)"
        if leaders.count > 1 {
            let names = leaders.map { $0.isHuman ? "You" : $0.name }.formatted(.list(type: .and))
            return "\(names) tie \(scope)"
        }
        if humanLeads {
            return isMatchOver ? "You win \(scope)!" : "You take \(scope)"
        }
        let name = leaders.first?.name ?? ""
        return isMatchOver ? "\(name) wins \(scope)" : "\(name) takes \(scope)"
    }

    private var detail: String {
        guard isMatchOver else {
            return "Round \(model.roundNumber + 1) of \(model.config.rounds) is next."
        }
        if model.humanWonMatch {
            if model.isMultiplayer { return "You out-fished the table." }
            return "You out-fished the \(model.config.difficulty.title) table."
        }
        return leaders.contains { $0.isHuman } ? "Honours even." : "The next deal may be kinder."
    }

    /// A small bob, stepped rather than tied to the display, so the results screen can rest.
    private var crownedFrogs: some View {
        let row = HStack(spacing: -14) {
            ForEach(leaders) { seat in
                FrogView(style: seat.frog, hat: isMatchOver ? .crown : nil)
                    .frame(width: 84, height: 84)
            }
        }
        return Group {
            if reduceMotion {
                row.offset(y: -1)
            } else {
                TimelineView(.periodic(from: .now, by: 1.0 / 8)) { timeline in
                    let wave = sin(timeline.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.2)
                    row.offset(y: -1 - 4 * wave)
                }
            }
        }
    }

    private func row(for standing: Standing) -> some View {
        let leads = leaders.contains(standing.seat)
        return HStack(spacing: 10) {
            FrogAvatar(style: standing.seat.frog, size: 38)
            VStack(alignment: .leading, spacing: 4) {
                Text(standing.seat.name)
                    .font(.ui(15, weight: .bold))
                    .foregroundStyle(.white)
                // Share of the points on offer. Multipliers can raise the pot above the base deck.
                GeometryReader { proxy in
                    let pot = max(Card.totalPoints(ruleMods: model.round.ruleMods), model.round.scores.reduce(0, +))
                    Capsule()
                        .fill(.white.opacity(0.1))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(Theme.goldGradient)
                                .frame(width: proxy.size.width * CGFloat(standing.roundPoints) / CGFloat(pot))
                        }
                }
                .frame(height: 5)
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(standing.total)")
                    .font(.ui(22, weight: .heavy))
                    .foregroundStyle(Theme.gold)
                if model.config.rounds > 1 {
                    Text("+\(standing.roundPoints) this round")
                        .font(.ui(10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .frame(minWidth: 86, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.white.opacity(leads ? 0.1 : 0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.gold.opacity(leads ? 0.6 : 0), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(standing.seat.name), \(standing.total) points")
    }
}
