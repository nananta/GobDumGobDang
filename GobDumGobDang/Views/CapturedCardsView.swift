import SwiftUI
import GobEngine

/// Everything each player has captured this round. Captures are public, so this is fair to show.
struct CapturedCardsView: View {
    let model: GameViewModel
    let focusSeat: Int

    @Environment(\.dismiss) private var dismiss

    /// The player who was tapped comes first.
    private var orderedSeats: [Seat] {
        model.seats.filter { $0.id == focusSeat } + model.seats.filter { $0.id != focusSeat }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(orderedSeats) { seat in
                        pile(for: seat)
                    }
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.pondDeep)
            .navigationTitle("Captured cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Theme.gold)
        .presentationDetents([.medium, .large])
    }

    private func pile(for seat: Seat) -> some View {
        // Scoring cards first, most valuable at the front.
        let cards = model.round.captured[seat.id].sorted { first, second in
            let firstPoints = model.round.points(of: first)
            let secondPoints = model.round.points(of: second)
            if firstPoints != secondPoints { return firstPoints > secondPoints }
            if first.rank != second.rank { return first.rank > second.rank }
            return first.suit.rawValue < second.suit.rawValue
        }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                FrogAvatar(style: seat.frog, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(seat.name)
                        .font(.ui(17, weight: .bold))
                        .foregroundStyle(.white)
                    Text("\(cards.count) cards")
                        .font(.ui(12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Text("\(model.round.score(of: seat.id))")
                    .font(.ui(26, weight: .heavy))
                    .foregroundStyle(Theme.gold)
            }
            .accessibilityElement(children: .combine)

            if cards.isEmpty {
                Text("Nothing captured yet")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.5))
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(cards) { card in
                        let multiplier = model.round.multiplier(for: card)
                        let points = model.round.points(of: card)
                        CardFace(card: card, width: 44, multiplier: multiplier, pointValue: points)
                            .opacity(points > 0 || multiplier != nil ? 1 : 0.4)
                            .accessibilityLabel(capturedLabel(card, points: points, multiplier: multiplier))
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PanelBackground(cornerRadius: 20))
    }

    private func capturedLabel(_ card: Card, points: Int, multiplier: Int?) -> String {
        var label = points > 0 ? "\(card.spokenName), \(points) points" : "\(card.spokenName), no points"
        if let multiplier { label += ", times \(multiplier)" }
        return label
    }
}
