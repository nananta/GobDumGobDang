import SwiftUI
import GobEngine

/// Switches between the title screen and a match, and remembers the last setup.
struct RootView: View {
    @AppStorage(SettingsKey.opponents) private var opponents = MatchConfig().opponents
    @AppStorage(SettingsKey.difficulty) private var difficulty = MatchConfig().difficulty.rawValue
    @AppStorage(SettingsKey.rounds) private var rounds = MatchConfig().rounds

    @State private var game: GameViewModel?

    var body: some View {
        ZStack {
            if let game {
                GameView(model: game, onRematch: startMatch, onExit: { self.game = nil })
                    .id(ObjectIdentifier(game))
                    .transition(.opacity)
            } else {
                MenuView(config: config, onPlay: startMatch)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: game.map(ObjectIdentifier.init))
    }

    /// The setup lives in UserDefaults; anything unrecognised falls back to the defaults.
    private var config: Binding<MatchConfig> {
        Binding(
            get: {
                let fallback = MatchConfig()
                return MatchConfig(
                    opponents: MatchConfig.opponentChoices.contains(opponents) ? opponents : fallback.opponents,
                    difficulty: Difficulty(rawValue: difficulty) ?? fallback.difficulty,
                    rounds: MatchConfig.roundChoices.contains(rounds) ? rounds : fallback.rounds
                )
            },
            set: { newValue in
                opponents = newValue.opponents
                difficulty = newValue.difficulty.rawValue
                rounds = newValue.rounds
            }
        )
    }

    private func startMatch() {
        game = GameViewModel(config: config.wrappedValue)
    }
}
