import Foundation
import MultipeerConnectivity
import UIKit

/// A table on the local network. The phone that hosts advertises; the others browse and join.
/// There is no server, just the session between the phones.
@MainActor
final class NearbyLink: NSObject, TableTransport {
    let token = UUID().uuidString
    let name: String
    private(set) var isHost = false

    var onMessage: ((TableMessage) -> Void)?
    var onPlayers: (([String]) -> Void)?
    var onTables: (([String]) -> Void)?

    private let me: MCPeerID
    private let session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var found: [MCPeerID] = []
    private var guests: [TablePerson] = []
    private var handedToMatch = false

    override init() {
        let saved = UserDefaults.standard.string(forKey: SettingsKey.playerName) ?? ""
        name = PlayerName.forNearby(saved: saved, deviceName: UIDevice.current.name)
        me = MCPeerID(displayName: name)
        session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        super.init()
        session.delegate = self
    }

    func host() {
        isHost = true
        let advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: Self.service)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        publishPlayers()
    }

    func browse() {
        isHost = false
        let browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.service)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
    }

    func join(index: Int) {
        guard found.indices.contains(index) else { return }
        browser?.invitePeer(found[index], to: session, withContext: nil, timeout: 20)
    }

    func people() -> [TablePerson] {
        [TablePerson(token: token, name: name)] + guests
    }

    func send(_ message: TableMessage) {
        guard let data = try? JSONEncoder().encode(message), !session.connectedPeers.isEmpty else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
    }

    func close() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session.disconnect()
    }

    /// Stop inviting new players, but keep the phones that are already in.
    func beginMatch() {
        handedToMatch = true
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
    }

    private func publishPlayers() {
        onPlayers?(people().map(\.name))
    }

    private func deliver(_ data: Data) {
        guard let message = try? JSONDecoder().decode(TableMessage.self, from: data) else { return }
        if case .hello(let token, let name) = message {
            if !guests.contains(where: { $0.token == token }) {
                guests.append(TablePerson(token: token, name: name))
                publishPlayers()
            }
            return
        }
        if case .leave(let name) = message, !handedToMatch {
            guests.removeAll { $0.name == name }
            publishPlayers()
            return
        }
        onMessage?(message)
    }

    private static let service = "gobdumdang"
}

extension NearbyLink: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let connected = state == .connected
        let lost = state == .notConnected
        let peerName = peerID.displayName
        Task { @MainActor in
            if connected, !self.isHost {
                self.send(.hello(token: self.token, name: self.name))
                // The session can report connected a moment before the peer list fills in.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !self.handedToMatch else { return }
                    self.send(.hello(token: self.token, name: self.name))
                }
            }
            if lost, self.handedToMatch {
                self.onMessage?(.leave(name: peerName))
            }
            if lost, !self.handedToMatch {
                self.guests.removeAll { $0.name == peerName }
                self.publishPlayers()
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let data = data
        Task { @MainActor in
            self.deliver(data)
        }
    }

    nonisolated func session(
        _ session: MCSession,
        didReceive stream: InputStream,
        withName streamName: String,
        fromPeer peerID: MCPeerID
    ) {}

    nonisolated func session(
        _ session: MCSession,
        didStartReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        with progress: Progress
    ) {}

    nonisolated func session(
        _ session: MCSession,
        didFinishReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        at localURL: URL?,
        withError error: Error?
    ) {}
}

extension NearbyLink: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        let handler = Hop(invitationHandler)
        Task { @MainActor in
            let room = self.session.connectedPeers.count < 3
            handler.value(room, room ? self.session : nil)
        }
    }
}

extension NearbyLink: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let peer = Hop(peerID)
        Task { @MainActor in
            let peer = peer.value
            guard !self.found.contains(peer) else { return }
            self.found.append(peer)
            self.onTables?(self.found.map(\.displayName))
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let peer = Hop(peerID)
        Task { @MainActor in
            let peer = peer.value
            self.found.removeAll { $0 == peer }
            self.onTables?(self.found.map(\.displayName))
        }
    }
}

/// Multipeer types are not Sendable. They are only touched again on the main actor.
private struct Hop<Value>: @unchecked Sendable {
    nonisolated(unsafe) let value: Value
    nonisolated init(_ value: Value) { self.value = value }
}
