import Foundation
import Observation
import LiveKit
import AVFoundation

@Observable
final class CallManager {
    static let shared = CallManager()

    var state: CallState = .idle
    var isMuted = false
    var isSpeakerOn = false
    var isCameraOn = false
    var tiles: [ParticipantTile] = []

    private var room: Room?
    private let livekitUrl: String

    private init() {
        let info = Bundle.main.infoDictionary
        self.livekitUrl = info?["FLUIDIFY_LIVEKIT_URL"] as? String ?? "wss://fludify-25twudi3.livekit.cloud"
    }

    func startCall(to friend: FriendProfile, isVideo: Bool) {
        guard let session = SupabaseClient.shared.session else { return }
        let roomName = "call-\(UUID().uuidString.prefix(8))"
        let info = CallInfo(
            id: UUID().uuidString,
            callerId: session.userId,
            callerUsername: session.username,
            calleeId: friend.id,
            calleeUsername: friend.username,
            roomName: roomName,
            status: "ringing",
            isVideo: isVideo
        )
        state = .outgoing(info)
        connectToLiveKit(info: info, enableVideo: isVideo)
    }

    func acceptIncoming(_ info: CallInfo) {
        state = .connecting(info)
        connectToLiveKit(info: info, enableVideo: info.isVideo)
    }

    func declineIncoming() {
        state = .idle
    }

    func hangUp() {
        Task {
            await room?.disconnect()
            await MainActor.run {
                self.room = nil
                self.tiles = []
                self.isCameraOn = false
                self.isMuted = false
                self.state = .idle
            }
        }
    }

    func toggleMute() {
        isMuted.toggle()
        Task {
            try? await room?.localParticipant.setMicrophone(enabled: !isMuted)
        }
    }

    func toggleSpeaker() {
        isSpeakerOn.toggle()
        let session = AVAudioSession.sharedInstance()
        try? session.overrideOutputAudioPort(isSpeakerOn ? .speaker : .none)
    }

    func toggleCamera() {
        isCameraOn.toggle()
        Task {
            try? await room?.localParticipant.setCamera(enabled: isCameraOn)
        }
    }

    private func connectToLiveKit(info: CallInfo, enableVideo: Bool) {
        Task {
            do {
                let token = try await SupabaseClient.shared.fetchLiveKitToken(roomName: info.roomName)
                let newRoom = Room()
                try await newRoom.connect(url: livekitUrl, token: token)
                try await newRoom.localParticipant.setMicrophone(enabled: true)
                if enableVideo {
                    try await newRoom.localParticipant.setCamera(enabled: true)
                }
                await MainActor.run {
                    self.room = newRoom
                    self.isCameraOn = enableVideo
                    self.state = .active(info)
                    self.tiles = [
                        ParticipantTile(id: "local", name: "Tú", isLocal: true, isMuted: false, hasVideo: enableVideo)
                    ]
                }
            } catch {
                await MainActor.run {
                    self.state = .ended(error.localizedDescription)
                }
            }
        }
    }
}
