import Foundation
import GameKit
import UIKit

/// A Game Center match. Apple introduces the phones; the cards still move peer to peer.
@MainActor
final class OnlineLink: NSObject, TableTransport {
    let rounds: Int
    var onMessage: ((TableMessage) -> Void)?
    var onStatus: ((String) -> Void)?
    /// people, seed, rule mods, rounds
    var onReady: (([TablePerson], UInt64, Bool, Int) -> Void)?

    private var match: GKMatch?
    private var people: [TablePerson] = []
    private var agreedRounds: Int
    private var gotRoster = false
    private var openingDeal: (seed: UInt64, dealer: Int, ruleMods: Bool)?
    private var started = false
    private let ruleMods: Bool

    var token: String {
        let local = GKLocalPlayer.local
        if !local.teamPlayerID.isEmpty { return local.teamPlayerID }
        return local.gamePlayerID
    }

    var name: String {
        let saved = UserDefaults.standard.string(forKey: SettingsKey.playerName) ?? ""
        return PlayerName.forOnline(saved: saved, gameCenterName: GKLocalPlayer.local.displayName)
    }

    init(rounds: Int) {
        self.rounds = rounds
        agreedRounds = rounds
        ruleMods = UserDefaults.standard.object(forKey: SettingsKey.ruleMods) as? Bool ?? true
        super.init()
    }

    func authenticate(from root: UIViewController) {
        GKLocalPlayer.local.authenticateHandler = { [weak self, weak root] viewController, _ in
            Task { @MainActor in
                guard let self else { return }
                if let viewController {
                    root?.present(viewController, animated: true)
                    return
                }
                guard GKLocalPlayer.local.isAuthenticated else {
                    self.onStatus?("Game Center is unavailable.")
                    return
                }
                self.presentMatchmaker(from: root)
            }
        }
    }

    func send(_ message: TableMessage) {
        guard let match, let data = try? JSONEncoder().encode(message) else { return }
        try? match.sendData(toAllPlayers: data, with: .reliable)
    }

    func close() {
        GKLocalPlayer.local.authenticateHandler = nil
        match?.disconnect()
        match?.delegate = nil
        match = nil
    }

    private func presentMatchmaker(from root: UIViewController?) {
        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 4
        request.defaultNumberOfPlayers = 2
        guard let controller = GKMatchmakerViewController(matchRequest: request) else {
            onStatus?("Game Center could not open a match.")
            return
        }
        controller.matchmakerDelegate = self
        root?.present(controller, animated: true)
    }

    private func begin(_ match: GKMatch) {
        GKLocalPlayer.local.authenticateHandler = nil
        self.match = match
        match.delegate = self
        people = [TablePerson(token: token, name: name)]
        send(.hello(token: token, name: name))
        onStatus?("Waiting for the other players…")
    }

    private func noteHello(token: String, name: String) {
        guard token != self.token, !people.contains(where: { $0.token == token }) else { return }
        people.append(TablePerson(token: token, name: name))
        considerStarting()
    }

    /// The lowest player id deals, so every phone agrees without asking a server.
    private func considerStarting() {
        guard !started, let match else { return }
        guard people.count == match.players.count + 1, match.expectedPlayerCount == 0 else { return }
        let ordered = people.sorted { $0.token < $1.token }
        guard ordered.first?.token == token else { return }
        started = true
        people = ordered
        let seed = UInt64.random(in: 1...UInt64.max)
        let dealer = ordered.count - 1
        send(.roster(people: ordered, rounds: rounds))
        send(.deal(seed: seed, round: 1, dealer: dealer, ruleMods: ruleMods))
        let ready = onReady
        onReady = nil
        ready?(ordered, seed, ruleMods, rounds)
    }

    private func deliver(_ data: Data) {
        guard let message = try? JSONDecoder().decode(TableMessage.self, from: data) else { return }
        switch message {
        case .hello(let token, let name):
            noteHello(token: token, name: name)
        case .roster(let people, let rounds):
            guard !gotRoster else {
                onMessage?(message)
                return
            }
            gotRoster = true
            agreedRounds = rounds
            self.people = people
            openIfReady()
        case .deal(let seed, let round, let dealer, let ruleMods) where round == 1 && onReady != nil:
            openingDeal = (seed, dealer, ruleMods)
            openIfReady()
        default:
            onMessage?(message)
        }
    }

    private func openIfReady() {
        guard gotRoster, let openingDeal, let onReady else { return }
        self.onReady = nil
        started = true
        onReady(people, openingDeal.seed, openingDeal.ruleMods, agreedRounds)
    }
}

extension OnlineLink: GKMatchmakerViewControllerDelegate {
    nonisolated func matchmakerViewControllerWasCancelled(_ viewController: GKMatchmakerViewController) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.onStatus?("Cancelled")
        }
    }

    nonisolated func matchmakerViewController(
        _ viewController: GKMatchmakerViewController,
        didFailWithError error: Error
    ) {
        let text = error.localizedDescription
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.onStatus?(text)
        }
    }

    nonisolated func matchmakerViewController(
        _ viewController: GKMatchmakerViewController,
        didFind match: GKMatch
    ) {
        let match = Hop(match)
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.begin(match.value)
        }
    }
}

extension OnlineLink: GKMatchDelegate {
    nonisolated func match(_ match: GKMatch, didReceive data: Data, fromRemotePlayer player: GKPlayer) {
        let data = data
        Task { @MainActor in
            self.deliver(data)
        }
    }

    nonisolated func match(_ match: GKMatch, player: GKPlayer, didChange state: GKPlayerConnectionState) {
        let display = player.displayName
        let playerToken = player.teamPlayerID.isEmpty ? player.gamePlayerID : player.teamPlayerID
        let disconnected = state == .disconnected
        let connected = state == .connected
        Task { @MainActor in
            if disconnected, self.started {
                let known = self.people.first { $0.token == playerToken }?.name
                let playerName = known ?? (display.isEmpty ? "A player" : display)
                self.onMessage?(.leave(name: playerName))
            } else if connected {
                self.send(.hello(token: self.token, name: self.name))
            }
        }
    }

    nonisolated func match(_ match: GKMatch, didFailWithError error: Error?) {
        Task { @MainActor in
            self.onStatus?("The match was interrupted.")
            self.onMessage?(.leave(name: "Game Center"))
        }
    }
}

/// Game Center types are not Sendable. They are only touched again on the main actor.
private struct Hop<Value>: @unchecked Sendable {
    nonisolated(unsafe) let value: Value
    nonisolated init(_ value: Value) { self.value = value }
}
