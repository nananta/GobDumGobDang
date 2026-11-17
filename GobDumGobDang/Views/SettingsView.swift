import SwiftUI
import GobEngine

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SettingsKey.cardSize) private var cardSize = CardSize.standard
    @AppStorage(SettingsKey.pointBadges) private var showsPoints = true
    @AppStorage(SettingsKey.hints) private var showsHints = true
    @AppStorage(SettingsKey.fastAnimations) private var fastAnimations = false
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.ruleMods) private var ruleMods = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Card size", selection: $cardSize) {
                        ForEach(CardSize.allCases) { size in
                            Text(size.title).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)
                    CardSizePreview(size: cardSize, showsPoints: showsPoints)
                } header: {
                    Text("Card size")
                } footer: {
                    Text("Makes your hand and the cards on the table bigger. When the table fills up, the cards on it shrink to fit.")
                }

                Section {
                    Toggle("Point coins on cards", isOn: $showsPoints)
                    Toggle("Lift cards that can capture", isOn: $showsHints)
                } header: {
                    Text("Help")
                } footer: {
                    Text("Coins show what each scoring card is worth. Lifted cards in your hand can capture something on the table.")
                }

                Section {
                    Toggle("Rule mods", isOn: $ruleMods)
                } header: {
                    Text("Rules")
                } footer: {
                    Text("The ace of clubs scores half the ace of spades, and each deal marks three cards ×2 and three cards ×3. A marked card multiplies the points of its capture. Applies to the next deal.")
                }

                Section("Feel") {
                    Toggle("Faster animations", isOn: $fastAnimations)
                    Toggle("Haptics", isOn: $haptics)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.pondDeep)
            .navigationTitle("Settings")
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
}

/// Three sample cards at the chosen size, in a row tall enough for the largest so the form does not jump.
private struct CardSizePreview: View {
    let size: CardSize
    let showsPoints: Bool

    private static let standardWidth: CGFloat = 54
    private static let samples = [
        Card(rank: 1, suit: .spades),
        Card(rank: 8, suit: .hearts),
        Card(rank: 13, suit: .clubs),
    ]

    var body: some View {
        let width = Self.standardWidth * size.scale
        let tallest = Self.standardWidth * (CardSize.allCases.map(\.scale).max() ?? 1) * Card.aspect
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(Self.samples) { card in
                CardFace(card: card, width: width, showsPoints: showsPoints)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: tallest, alignment: .bottom)
        .padding(.vertical, 6)
        .animation(.snappy(duration: 0.25), value: size)
        .accessibilityHidden(true)
    }
}
