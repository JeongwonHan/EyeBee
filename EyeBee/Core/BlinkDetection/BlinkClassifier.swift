import Foundation

enum BlinkType {
    case reflex
    case sleepTrigger
    case none
}

@Observable
class BlinkClassifier {

    // MARK: - Output

    private(set) var currentBlinkType: BlinkType = .none

    /// Fired once after both eyes stay closed ≥ `blinkThresholdSleepMin`.
    var onSleepTrigger: (() -> Void)?

    // MARK: - Internal state

    private var eyeClosedStartTime: TimeInterval?
    private let config: EyeTrackingConfig

    // MARK: - Init

    init(config: EyeTrackingConfig = EyeTrackingConfig()) {
        self.config = config
    }

    // MARK: - Update (called every ARKit frame)

    /// Both eyes > 0.5 counts as closed. Only reflex (ignored) and sleep are classified;
    /// everything else resolves to `.none`.
    func update(leftBlink: Float, rightBlink: Float, timestamp: TimeInterval) {
        let isClosed = leftBlink > 0.5 && rightBlink > 0.5

        if isClosed && eyeClosedStartTime == nil {
            eyeClosedStartTime = timestamp
        }

        // On reopen, a short closure is a reflex; anything longer is `.none`.
        if !isClosed, let start = eyeClosedStartTime {
            let duration = timestamp - start
            eyeClosedStartTime = nil
            currentBlinkType = duration < config.blinkThresholdReflexMax ? .reflex : .none
        }

        // Still closed past the sleep threshold — fire once.
        if isClosed, let start = eyeClosedStartTime,
           timestamp - start >= config.blinkThresholdSleepMin {
            currentBlinkType = .sleepTrigger
            onSleepTrigger?()
            eyeClosedStartTime = nil
        }
    }

    func reset() {
        currentBlinkType = .none
        eyeClosedStartTime = nil
    }
}
