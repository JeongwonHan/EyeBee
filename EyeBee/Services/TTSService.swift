import AVFoundation

class TTSService: NSObject, AVSpeechSynthesizerDelegate {

    private let synthesizer = AVSpeechSynthesizer()
    private(set) var isSpeaking: Bool = false

    private var didFinish: Bool = false
    private var onComplete: (() -> Void)?
    private var timeoutTask: Task<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Public

    func speak(_ text: String, onComplete: @escaping () -> Void) {
        synthesizer.stopSpeaking(at: .immediate)

        self.didFinish = false
        self.onComplete = onComplete
        self.isSpeaking = true

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ko-KR")
        utterance.rate = 0.45
        utterance.pitchMultiplier = 1.0

        // Timeout fallback: chars * 0.15s + 2s
        let timeoutSeconds = Double(text.count) * 0.15 + 2.0
        timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            self?.finishSpeaking()
        }

        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        finishSpeaking()
    }

    // MARK: - AVSpeechSynthesizerDelegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        finishSpeaking()
    }

    // MARK: - Private

    private func finishSpeaking() {
        guard !didFinish else { return }
        didFinish = true
        timeoutTask?.cancel()
        timeoutTask = nil
        isSpeaking = false
        onComplete?()
        onComplete = nil
    }
}
