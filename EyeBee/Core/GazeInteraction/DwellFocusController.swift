import Foundation

/// Independent component that manages Dwell (sustained gaze) state.
/// Supports differential dwell timing, allowing card selection (cardDwell)
/// and back navigation (backDwell) to use different hold durations.
///
/// - Note: FROZEN for future use (roadmap Step 1.5 / v2 dwell engine). The v2 work is
///   paused, so this component is intentionally kept but currently unreferenced by any
///   live code — its former prototype consumer (`GazeGridInteractionController`) was
///   removed. The live v1 path uses `DwellTimer` + `GazeFocusStabilizer` instead.
///   The state machine uses an absolute `CADisplayLink.timestamp` clock. Blink handling
///   is supported via `pause`/`resume`, which fold the eyes-closed interval into
///   `pausedAccumulated` so a blink freezes the grace/dwell clock instead of advancing
///   it (v2 spec §6: "blink 중 dwell pause"). Wire it in when the v2 CardGridView lands.
@Observable
final class DwellFocusController {

    enum DwellState: Equatable {
        case idle
        case focusing(targetId: String)          // grace period in progress
        case dwelling(targetId: String)          // dwell timer in progress
        case completed(targetId: String)         // dwell completed, waiting for action
    }

    // MARK: - Published State

    private(set) var state: DwellState = .idle

    /// Current dwell progress (0.0~1.0). Bound to the UI progress ring.
    private(set) var progress: Double = 0.0

    // MARK: - Configuration

    /// grace period: waiting time after gaze enters a target before dwell counting starts.
    /// Filters out momentary pass-throughs (saccades).
    let gracePeriod: Double  // seconds

    // MARK: - Internal

    private var focusStartTime: Double = 0
    private var dwellStartTime: Double = 0
    private var currentDuration: Double = 0  // dwell duration for the current target

    /// Blink-pause support. While paused, `pauseStartTime` holds the moment the eyes
    /// closed; on resume the closed interval is added to `pausedAccumulated`. Both the
    /// grace check and dwell `elapsed` subtract `pausedAccumulated`, so a blink neither
    /// advances grace nor dwell progress. Reset to 0 whenever a new phase baseline is set.
    private var pauseStartTime: Double?
    private var pausedAccumulated: Double = 0

    init(gracePeriod: Double = 0.25) {
        self.gracePeriod = gracePeriod
    }

    // MARK: - Tick

    /// Called on every tick. Pass the ID of the target currently under gaze and that target's dwell duration.
    /// - Parameters:
    ///   - targetId: ID of the target currently under gaze. nil means gaze is on no target.
    ///   - dwellDuration: Time required to complete dwell for this target (seconds).
    ///     Apply different values, such as the card dwell duration for cards and a longer
    ///     duration for back navigation.
    ///   - timestamp: CADisplayLink.timestamp
    /// - Returns: targetId whose dwell completed. nil if not completed.
    @discardableResult
    func tick(targetId: String?, dwellDuration: Double, timestamp: Double) -> String? {
        guard let targetId else {
            resetToIdle()
            return nil
        }

        switch state {
        case .idle:
            beginFocusing(on: targetId, dwellDuration: dwellDuration, timestamp: timestamp)
            return nil

        case .focusing(let currentTarget):
            if currentTarget != targetId {
                // Moved to another target → reset and start the new target
                beginFocusing(on: targetId, dwellDuration: dwellDuration, timestamp: timestamp)
                return nil
            }
            if timestamp - focusStartTime - pausedAccumulated >= gracePeriod {
                state = .dwelling(targetId: targetId)
                dwellStartTime = timestamp
                currentDuration = dwellDuration
                pausedAccumulated = 0   // fresh baseline for the dwelling phase
            }
            return nil

        case .dwelling(let currentTarget):
            if currentTarget != targetId {
                beginFocusing(on: targetId, dwellDuration: dwellDuration, timestamp: timestamp)
                return nil
            }
            let elapsed = timestamp - dwellStartTime - pausedAccumulated
            progress = min(max(elapsed, 0) / currentDuration, 1.0)
            if elapsed >= currentDuration {
                state = .completed(targetId: targetId)
                return targetId
            }
            return nil

        case .completed:
            // Wait until resetToIdle() is called externally after completion
            return nil
        }
    }

    // MARK: - Blink pause

    /// Freeze the grace/dwell clock while the eyes are closed. Idempotent.
    /// The controller calls this on blink ticks instead of `tick`.
    func pause(timestamp: Double) {
        guard pauseStartTime == nil else { return }
        pauseStartTime = timestamp
    }

    /// Resume after a blink, folding the closed interval into `pausedAccumulated`
    /// so it is excluded from progress. No-op if not currently paused.
    func resume(timestamp: Double) {
        guard let start = pauseStartTime else { return }
        pausedAccumulated += max(timestamp - start, 0)
        pauseStartTime = nil
    }

    func resetToIdle() {
        state = .idle
        progress = 0
        focusStartTime = 0
        dwellStartTime = 0
        pauseStartTime = nil
        pausedAccumulated = 0
    }

    // MARK: - Private

    /// Enter `.focusing` on `targetId` and reset every phase-baseline clock,
    /// including blink-pause accumulation.
    private func beginFocusing(on targetId: String, dwellDuration: Double, timestamp: Double) {
        state = .focusing(targetId: targetId)
        focusStartTime = timestamp
        progress = 0
        currentDuration = dwellDuration
        pausedAccumulated = 0
        pauseStartTime = nil
    }
}
