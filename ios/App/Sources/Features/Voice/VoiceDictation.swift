import Foundation
import AVFoundation
import Speech

/// Full-screen voice-mode engine states — honest by contract: the UI maps
/// every one of these to a real sentence, so voice mode never performs
/// "Listening…" with the microphone closed.
enum VoiceSessionState {
    case idle
    case listening
    case processing
    case result
    case noSpeech
    case denied
    case unavailable
    case error
}

/**
 * Press-and-hold dictation for the hero orb — live partial transcripts feed
 * the hero line while the finger is down, and the best available text hands
 * off to the chat composer on release. Every failure path (permission denied,
 * no recognizer, engine hiccup) dissolves quietly back to idle: nothing is
 * ever surfaced as an error.
 */
final class VoiceDictation: ObservableObject {

    /// Halo/UI state — true from the moment the hold triggers until handoff.
    @Published private(set) var isListening = false
    /// Live partial transcription while listening.
    @Published private(set) var transcript = ""
    /// Session state for the full-screen voice surface (additive — the
    /// hold-to-talk API above keeps working untouched).
    @Published private(set) var sessionState: VoiceSessionState = .idle
    /// Final text of the last completed session ("" = nothing recognized).
    @Published private(set) var lastResult = ""
    /// Live microphone level 0…1, computed from the real PCM inside the
    /// audio tap — the exact twin of Android's RecognitionListener.onRmsChanged.
    /// The orb reads it as amplitude while the mic is open, so the glow tracks
    /// actual loudness instead of an invented pulse.
    @Published private(set) var level: Float = 0

    /// Fires once per hold with the best available text ("" = nothing said —
    /// the call site quietly ignores that).
    var onFinish: ((String) -> Void)?

    private let audioEngine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var bestText = ""
    private var holdActive = false
    /// Tap-queue smoothing state for [level] — never touched on the main
    /// queue, so no lock is needed (the tap block is the sole writer).
    private var smoothedLevel: Float = 0
    /// Throttle for publishing [level]: the tap fires every ~12 ms at 1024
    /// samples; 20 Hz is plenty for a visual and keeps the UI cheap.
    private var lastLevelPublish = Date.distantPast
    private var starting = false
    private var handedOff = false
    private var sessionGeneration = 0
    private var tapInstalled = false
    /// Session interruption watch (phone call, Siri, alarm mid-hold) — any
    /// interruption closes the capture the same way the background stop does.
    private var interruptionObserver: NSObjectProtocol?

