import SwiftUI
import GobEngine

struct RulesView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.ruleMods) private var ruleMods = true

    private let cardWidth: CGFloat = 42

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(intro)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.9))

                    section("Your turn") {
                        step(1, "Play one card from your hand.")
                        step(2, "Flip the top card of the stock.")
                        note("Each of those two cards captures one table card if it can. If it cannot, it stays on the table. A card that can capture must capture.")
                    }

                    section("Capturing") {
                        note("Ace to 9 capture a card that adds up to 10 with them.")
                        HStack(spacing: 18) {
                            pair("7♣", "3♥", caption: "7 + 3")
                            pair("A♦", "9♠", caption: "1 + 9")
                            pair("5♥", "5♠", caption: "5 + 5")
                        }
                        note("10, Jack, Queen and King capture only their own rank.")
                        HStack(spacing: 18) {
                            pair("K♠", "K♦", caption: "King takes King")
                            pair("10♥", "10♣", caption: "10 takes 10")
                        }
                        note("A card takes one card only, even when several match. You choose which.")
                    }

                    section("Scoring") {
                        scoreRow(["A♠"], value: "\(Card.aceOfSpadesPoints)", detail: "Ace of spades")
                        if ruleMods {
                            let aceOfClubs = Card(rank: 1, suit: .clubs).points(ruleMods: true)
                            scoreRow(["A♣"], value: "\(aceOfClubs)", detail: "Ace of clubs, half the ace of spades")
                        }
                        scoreRow(["K♣", "Q♠", "J♣", "10♠"], value: "10", detail: "Black 10, J, Q, K, each")
                        scoreRow(["9♠", "6♣", "2♠"], value: "2 – 9", detail: "Black 2 to 9, face value")
                        if ruleMods {
                            scoreRow(["K♥", "8♦"], value: "0", detail: "Every red card")
                            note("Each deal marks three cards ×2 and three cards ×3. A marked card multiplies every point in that capture, and two marks in one capture multiply together.")
                            HStack(spacing: 18) {
                                marked("9♠", 2, caption: "Doubles the capture")
                                marked("A♠", 3, caption: "Triples the capture")
                            }
                            note("The deck holds \(Card.totalPoints(ruleMods: true)) points before those multipliers. The highest total wins the round, and a match adds the rounds together.")
                        } else {
                            scoreRow(["A♣", "K♥", "8♦"], value: "0", detail: "Ace of clubs and every red card")
                            note("The deck holds \(Card.totalPoints) points. The highest total wins the round, and a match adds the rounds together.")
                        }
                    }

                    section("Good to know") {
                        bullet("24 cards are dealt out between the players, 4 start face up on the table and 24 form the stock: one flip for every card played.")
                        bullet("If three 5s, 10s, Jacks, Queens or Kings lie on the table, the fourth takes all three.")
                        bullet("Nothing is left over. The very last flip always clears the table.")
                    }

                    section("Controls") {
                        bullet("Tap a card to pick it up. Table cards it can capture glow.")
                        bullet("Tap a glowing card, tap your card again, or drag it onto the table to play.")
                        bullet("Tap any player to see what they have captured.")
                    }
                }
                .padding(20)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.pondDeep)
            .navigationTitle("How to play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Theme.gold)
    }

    private var intro: String {
        let base = "Gob Dum Gob Dang (กบดำกบแดง, “Black Frog Red Frog”) is a Thai fishing game. You capture cards from the table."
        if ruleMods {
            return base + " Black cards are worth points, and a few cards carry a multiplier."
        }
        return base + " Only the black ones are worth anything."
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.display(22))
                .foregroundStyle(Theme.gold)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.white.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.ui(14, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .frame(width: 24, height: 24)
                .background(Theme.goldGradient, in: Circle())
            Text(text)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(Theme.gold)
                .frame(width: 6, height: 6)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
            note(text)
        }
    }

    private func pair(_ first: String, _ second: String, caption: String) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: -cardWidth * 0.3) {
                face(first).rotationEffect(.degrees(-6))
                face(second).rotationEffect(.degrees(6))
            }
            Text(caption)
                .font(.ui(12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .accessibilityElement(children: .combine)
    }

    private func scoreRow(_ cards: [String], value: String, detail: String) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: -cardWidth * 0.45) {
                ForEach(cards, id: \.self) { face($0) }
            }
            .frame(width: cardWidth * 2.8, alignment: .leading)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text(value)
                .font(.ui(20, weight: .heavy))
                .foregroundStyle(Theme.gold)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(detail): \(value) points")
    }

    private func marked(_ text: String, _ factor: Int, caption: String) -> some View {
        VStack(spacing: 6) {
            face(text, multiplier: factor)
            Text(caption)
                .font(.ui(12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(caption)")
    }

    private func face(_ text: String, multiplier: Int? = nil) -> some View {
        CardFace(card: Self.card(text), width: cardWidth, showsPoints: false, multiplier: multiplier)
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }

    /// Parses shorthand such as "10♠" for the examples above.
    private static func card(_ text: String) -> Card {
        let suits: [Character: Suit] = ["♠": .spades, "♥": .hearts, "♣": .clubs, "♦": .diamonds]
        let pictures = ["A": 1, "J": 11, "Q": 12, "K": 13]
        let label = String(text.dropLast())
        return Card(
            rank: pictures[label] ?? Int(label) ?? 2,
            suit: text.last.flatMap { suits[$0] } ?? .spades
        )
    }
}
