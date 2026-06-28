import Foundation
import QuartzCore

/// Tracks a gaze dwell: `start()` on focus enter, `tick()` each frame, observe
/// `didComplete` to confirm, `reset()` on focus leave.
@Observable
class DwellTimer {

    private(set) var progress: CGFloat = 0.0   // 0…1; drives the card border fill
    private(set) var isActive: Bool = false
    private(set) var didComplete: Bool = false // true on the tick progress hits 1.0

    private var startTime: TimeInterval?
    private var pauseStartTime: TimeInterval?
    private var accumulatedPauseDuration: TimeInterval = 0

    /// Set per card before `start()`.
    var duration: TimeInterval

    init(duration: TimeInterval = 1.35) {
        self.duration = duration
    }

    // MARK: - Control

    /// No-op if already active.
    func start() {
        guard !isActive else { return }
        isActive = true
        didComplete = false
        startTime = CACurrentMediaTime()
        pauseStartTime = nil
        accumulatedPauseDuration = 0
    }

    /// Call once per display frame.
    func tick() {
        guard isActive, let start = startTime else { return }
        guard pauseStartTime == nil else { return }
        let elapsed = CACurrentMediaTime() - start - accumulatedPauseDuration
        progress = min(CGFloat(elapsed / duration), 1.0)
        if progress >= 1.0 {
            didComplete = true
            isActive = false
        }
    }

    func pause() {
        guard isActive, pauseStartTime == nil else { return }
        pauseStartTime = CACurrentMediaTime()
    }

    func resume() {
        guard let pausedAt = pauseStartTime else { return }
        accumulatedPauseDuration += CACurrentMediaTime() - pausedAt
        pauseStartTime = nil
    }

    func reset() {
        isActive = false
        didComplete = false
        progress = 0.0
        startTime = nil
        pauseStartTime = nil
        accumulatedPauseDuration = 0
    }
}
