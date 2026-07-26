import Foundation
import MultipeerConnectivity
#if os(iOS)
import UIKit
#endif

struct SyncEnvelope: Codable {
    let protocolVersion: Int
    let sourceDeviceID: String
    let sourceName: String
    let revision: Int64
    let deviceStatus: SyncDeviceStatus?
    let archive: Data
    let isMergedArchive: Bool?

    init(
        protocolVersion: Int,
        sourceDeviceID: String,
        sourceName: String,
        revision: Int64,
        deviceStatus: SyncDeviceStatus?,
        archive: Data,
        isMergedArchive: Bool? = nil
    ) {
        self.protocolVersion = protocolVersion
        self.sourceDeviceID = sourceDeviceID
        self.sourceName = sourceName
        self.revision = revision
        self.deviceStatus = deviceStatus
        self.archive = archive
        self.isMergedArchive = isMergedArchive
    }
}

@MainActor
final class LocalNetworkTransferService: NSObject, ObservableObject {
    @Published private(set) var connectedDevices: [String] = []
    @Published private(set) var status = "Non connesso"
    @Published private(set) var receivedEnvelope: SyncEnvelope?
    @Published private(set) var errorMessage: String?

    let deviceID: String
    let deviceName: String
    private let serviceType = "gardenops-sync"
    private let peerID: MCPeerID
    private let session: MCSession
    private let advertiser: MCNearbyServiceAdvertiser
    private let browser: MCNearbyServiceBrowser

    override init() {
        deviceID = SyncDeviceIdentity.id
        deviceName = SyncDeviceIdentity.name
        peerID = MCPeerID(displayName: SyncDeviceIdentity.name)
        session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        advertiser = MCNearbyServiceAdvertiser(
            peer: peerID,
            discoveryInfo: ["deviceID": SyncDeviceIdentity.id],
            serviceType: serviceType
        )
        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        super.init()
        session.delegate = self
        advertiser.delegate = self
        browser.delegate = self
    }

    func start() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
        status = "Cerco GardenOps sulla stessa Wi‑Fi…"
        UserDefaults.standard.set(status, forKey: "gardenops.sync.status")
    }

    func stop() {
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        session.disconnect()
        connectedDevices = []
        status = "Sincronizzazione sospesa"
    }

    func send(_ envelope: SyncEnvelope) {
        guard !session.connectedPeers.isEmpty else {
            status = "Modifiche in attesa: nessun dispositivo collegato"
            UserDefaults.standard.set(status, forKey: "gardenops.sync.status")
            return
        }
        do {
            let data = try JSONEncoder().encode(envelope)
            try session.send(data, toPeers: session.connectedPeers, with: .reliable)
            status = "Sincronizzazione inviata"
            UserDefaults.standard.set(status, forKey: "gardenops.sync.status")
        } catch {
            errorMessage = error.localizedDescription
            status = "Errore di sincronizzazione"
        }
    }

    func consumeReceivedEnvelope() -> SyncEnvelope? {
        defer { receivedEnvelope = nil }
        return receivedEnvelope
    }

    private func refreshConnectedPeers() {
        connectedDevices = session.connectedPeers.map(\.displayName).sorted()
        status = connectedDevices.isEmpty
            ? "Cerco GardenOps sulla stessa Wi‑Fi…"
            : "Connesso: \(connectedDevices.joined(separator: ", "))"
        UserDefaults.standard.set(status, forKey: "gardenops.sync.status")
    }
}

extension LocalNetworkTransferService: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        Task { @MainActor in
            invitationHandler(true, session)
        }
    }

    nonisolated func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didNotStartAdvertisingPeer error: Error
    ) {
        Task { @MainActor in
            errorMessage = error.localizedDescription
            status = "Rete locale non disponibile"
        }
    }
}

extension LocalNetworkTransferService: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        foundPeer peerID: MCPeerID,
        withDiscoveryInfo info: [String: String]?
    ) {
        guard let remoteID = info?["deviceID"], remoteID != deviceID else { return }
        // Only one side initiates, preventing duplicate invitation races.
        guard deviceID < remoteID else { return }
        Task { @MainActor in
            browser.invitePeer(peerID, to: session, withContext: nil, timeout: 20)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    nonisolated func browser(
        _ browser: MCNearbyServiceBrowser,
        didNotStartBrowsingForPeers error: Error
    ) {
        Task { @MainActor in
            errorMessage = error.localizedDescription
            status = "Ricerca dispositivi non disponibile"
        }
    }
}

extension LocalNetworkTransferService: MCSessionDelegate {
    nonisolated func session(
        _ session: MCSession,
        peer peerID: MCPeerID,
        didChange state: MCSessionState
    ) {
        Task { @MainActor in refreshConnectedPeers() }
    }

    nonisolated func session(
        _ session: MCSession,
        didReceive data: Data,
        fromPeer peerID: MCPeerID
    ) {
        do {
            let envelope = try JSONDecoder().decode(SyncEnvelope.self, from: data)
            guard envelope.protocolVersion == 2, envelope.sourceDeviceID != deviceID else { return }
            Task { @MainActor in
                receivedEnvelope = envelope
                status = "Dati ricevuti da \(envelope.sourceName)"
            }
        } catch {
            Task { @MainActor in errorMessage = error.localizedDescription }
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
