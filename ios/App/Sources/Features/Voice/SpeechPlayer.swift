import AVFoundation
import Combine

/// Process-wide read-aloud state shared with Voice Position's distance gate.
final class SpeechPlaybackState: ObservableObject {
    static let shared = SpeechPlaybackState()

    @Published private(set) var isSpeaking = false
    private var activePlayers = Set<UUID>()

    func setSpeaking(_ speaking: Bool, playerID: UUID) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.setSpeaking(speaking, playerID: playerID) }
            return
        }
        if speaking { activePlayers.insert(playerID) }
        else { activePlayers.remove(playerID) }
        isSpeaking = !activePlayers.isEmpty
    }
}

/// Read-aloud for assistant messages — on-device AVSpeechSynthesizer, zero
/// error surface: devices without a voice simply stay silent, never alert.
///
/// Audio session contract (Task 85-e): playback under `.playback` +
/// `.spokenAudio` with `.duckOthers`, so the silent switch never mutes
/// read-aloud and background audio ducks instead of stopping. The session is
/// deactivated on explicit stop or completion of the current utterance.
/// Stale delegate callbacks are ignored. Interruptions stop speaking.
final class SpeechPlayer: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {

    @Published var speakingMessageID: String?

    private let playbackID = UUID()
    private let synthesizer = AVSpeechSynthesizer()
    /// Identity of the current request. A terminal callback from a stopped
    /// utterance must not deactivate a newly acquired microphone session.
    private var activeUtterance: AVSpeechUtterance?
    private var interruptionObserver: NSObjectProtocol?

    override init() {
        super.init()
        synthesizer.delegate = self
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            // Only .began stops speaking — .ended leaves the user in control.
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if typeRaw == AVAudioSession.InterruptionType.began.rawValue {
                self?.stop()
            }
        }
    }

    deinit {
        if let token = interruptionObserver {
            NotificationCenter.default.removeObserver(token)
        }
    }

    /// First tap speaks, second tap on the same bubble stops playback.
    func toggle(messageID: String, text: String) {
        if speakingMessageID == messageID {
            stop()
            return
        }
        stop()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              activateSession() else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: nil) // system default voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        activeUtterance = utterance
        speakingMessageID = messageID
        SpeechPlaybackState.shared.setSpeaking(true, playerID: playbackID)
        synthesizer.speak(utterance)
    }

    func stop() {
        let ownedSession = activeUtterance != nil
        activeUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        speakingMessageID = nil
        SpeechPlaybackState.shared.setSpeaking(false, playerID: playbackID)
        if ownedSession { deactivateSession() }
    }

    // MARK: Audio session

    /// Read-aloud is deliberate speech: .playback ignores the silent switch,
    /// .spokenAudio + .duckOthers pauses/ducks background audio politely.
    private func activateSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
            return true
        } catch {
            return false
        }
    }

    /// Hand the audio focus back once the last utterance ends — the system
    /// notification lets paused apps (music, podcasts) resume.
    private func deactivateSession() {
        guard !SpeechPlaybackState.shared.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: AVSpeechSynthesizerDelegate (callbacks arrive off-main)

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        utteranceEnded(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        utteranceEnded(utterance)
    }

    private func utteranceEnded(_ utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.activeUtterance === utterance else { return }
            self.activeUtterance = nil
            self.speakingMessageID = nil
            SpeechPlaybackState.shared.setSpeaking(false, playerID: self.playbackID)
            self.deactivateSession()
        }
    }
}
