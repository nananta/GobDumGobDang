import SwiftUI
import GobEngine

/// Title screen: the two frogs, the match setup, and the way into a game.
struct MenuView: View {
    @Binding var config: MatchConfig
    let onPlay: () -> Void
    let onNearby: () -> Void
    let onOnline: () -> Void

    @AppStorage(SettingsKey.deckStyle) private var deckStyle = DeckStyle.red
    @AppStorage(SettingsKey.tableColor) private var tableColor = TableColor.pond

    @State private var sheet: MenuSheet?

    private enum MenuSheet: String, Identifiable {
        case rules, settings
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                title
                MenuHero()
                    .frame(height: 160)
                setup
                Button("Deal the cards", action: onPlay)
                    .buttonStyle(GoldButtonStyle())
                HStack(spacing: 12) {
                    Button("Play nearby", action: onNearby)
                        .frame(maxWidth: .infinity)
                    Button("Play online", action: onOnline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GhostButtonStyle())
                look
                HStack(spacing: 12) {
                    Button("How to play") { sheet = .rules }
                    Button("Settings") { sheet = .settings }
                }
                .buttonStyle(GhostButtonStyle())
                record
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .background { PondBackground(scene: .menu) }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .rules: RulesView()
            case .settings: SettingsView()
            }
        }
    }

    private var title: some View {
        VStack(spacing: 4) {
            Text("กบดำ กบแดง")
                .font(.system(size: 46, weight: .heavy))
                .foregroundStyle(Theme.goldGradient)
                .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
            Text("GOB DUM GOB DANG")
                .font(.ui(15, weight: .heavy))
                .tracking(5)
                .foregroundStyle(.white.opacity(0.9))
            Text("Black Frog · Red Frog")
                .font(.display(15, weight: .regular))
                .italic()
                .foregroundStyle(Theme.gold.opacity(0.85))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gob Dum Gob Dang, Black Frog Red Frog")
        .accessibilityAddTraits(.isHeader)
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 16) {
            field("Opponents") {
                ChoiceBar(options: MatchConfig.opponentChoices, selection: $config.opponents) { count, _ in
                    HStack(spacing: -7) {
                        ForEach(Seat.table(opponents: count).dropFirst()) { seat in
                            FrogView(style: seat.frog)
                                .frame(width: 26, height: 26)
                        }
                    }
                    .frame(height: 30)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(count == 1 ? "1 opponent" : "\(count) opponents")
                }
            }

            field("Difficulty") {
                ChoiceBar(options: Difficulty.allCases, selection: $config.difficulty) { level, isSelected in
                    VStack(spacing: 1) {
                        Text(level.title)
                            .font(.ui(14, weight: .bold))
                        Text(level.thaiTitle)
                            .font(.system(size: 11, weight: .medium))
                            .opacity(isSelected ? 0.75 : 0.6)
                    }
                    .frame(height: 38)
                }
                Text(config.difficulty.blurb)
                    .font(.ui(12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .topLeading)
            }

            field("Match length") {
                ChoiceBar(options: MatchConfig.roundChoices, selection: $config.rounds) { rounds, _ in
                    Text(rounds == 1 ? "1 round" : "\(rounds) rounds")
                        .font(.ui(14, weight: .bold))
                        .frame(height: 30)
                }
            }
        }
        .padding(18)
        .background(PanelBackground())
    }

    private var look: some View {
        VStack(alignment: .leading, spacing: 16) {
            field("Deck", value: deckStyle.title) {
                DeckStylePicker(selection: $deckStyle)
            }
            field("Table", value: tableColor.title) {
                TableColorPicker(selection: $tableColor)
            }
        }
        .padding(18)
        .background(PanelBackground())
    }

    private func field(_ label: String, value: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(label.uppercased())
                    .font(.ui(11, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(Theme.gold.opacity(0.9))
                Spacer(minLength: 8)
                if let value {
                    Text(value)
                        .font(.ui(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .accessibilityHidden(true)
                }
            }
            content()
        }
    }

    @ViewBuilder private var record: some View {
        let record = MatchRecord.load(for: config.difficulty)
        if record.played > 0 {
            Text("Against \(config.difficulty.title): won \(record.won) of \(record.played) matches")
                .font(.ui(12, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
        }
    }
}

/// A row of equal-width options with a gold highlight on the chosen one.
private struct ChoiceBar<Value: Hashable, Label: View>: View {
    let options: [Value]
    @Binding var selection: Value
    @ViewBuilder let label: (Value, Bool) -> Label

    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option }
                } label: {
                    label(option, isSelected)
                        .foregroundStyle(isSelected ? Theme.ink : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(Theme.goldGradient)
                                    .matchedGeometryEffect(id: "highlight", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// The black frog and the red frog on their lily pads, eyeing the ace of spades between them.
private struct MenuHero: View {
    @State private var isFloating = false

    var body: some View {
        GeometryReader { proxy in
            let frogSize = min(proxy.size.height * 0.78, proxy.size.width * 0.3)
            let padRadius = frogSize * 0.68
            let leftX = proxy.size.width * 0.2
            let rightX = proxy.size.width * 0.8
            let groundY = proxy.size.height * 0.58

            ZStack {
                Canvas { context, _ in
                    for (x, rotation) in [(leftX, 200.0), (rightX, 320.0)] {
                        // Squash the pad vertically so it reads as lying flat on the water.
                        var layer = context
                        layer.translateBy(x: x, y: groundY + frogSize * 0.26)
                        layer.scaleBy(x: 1, y: 0.42)
                        PondArt.drawPad(in: &layer, center: .zero, radius: padRadius, rotation: .degrees(rotation))
                    }
                }

                Mascot(style: .black, blinkDelay: 2.4)
                    .frame(width: frogSize, height: frogSize)
                    .position(x: leftX, y: groundY - frogSize * 0.12)
                Mascot(style: .red, blinkDelay: 3.3)
                    .frame(width: frogSize, height: frogSize)
                    .position(x: rightX, y: groundY - frogSize * 0.12)

                CardFace(card: Card(rank: 1, suit: .spades), width: proxy.size.height * 0.5)
                    .shadow(color: Theme.gold.opacity(0.55), radius: 16)
                    .rotationEffect(.degrees(isFloating ? 5 : -5))
                    .offset(y: isFloating ? -7 : 5)
                    .position(x: proxy.size.width / 2, y: proxy.size.height * 0.48)
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                    isFloating = true
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A frog that breathes and blinks now and then.
private struct Mascot: View {
    let style: FrogStyle
    let blinkDelay: Double

    @State private var eyesClosed = false
    @State private var isBreathing = false

    var body: some View {
        FrogView(style: style, eyesClosed: eyesClosed)
            .scaleEffect(x: isBreathing ? 1.03 : 1, y: isBreathing ? 0.97 : 1.02, anchor: .bottom)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    isBreathing = true
                }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(blinkDelay))
                    eyesClosed = true
                    try? await Task.sleep(for: .seconds(0.16))
                    eyesClosed = false
                }
            }
    }
}
