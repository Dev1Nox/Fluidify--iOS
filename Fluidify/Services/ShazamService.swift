import Foundation
import AVFoundation
import ShazamKit
import Speech
import Observation

@Observable
final class ShazamService: NSObject, SHSessionDelegate {
    static let shared = ShazamService()

    var isListening = false
    var recognizedTitle: String?
    var recognizedArtist: String?
    var recognizedArtworkUrl: String?
    var errorMessage: String?

    private var shazamSession: SHSession?
    private var audioEngine: AVAudioEngine?

    func startRecognition() {
        stopRecognition()
        recognizedTitle = nil
        recognizedArtist = nil
        recognizedArtworkUrl = nil
        errorMessage = nil

        AVAudioApplication.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard granted else {
                    self?.errorMessage = "Permiso de micrófono denegado."
                    return
                }
                self?.beginShazamTap()
            }
        }
    }

    private func beginShazamTap() {
        let session = SHSession()
        session.delegate = self
        self.shazamSession = session

        let engine = AVAudioEngine()
        self.audioEngine = engine

        do {
            let avSession = AVAudioSession.sharedInstance()
            try avSession.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try avSession.setActive(true)

            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, time in
                self?.shazamSession?.matchStreamingBuffer(buffer, at: time)
            }
            try engine.start()
            isListening = true
        } catch {
            errorMessage = "No se pudo iniciar el micrófono: \(error.localizedDescription)"
            stopRecognition()
        }
    }

    func stopRecognition() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        shazamSession = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }

    func session(_ session: SHSession, didFind match: SHMatch) {
        DispatchQueue.main.async {
            if let item = match.mediaItems.first {
                self.recognizedTitle = item.title
                self.recognizedArtist = item.artist
                self.recognizedArtworkUrl = item.artworkURL?.absoluteString
            }
            self.stopRecognition()
        }
    }

    func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        DispatchQueue.main.async {
            if let error {
                self.errorMessage = error.localizedDescription
            }
        }
    }
}

@Observable
final class VoiceSearchService {
    static let shared = VoiceSearchService()

    var isRecording = false
    var transcript = ""
    var errorMessage: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "es-ES"))
    private var audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func startListening() {
        stopListening()
        transcript = ""
        errorMessage = nil

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    self?.errorMessage = "Permiso de reconocimiento de voz denegado."
                    return
                }
                self?.beginSpeechSession()
            }
        }
    }

    private func beginSpeechSession() {
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        self.request = req

        do {
            let avSession = AVAudioSession.sharedInstance()
            try avSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try avSession.setActive(true)

            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                req.append(buffer)
            }
            audioEngine.prepare()
            try audioEngine.start()
            isRecording = true

            task = recognizer?.recognitionTask(with: req) { [weak self] result, error in
                DispatchQueue.main.async {
                    if let result {
                        self?.transcript = result.bestTranscription.formattedString
                        if result.isFinal {
                            self?.stopListening()
                        }
                    }
                    if let error {
                        self?.errorMessage = error.localizedDescription
                        self?.stopListening()
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            stopListening()
        }
    }

    func stopListening() {
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
    }
}
