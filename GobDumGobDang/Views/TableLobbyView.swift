import SwiftUI
import UIKit

/// Hosts or joins a table, then hands a started match back to the root view.
@MainActor
@Observable
final class TableLobby: Identifiable {
    enum Kind: String, Identifiable {
        case nearby, online
        var id: String { rawValue }
    }

    enum Phase {
        case choose, hosting, browsing, waiting, online
    }

    let id = UUID()
    let kind: Kind

    private(set) var phase: Phase
    private(set) var status: String
    private(set) var players: [String] = []
    private(set) var tables: [String] = []

    private let rounds: Int
    private let onStart: (GameViewModel) -> Void
    private var nearby: NearbyLink?
    private var online: OnlineLink?
    private var roster: [TablePerson]?
    private var opening: (seed: UInt64, dealer: Int, ruleMods: Bool)?
    private var agreedRounds: Int
    private var handedOff = false

    init(kind: Kind, rounds: Int, onStart: @escaping (GameViewModel) -> Void) {
        self.kind = kind
        self.rounds = rounds
        agreedRounds = rounds
        self.onStart = onStart
        switch kind {
        case .nearby:
            phase = .choose
            status = "Play with people on the same Wi-Fi."
        case .online:
            phase = .online
            status = "Opening Game Center…"
        }
    }

    func host() {
        let link = NearbyLink()
        nearby = link
        phase = .hosting
        status = "Others on this Wi-Fi can join your table."
        link.onPlayers = { [weak self] names in
            self?.players = names
        }
        link.host()
    }

    func browse() {
        let link = NearbyLink()
        nearby = link
        phase = .browsing
        status = "Looking for a table…"
        link.onTables = { [weak self] names in
            self?.tables = names
            self?.status = names.isEmpty ? "Looking for a table…" : "Tap a table to join it."
        }
        link.onMessage = { [weak self] message in
            self?.receive(message)
        }
        link.browse()
    }

    func join(index: Int) {
        nearby?.join(index: index)
        phase = .waiting
        status = "Waiting for the host to deal…"
    }

    func deal() {
        guard let nearby, nearby.people().count >= 2 else { return }
        let people = nearby.people()
        let ruleMods = UserDefaults.standard.object(forKey: SettingsKey.ruleMods) as? Bool ?? true
        let seed = UInt64.random(in: 1...UInt64.max)
        nearby.beginMatch()
        nearby.send(.roster(people: people, rounds: rounds))
        nearby.send(.deal(seed: seed, round: 1, dealer: people.count - 1, ruleMods: ruleMods))
        begin(
            people: people,
            seed: seed,
            dealer: people.count - 1,
            ruleMods: ruleMods,
            rounds: rounds,
            place: .nearby,
            name: nearby.name,
            token: nearby.token,
            transport: nearby
        )
    }

    func authenticate(from root: UIViewController) {
        let link = OnlineLink(rounds: rounds)
        online = link
        link.onStatus = { [weak self] text in
            if text == "Cancelled" {
                self?.status = "Game Center was closed."
            } else {
                self?.status = text
            }
        }
        link.onReady = { [weak self] people, seed, ruleMods, rounds in
            guard let self, let online = self.online else { return }
            self.begin(
                people: people,
                seed: seed,
                dealer: people.count - 1,
                ruleMods: ruleMods,
                rounds: rounds,
                place: .online,
                name: online.name,
                token: online.token,
                transport: online
            )
        }
        link.authenticate(from: root)
    }

    func close() {
        guard !handedOff else { return }
        nearby?.close()
        online?.close()
    }

    private func receive(_ message: TableMessage) {
        switch message {
        case .roster(let people, let rounds):
            roster = people
            agreedRounds = rounds
            players = people.map(\.name)
            phase = .waiting
            status = "Waiting for the host to deal…"
            openIfReady()
        case .deal(let seed, let round, let dealer, let ruleMods) where round == 1:
            opening = (seed, dealer, ruleMods)
            openIfReady()
        case .leave(let name):
            status = "\(name) left the table."
        default:
            break
        }
    }

