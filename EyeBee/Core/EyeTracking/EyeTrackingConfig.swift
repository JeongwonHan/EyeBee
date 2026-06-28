import Foundation
import CoreGraphics

/// One Euro Filter parameters. `expectedFrequency` must match the
/// `GazeTickCoordinator` target frame rate.
struct GazeFilterConfig {
    let expectedFrequency: Double
    let minCutoff: Double
    let beta: Double
    let dCutoff: Double

    static let `default` = GazeFilterConfig(
        expectedFrequency: 30.0,
        minCutoff: 1.0,
        beta: 0.007,
        dCutoff: 1.0
    )
}

/// Centralized gaze/blink/timing constants (seconds unless noted), tuned on device.
struct EyeTrackingConfig {
    // MARK: - Dwell

    var dwellDuration: TimeInterval = 3                  // card dwell
    var backDwellDuration: TimeInterval = 2              // back / top-peek
    /// Terminal output flash (amber) in the sentence bar. Must stay < dwellDuration so
    /// the flash clears before the next card dwell completes.
    var outputFlashDuration: TimeInterval = 2.5
    var backButtonDwellExtra: TimeInterval = 0.2         // legacy v1 back button; unused in v2

    // MARK: - Blink thresholds

    var blinkThresholdReflexMax: TimeInterval = 0.15     // ≤ this = reflex (ignored)
    var blinkThresholdSleepMin: TimeInterval = 2.0       // ≥ this = sleep blink

    // MARK: - Blink gaze-gating (hysteresis + settle; see BlinkGateState)

    var blinkBlockEnterThreshold: Float = 0.12           // either eye ≥ → suppress projection
    var blinkBlockExitThreshold: Float = 0.08            // both eyes ≤ → eligible to resume
    var blinkSettleDuration: TimeInterval = 0.08         // hold after reopen before resuming

    // MARK: - Auto-repeat (gaze-based navigation)

    var autoRepeatInitialDelay: TimeInterval = 0.9
    var autoRepeatInterval: TimeInterval = 0.6

    // MARK: - Fixation filter

    var ivtThreshold: Float = 30.0                       // °/s saccade detection
    var smoothingFrameCount: Int = 7
    var minFixationFrames: Int = 3                       // ~100ms confirmation

    // MARK: - Gaze focus stability

    var focusSwitchConfirmationDuration: TimeInterval = 0.12
    var focusLossGraceDuration: TimeInterval = 0.25
    var blinkRecoveryGraceDuration: TimeInterval = 0.12
    /// Grace for a transient invalid (non-blink) frame, e.g. top-edge overshoot flicker:
    /// while focused, hold + freeze dwell instead of resetting.
    var invalidPointGraceDuration: TimeInterval = 0.2
    var focusSwitchDistanceMargin: CGFloat = 24
    var gazeHitPaddingX: CGFloat = 24
    var gazeHitPaddingY: CGFloat = 36
    var pauseDwellWhenNotFixating: Bool = true

    // MARK: - Gaze zones (screen split: L 15% / C 70% / R 15%)

    var leftThreshold: Float = 0.15
    var rightThreshold: Float = 0.85

    // MARK: - Visual

    var fixationRadius: CGFloat = 40                     // dead-zone radius (points)
}
