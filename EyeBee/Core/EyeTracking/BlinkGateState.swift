import Foundation

/// Tuning for `BlinkGateState`.
struct BlinkGateConfig {
    /// Either eye blendShape ≥ this → enter the blocked (projection-held) phase.
    var enterThreshold: Float
    /// Both eyes must drop to ≤ this before the gate becomes eligible to reopen.
    var exitThreshold: Float
    /// After the eyes reopen, keep holding for this long before resuming
    /// projection — the half-open eye's `lookAtPoint` is still corrupted.
    var settleDuration: TimeInterval
}

extension BlinkGateConfig {
    /// `EyeTrackingConfig` is the single source of truth for these constants.
    init(from config: EyeTrackingConfig) {
        self.init(
            enterThreshold: config.blinkBlockEnterThreshold,
            exitThreshold: config.blinkBlockExitThreshold,
            settleDuration: config.blinkSettleDuration
        )
    }
}

enum BlinkGatePhase: Equatable {
    case open       // projection live
    case blocked    // eyes closing/closed — projection held
    case settling   // eyes reopening — still held until the settle window elapses
}

/// Per-frame state machine deciding whether gaze projection is suppressed (cursor held)
/// during a blink. Hysteresis (enter at `enterThreshold`, leave only once both eyes drop
/// to `exitThreshold`) plus a post-reopen settle hold keep the half-open eye's corrupted
/// `lookAtPoint` from ever surfacing, so the cursor snaps back cleanly.
struct BlinkGateState {
    let config: BlinkGateConfig
    private(set) var phase: BlinkGatePhase = .open
    private var settleDeadline: TimeInterval?

    init(config: BlinkGateConfig) {
        self.config = config
    }

    /// Advances the state machine and returns whether projection should be
    /// SUPPRESSED (gaze held) on this frame.
    mutating func update(leftBlink: Float, rightBlink: Float, timestamp: TimeInterval) -> Bool {
        let maxBlink = max(leftBlink, rightBlink)
        // max ≤ exit ⟺ both eyes ≤ exit.
        let bothEyesOpenEnough = maxBlink <= config.exitThreshold

        switch phase {
        case .open:
            if maxBlink >= config.enterThreshold {
                phase = .blocked
            }
        case .blocked:
            if bothEyesOpenEnough {
                phase = .settling
                settleDeadline = timestamp + config.settleDuration
            }
        case .settling:
            if maxBlink >= config.enterThreshold {
                // Eyes re-closing mid-settle (e.g. a double blink) — block again.
                phase = .blocked
                settleDeadline = nil
            } else if let deadline = settleDeadline, timestamp >= deadline {
                phase = .open
                settleDeadline = nil
            }
        }

        return phase != .open
    }

    mutating func reset() {
        phase = .open
        settleDeadline = nil
    }
}
