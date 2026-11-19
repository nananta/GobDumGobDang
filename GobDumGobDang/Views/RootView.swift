import SwiftUI
import GobEngine

/// Switches between the title screen and a match, and remembers the last setup.
struct RootView: View {
    @AppStorage(SettingsKey.opponents) private var opponents = MatchConfig().opponents
    @AppStorage(SettingsKey.difficulty) private var difficulty = MatchConfig().difficulty.rawValue
    @AppStorage(SettingsKey.rounds) private var rounds = MatchConfig().rounds
    @AppStorage(SettingsKey.sound) private var sound = true

    @Environment(\.scenePhase) private var scenePhase
    @State private var game: GameViewModel?
    @State private var lobby: TableLobby?

    private var matchIsOn: Bool { game != nil }

    var body: some View {
        ZStack {
            if let game {
                GameView(model: game, onRematch: rematch, onExit: { self.game = nil })
                    .id(ObjectIdentifier(game))
                    .transition(.opacity)
            } else {
                MenuView(config: config, onPlay: startMatch, onNearby: openNearby, onOnline: openOnline)
                    .transition(.opacity)
            }
        }
        .sheet(item: $lobby) { lobby in
            TableLobbyView(lobby: lobby)
        }
        .animation(.easeInOut(duration: 0.35), value: game.map(ObjectIdentifier.init))
        .onChange(of: matchIsOn) { _, isOn in
            if isOn { Sound.matchStarted() } else { Sound.matchEnded() }
        }
        .onChange(of: sound) { _, isOn in
            Sound.soundSettingChanged(isOn)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Sound.returnedToForeground()
            } else {
                Sound.leftForeground()
            }
        }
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

    private func rematch() {
        if let game, game.isMultiplayer {
            game.nextRound()
        } else {
            startMatch()
        }
    }

    private func openNearby() {
        lobby = TableLobby(kind: .nearby, rounds: config.wrappedValue.rounds) { model in
            lobby = nil
            game = model
        }
    }

    private func openOnline() {
        lobby = TableLobby(kind: .online, rounds: config.wrappedValue.rounds) { model in
            lobby = nil
            game = model
        }
    }
}