    private func openIfReady() {
        guard let roster, let opening, let nearby else { return }
        begin(
            people: roster,
            seed: opening.seed,
            dealer: opening.dealer,
            ruleMods: opening.ruleMods,
            rounds: agreedRounds,
            place: .nearby,
            name: nearby.name,
            token: nearby.token,
            transport: nearby
        )
    }

    private func begin(
        people: [TablePerson],
        seed: UInt64,
        dealer: Int,
        ruleMods: Bool,
        rounds: Int,
        place: TablePlace,
        name: String,
        token: String,
        transport: any TableTransport
    ) {
        guard !handedOff, let local = people.firstIndex(where: { $0.token == token }) else { return }
        let config = MatchConfig(opponents: max(people.count - 1, 1), rounds: rounds)
        let model = GameViewModel(
            config: config,
            seats: Seat.people(people.map(\.name), local: local),
            localSeat: local,
            seed: seed,
            dealer: dealer,
            ruleMods: ruleMods,
            place: place,
            publicName: name
        )
        handedOff = true
        model.attach(transport)
        onStart(model)
    }
}

struct TableLobbyView: View {
    @Environment(\.dismiss) private var dismiss
    let lobby: TableLobby
    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @State private var didPresentOnline = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(lobby.status)
                    .font(.ui(15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                content

                Spacer(minLength: 0)
            }
            .padding(22)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PondBackground(scene: .menu) }
            .navigationTitle(lobby.kind == .nearby ? "Nearby" : "Online")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        lobby.close()
                        dismiss()
                    }
                }
            }
        }
        .tint(Theme.gold)
        .background {
            OnlineAnchor { controller in
                guard lobby.kind == .online, !didPresentOnline else { return }
                didPresentOnline = true
                lobby.authenticate(from: controller)
            }
        }
        .onDisappear { lobby.close() }
    }

    @ViewBuilder private var content: some View {
        switch lobby.phase {
        case .choose:
            VStack(spacing: 12) {
                nameField
                Button("Host a table", action: lobby.host)
                    .buttonStyle(GoldButtonStyle())
                Button("Join a table", action: lobby.browse)
                    .buttonStyle(GhostButtonStyle())
            }
        case .hosting:
            playerList
            Button("Start the table") { lobby.deal() }
                .buttonStyle(GoldButtonStyle())
                .disabled(lobby.players.count < 2)
                .opacity(lobby.players.count < 2 ? 0.45 : 1)
        case .browsing:
            if lobby.tables.isEmpty {
                ProgressView().tint(Theme.gold)
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(lobby.tables.enumerated()), id: \.offset) { index, name in
                        Button(name) { lobby.join(index: index) }
                            .buttonStyle(GoldButtonStyle())
                    }
                }
            }
        case .waiting:
            playerList
            ProgressView().tint(Theme.gold)
        case .online:
            ProgressView().tint(Theme.gold)
        }
    }

    private var nameField: some View {
        let shown = PlayerName.forNearby(saved: playerName, deviceName: UIDevice.current.name)
        return VStack(alignment: .leading, spacing: 8) {
            TextField("Your name", text: $playerName)
                .font(.ui(16, weight: .bold))
                .foregroundStyle(.white)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(PanelBackground(cornerRadius: 16))
                .onChange(of: playerName) { _, newValue in
                    let limited = PlayerName.typed(newValue)
                    if limited != newValue { playerName = limited }
                }
            Text("Others at the table see \(shown).")
                .font(.ui(13, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var playerList: some View {
        VStack(spacing: 8) {
            if lobby.players.isEmpty {
                Text("No one else yet")
                    .font(.ui(14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(Array(lobby.players.enumerated()), id: \.offset) { index, name in
                    HStack(spacing: 10) {
                        FrogView(style: frog(index))
                            .frame(width: 28, height: 28)
                        Text(index == 0 ? "\(name) · host" : name)
                            .font(.ui(16, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(PanelBackground(cornerRadius: 16))
                }
            }
        }
    }

    private func frog(_ index: Int) -> FrogStyle {
        let frogs: [FrogStyle] = [.jade, .black, .red, .gold]
        return frogs[index % frogs.count]
    }
}

/// A blank controller the Game Center sheets can be presented from.
private struct OnlineAnchor: UIViewControllerRepresentable {
    var onReady: (UIViewController) -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        DispatchQueue.main.async { onReady(controller) }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
