import SwiftUI
import GobEngine

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SettingsKey.cardSize) private var cardSize = CardSize.standard
    @AppStorage(SettingsKey.deckStyle) private var deckStyle = DeckStyle.red
    @AppStorage(SettingsKey.tableColor) private var tableColor = TableColor.pond
    @AppStorage(SettingsKey.pointBadges) private var showsPoints = true
    @AppStorage(SettingsKey.hints) private var showsHints = true
    @AppStorage(SettingsKey.fastAnimations) private var fastAnimations = false
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.sound) private var sound = true
    @AppStorage(SettingsKey.ruleMods) private var ruleMods = true
    @AppStorage(SettingsKey.playerName) private var playerName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $playerName)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .onChange(of: playerName) { _, newValue in
                            let limited = PlayerName.typed(newValue)
                            if limited != newValue { playerName = limited }
                        }
                } header: {
                    Text("Your name")
                } footer: {
                    Text("This is the name other players see. Leave it blank and a nearby table uses the name from this phone, while an online table uses your Game Center name.")
                }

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

                Section {
                    Toggle("Faster animations", isOn: $fastAnimations)
                    Toggle("Haptics", isOn: $haptics)
                    Toggle("Sound", isOn: $sound)
                } header: {
                    Text("Feel")
                } footer: {
                    Text("Sound is quiet music and soft card noises during a match. The phone's silent switch mutes it too.")
                }

                Section {
                    LookPreview(deck: deckStyle, table: tableColor)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Deck · \(deckStyle.title)")
                            .font(.ui(13, weight: .bold))
                            .foregroundStyle(.primary)
                            .accessibilityHidden(true)
                        DeckStylePicker(selection: $deckStyle)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Table · \(tableColor.title)")
                            .font(.ui(13, weight: .bold))
                            .foregroundStyle(.primary)
                            .accessibilityHidden(true)
                        TableColorPicker(selection: $tableColor)
                    }
                } header: {
                    Text("Look")
                } footer: {
                    Text("The deck is the back of the cards. The table is the felt they are dealt onto. Both can be changed during a match.")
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

/// A card back and the ace of spades on the chosen felt, so the two choices can be seen together.
private struct LookPreview: View {
    let deck: DeckStyle
    let table: TableColor

    var body: some View {
        ZStack {
            FeltSwatch(table: table, cornerRadius: 16, endRadius: 160)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.gold.opacity(0.4), lineWidth: 1)
                }
            HStack(spacing: 14) {
                CardBack(width: 52, style: deck)
                CardFace(card: Card(rank: 1, suit: .spades), width: 52)
            }
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 108)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(.snappy(duration: 0.25), value: deck)
        .animation(.snappy(duration: 0.25), value: table)
        .accessibilityHidden(true)
    }
}
