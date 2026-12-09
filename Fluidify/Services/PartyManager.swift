import Foundation
import MultipeerConnectivity
import Observation
import UIKit

struct PartySyncMessage: Codable {
    let type: String // "play", "pause", "seek", "queue"
    let track: Track?
    let positionSeconds: Double?
}

@Observable
final class PartyManager: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    static let shared = PartyManager()

    var isHosting = false
    var isJoined = false
    var connectedPeers: [String] = []
    var discoveredHosts: [MCPeerID] = []
    var roomCode: String = ""

    private let serviceType = "fluidify-jam"
    private var myPeerID: MCPeerID
    private var mcSession: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    private override init() {
        self.myPeerID = MCPeerID(displayName: SupabaseClient.shared.session?.username ?? UIDevice.current.name)
        super.init()
    }

    func startHosting() {
        stopAll()
        roomCode = String(Int.random(in: 1000...9999))
        let session = MCSession(peer: myPeerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        mcSession = session

        let adv = MCNearbyServiceAdvertiser(peer: myPeerID, discoveryInfo: ["code": roomCode], serviceType: serviceType)
        adv.delegate = self
        adv.startAdvertisingPeer()
        advertiser = adv
        isHosting = true
    }

    func startBrowsing() {
        stopAll()
        let session = MCSession(peer: myPeerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        mcSession = session

        let br = MCNearbyServiceBrowser(peer: myPeerID, serviceType: serviceType)
        br.delegate = self
        br.startBrowsingForPeers()
        browser = br
    }

    func joinHost(_ peer: MCPeerID) {
        guard let mcSession else { return }
        browser?.invitePeer(peer, to: mcSession, withContext: nil, timeout: 20)
        isJoined = true
    }

    func stopAll() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        mcSession?.disconnect()
        advertiser = nil
        browser = nil
        mcSession = nil
        isHosting = false
        isJoined = false
        connectedPeers = []
        discoveredHosts = []
    }

    func broadcastSync(type: String, track: Track? = nil, position: Double? = nil) {
        guard isHosting, let mcSession, !mcSession.connectedPeers.isEmpty else { return }
        let msg = PartySyncMessage(type: type, track: track, positionSeconds: position)
        if let data = try? JSONEncoder().encode(msg) {
            try? mcSession.send(data, toPeers: mcSession.connectedPeers, with: .reliable)
        }
    }

    // MARK: - MCSessionDelegate
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            self.connectedPeers = session.connectedPeers.map(\.displayName)
            if state == .connected && self.isHosting {
                self.broadcastSync(
                    type: AudioEngine.shared.state.isPlaying ? "play" : "pause",
                    track: AudioEngine.shared.state.currentTrack,
                    position: AudioEngine.shared.state.positionSeconds
                )
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let msg = try? JSONDecoder().decode(PartySyncMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            switch msg.type {
            case "play":
                if let track = msg.track, AudioEngine.shared.state.currentTrack?.id != track.id {
                    AudioEngine.shared.playTrack(track)
                } else {
                    AudioEngine.shared.resume()
                }
                if let pos = msg.positionSeconds {
                    AudioEngine.shared.seek(to: pos)
                }
            case "pause":
                AudioEngine.shared.pause()
            case "seek":
                if let pos = msg.positionSeconds {
                    AudioEngine.shared.seek(to: pos)
                }
            default:
                break
            }
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // MARK: - Advertiser / Browser
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, mcSession)
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            if !self.discoveredHosts.contains(peerID) {
                self.discoveredHosts.append(peerID)
            }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            self.discoveredHosts.removeAll { $0 == peerID }
        }
    }
}