    init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            // Both began and ended land here — the guard makes extras no-ops.
            self?.suspendForBackground()
        }
    }

    deinit {
        if let token = interruptionObserver {
            NotificationCenter.default.removeObserver(token)
        }
    }

    /// Finger went down past the hold threshold.
    func begin() {
        guard !holdActive, !starting, task == nil else { return }
        sessionGeneration += 1
        holdActive = true
        handedOff = false
        bestText = ""
        transcript = ""
        lastResult = ""
        isListening = false
        sessionState = .processing
        smoothedLevel = 0
        lastLevelPublish = .distantPast
        requestPermissionsAndStart(generation: sessionGeneration)
    }

    /// Finger lifted — stop capturing and hand the text over shortly after
    /// (a short grace period lets the final result land for the last words).
    func end() {
        guard holdActive else { return }
        holdActive = false
        if task == nil {
            handedOff = true
            teardownCapture()
            sessionState = .idle
            return
        }
        sessionState = .processing
        isListening = false
        level = 0
        request?.endAudio()
        audioEngine.stop()
        removeInputTap()
        let generation = sessionGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self, self.sessionGeneration == generation else { return }
            self.finishHandoff()
        }
    }

    // MARK: Full-screen voice mode (tap-to-talk sessions)

    /// Open a listen session — identical pipeline to the hold, explicit end.
    func startSession() { begin() }

    /// Close the mic and collect the result into [lastResult].
    func stopSession() { end() }

    /// The capture cannot outlive its context: scene backgrounded (no
    /// background-audio entitlement suspends the process and kills the
    /// engine) or the session interrupted mid-hold. Closes the mic session
    /// and dissolves the halo quietly — nothing stale listens, nothing stale
    /// hands off. Mirrors Android's ON_STOP dictation stop.
    func suspendForBackground() {
        guard holdActive || isListening || task != nil || starting else { return }
        holdActive = false
        handedOff = true // a later end()/final result must not hand off dead audio
        sessionState = .idle
        teardownCapture()
    }

    // MARK: Internals

    private func requestPermissionsAndStart(generation: Int) {
        guard holdActive, sessionGeneration == generation else { return }

        // One prompt at a time; each resolution re-evaluates both states.
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            SFSpeechRecognizer.requestAuthorization { [weak self] _ in
                DispatchQueue.main.async { self?.requestPermissionsAndStart(generation: generation) }
            }
            return
        }
        if AVAudioSession.sharedInstance().recordPermission == .undetermined {
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] _ in
                DispatchQueue.main.async { self?.requestPermissionsAndStart(generation: generation) }
            }
            return
        }

        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              AVAudioSession.sharedInstance().recordPermission == .granted else {
            // Denied — the screen reports it honestly, no dialogs, no error copy.
            holdActive = false
            isListening = false
            sessionState = .denied
            return
        }
        startEngine()
    }

    private func startEngine() {
        guard holdActive, task == nil, !starting else { return }
        starting = true

        let speechRecognizer = SFSpeechRecognizer()
        guard let speechRecognizer, speechRecognizer.isAvailable == true else {
            starting = false
            holdActive = false
            isListening = false
            sessionState = .unavailable
            return
        }
        recognizer = speechRecognizer

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let bufferRequest = SFSpeechAudioBufferRecognitionRequest()
            bufferRequest.shouldReportPartialResults = true
            request = bufferRequest

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                teardownCapture()
                sessionState = .unavailable
                return
            }
            let generation = sessionGeneration
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                guard let self else { return }
                bufferRequest.append(buffer)
                self.publishLevel(from: buffer, generation: generation)
            }
            tapInstalled = true
            audioEngine.prepare()
            try audioEngine.start()

            task = speechRecognizer.recognitionTask(with: bufferRequest) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self, self.sessionGeneration == generation, !self.handedOff else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        if !text.isEmpty {
                            self.bestText = text
                            self.transcript = text
                        }
                        if result.isFinal { self.finishHandoff() }
                    } else if error != nil {
                        // Hiccup mid-hold — keep whatever partials we already
                        // have and drop back honestly.
                        self.handedOff = true
                        self.teardownCapture()
                        self.sessionState = .error
                    }
                }
            }
            starting = false
            isListening = true
            sessionState = .listening
        } catch {
            teardownCapture()
            isListening = false
            sessionState = .error
        }
    }

    private func finishHandoff() {
        guard !handedOff else { return }
        handedOff = true
        let text = bestText
        lastResult = text
        sessionState = text.isEmpty ? .noSpeech : .result
        teardownCapture()
        onFinish?(text)
    }

    /// Real-tap RMS: mean-square over the buffer's float frames, converted to
    /// a dB-like scale and normalized exactly like Android's onRmsChanged
    /// mapping ((rmsdB + 2) / 12 clamped to 0…1), with the same asymmetric
    /// smoothing — rise fast so onset reads, fall slow so the glow glides.
    private func publishLevel(from buffer: AVAudioPCMBuffer, generation: Int) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return }
        var sum: Float = 0
        for i in 0..<frames { sum += channelData[i] * channelData[i] }
        let meanSquare = max(sum / Float(frames), 1e-12)
        // 20·log10 of the RMS — the same dB scale Android's recognizer reports.
        let rmsdB = 10 * log10(meanSquare)
        let raw = min(max((rmsdB + 2) / 12, 0), 1)
        smoothedLevel = raw > smoothedLevel
            ? smoothedLevel + (raw - smoothedLevel) * 0.5
            : smoothedLevel + (raw - smoothedLevel) * 0.12
        let now = Date()
        guard now.timeIntervalSince(lastLevelPublish) > 0.05 else { return }
        lastLevelPublish = now
        let value = smoothedLevel
        DispatchQueue.main.async {
            guard self.sessionGeneration == generation, self.isListening else { return }
            self.level = value
        }
    }

    private func removeInputTap() {
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
    }

    private func teardownCapture() {
        sessionGeneration += 1
        holdActive = false
        starting = false
        let previous = task
        task = nil
        request?.endAudio()
        request = nil
        audioEngine.stop()
        removeInputTap()
        previous?.cancel()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isListening = false
        transcript = ""
        level = 0
    }
}
