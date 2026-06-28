import CoreGraphics
import Foundation

struct GazeCardTarget: Equatable {
    let id: String
    let frame: CGRect
    let isEnabled: Bool
    let dwellDuration: TimeInterval
}

enum GazeCardInteractionEvent: Equatable {
    case focusChanged(String?)
    case activated(String)
}

@Observable
final class GazeCardInteractionController {
    private let config: EyeTrackingConfig
    private let hitTester: GazeHitTester
    private let stabilizer: GazeFocusStabilizer
    private let gazePointFilter: GazePointFilter
    private let dwellTimer: DwellTimer

    private(set) var focusedId: String?
    private(set) var dwellProgress: CGFloat = 0
    private(set) var isDwelling = false

    @ObservationIgnored private var wasBlinking = false
    /// Blink-recovery window; defers focus switches while the gaze settles.
    @ObservationIgnored private var blinkRecoveryDeadline: TimeInterval?
    /// Last valid gaze frame, for the transient-invalid grace (top-edge flicker).
    @ObservationIgnored private var lastValidTimestamp: TimeInterval?

    // MARK: - GazeTickCoordinator wiring

    private struct TickContext {
        let engine: EyeTrackingEngine
        let fixationFilter: FixationFilter
        let isActive: () -> Bool
        let targetsProvider: () -> [GazeCardTarget]
        let onEvent: (GazeCardInteractionEvent?) -> Void
    }

    private var tickContext: TickContext?

    /// Call in `.onAppear` before `tickCoordinator.activate(self)`.
    func configure(
        engine: EyeTrackingEngine,
        fixationFilter: FixationFilter,
        isActive: @escaping () -> Bool,
        targets: @escaping () -> [GazeCardTarget],
        onEvent: @escaping (GazeCardInteractionEvent?) -> Void
    ) {
        tickContext = TickContext(
            engine: engine,
            fixationFilter: fixationFilter,
            isActive: isActive,
            targetsProvider: targets,
            onEvent: onEvent
        )
    }

    init(
        config: EyeTrackingConfig = EyeTrackingConfig(),
        hitTester: GazeHitTester = GazeHitTester(),
        stabilizer: GazeFocusStabilizer? = nil,
        gazePointFilter: GazePointFilter = GazePointFilter(),
        dwellTimer: DwellTimer = DwellTimer()
    ) {
        self.config = config
        self.hitTester = hitTester
        self.stabilizer = stabilizer ?? GazeFocusStabilizer(
            switchConfirmationDuration: config.focusSwitchConfirmationDuration,
            focusLossGraceDuration: config.focusLossGraceDuration
        )
        self.gazePointFilter = gazePointFilter
        self.dwellTimer = dwellTimer
        self.hitTester.paddingX = config.gazeHitPaddingX
        self.hitTester.paddingY = config.gazeHitPaddingY
    }

    /// Zero hit padding so v2 gutters stay dead zones; otherwise the v1 pipeline.
    static func directBounds() -> GazeCardInteractionController {
        var config = EyeTrackingConfig()
        config.gazeHitPaddingX = 0
        config.gazeHitPaddingY = 0
        config.focusSwitchDistanceMargin = 0
        return GazeCardInteractionController(config: config)
    }

    func reset() {
        focusedId = nil
        dwellTimer.reset()
        dwellProgress = 0
        isDwelling = false
        stabilizer.reset()
        gazePointFilter.reset()
        wasBlinking = false
        blinkRecoveryDeadline = nil
        lastValidTimestamp = nil
    }

    func focus(_ id: String?, targets: [GazeCardTarget]) -> GazeCardInteractionEvent? {
        guard focusedId != id else { return nil }

        focusedId = id
        dwellTimer.reset()
        syncDwellState()
        stabilizer.reset()

        guard let id,
              let target = targets.first(where: { $0.id == id }),
              target.isEnabled
        else {
            return .focusChanged(id)
        }

        dwellTimer.duration = target.dwellDuration
        dwellTimer.start()
        syncDwellState()
        return .focusChanged(id)
    }

    func tick(
        engine: EyeTrackingEngine,
        fixationFilter: FixationFilter,
        targets: [GazeCardTarget],
        tickTimestamp: TimeInterval
    ) -> GazeCardInteractionEvent? {
        tick(
            gazePoint: engine.gazeScreenPoint,
            timestamp: engine.lastUpdateTimestamp,
            isTracking: engine.isTracking,
            isBlinking: engine.isGazeInputBlockedByBlink,
            isGazePointValid: engine.isGazeScreenPointValid,
            isCalibrated: engine.calibrationManager?.isCalibrated == true,
            fixationFilter: fixationFilter,
            targets: targets,
            tickTimestamp: tickTimestamp
        )
    }

    func tick(
        gazePoint: CGPoint,
        timestamp: TimeInterval,
        isTracking: Bool,
        isBlinking: Bool = false,
        isGazePointValid: Bool = true,
        isCalibrated: Bool,
        fixationFilter: FixationFilter,
        targets: [GazeCardTarget],
        tickTimestamp: TimeInterval? = nil
    ) -> GazeCardInteractionEvent? {
        // Shared clock for focus/blink timing; falls back to the frame time.
        let stabilizerTimestamp = tickTimestamp ?? timestamp

        guard isCalibrated, isTracking else { return resetReportingFocusLoss() }

        if isBlinking {
            wasBlinking = true
            dwellTimer.pause()
            syncDwellState()
            return nil
        }

        if wasBlinking {
            wasBlinking = false
            blinkRecoveryDeadline = stabilizerTimestamp + config.blinkRecoveryGraceDuration
            // Drop pre-blink filter state so the first sample doesn't snap from a stale value.
            gazePointFilter.reset()
        }

        let isRecoveringFromBlink: Bool
        if let deadline = blinkRecoveryDeadline, stabilizerTimestamp < deadline {
            isRecoveringFromBlink = true
        } else {
            isRecoveringFromBlink = false
            blinkRecoveryDeadline = nil
        }

        dwellTimer.resume()

        guard isGazePointValid else {
            // Expected noise (blink recovery / top-edge flicker): hold focus + freeze
            // dwell so one bad frame can't wipe progress.
            let withinEdgeGrace = focusedId != nil
                && (lastValidTimestamp.map { stabilizerTimestamp - $0 <= config.invalidPointGraceDuration } ?? false)
            if isRecoveringFromBlink || withinEdgeGrace {
                dwellTimer.pause()
                syncDwellState()
                return nil
            }
            return resetReportingFocusLoss()
        }
        lastValidTimestamp = stabilizerTimestamp

        let filtered = gazePointFilter.filter(rawPoint: gazePoint, timestamp: stabilizerTimestamp)
        fixationFilter.update(filteredPoint: filtered, timestamp: stabilizerTimestamp)

        guard !targets.isEmpty else { return resetReportingFocusLoss() }

        if let focusedId, !targets.contains(where: { $0.id == focusedId }) {
            return apply(.clear, targets: targets)
        }

        let hitTargets = targets.map { CardHitTarget(identifier: $0.id, frame: $0.frame) }
        let hit = hitTester.hitTest(
            screenPoint: filtered,
            targets: hitTargets,
            currentFocusedIdentifier: focusedId,
            switchDistanceMargin: config.focusSwitchDistanceMargin
        )
        // Defer focus switches during blink recovery; the gaze point is still unstable.
        let decision: GazeFocusDecision = isRecoveringFromBlink
            ? .unchanged
            : stabilizer.update(
                hitCardId: hit?.identifier,
                currentFocusedCardId: focusedId,
                isFixating: fixationFilter.isFixating,
                timestamp: stabilizerTimestamp
            )

        if let event = apply(decision, targets: targets) {
            return event
        }

        guard let focusedTarget = currentFocusedTarget(in: targets),
              focusedTarget.isEnabled
        else {
            dwellTimer.reset()
            syncDwellState()
            return nil
        }

        let isStillOnFocusedTarget = isRecoveringFromBlink || hit?.identifier == focusedTarget.id
        if !fixationFilter.isFixating && config.pauseDwellWhenNotFixating && !isStillOnFocusedTarget {
            syncDwellState()
            return nil
        }

        if !dwellTimer.isActive {
            dwellTimer.duration = focusedTarget.dwellDuration
            dwellTimer.start()
        }

        dwellTimer.tick()
        syncDwellState()

        if dwellTimer.didComplete {
            let activatedId = focusedTarget.id
            dwellTimer.reset()
            syncDwellState()
            return .activated(activatedId)
        }

        return nil
    }

    private func apply(_ decision: GazeFocusDecision, targets: [GazeCardTarget]) -> GazeCardInteractionEvent? {
        switch decision {
        case .unchanged: return nil
        case .focus(let id): return focus(id, targets: targets)
        case .clear: return focus(nil, targets: targets)
        }
    }

    private func resetReportingFocusLoss() -> GazeCardInteractionEvent? {
        let hadFocus = focusedId != nil
        reset()
        return hadFocus ? .focusChanged(nil) : nil
    }

    private func currentFocusedTarget(in targets: [GazeCardTarget]) -> GazeCardTarget? {
        guard let focusedId else { return nil }
        return targets.first { $0.id == focusedId }
    }

    private func syncDwellState() {
        dwellProgress = dwellTimer.progress
        isDwelling = dwellTimer.isActive
    }
}

// MARK: - GazeTickCoordinator.Subscriber

extension GazeCardInteractionController: GazeTickCoordinator.Subscriber {
    func gazeTick(timestamp: Double) {
        guard let context = tickContext, context.isActive() else { return }
        let event = tick(
            engine: context.engine,
            fixationFilter: context.fixationFilter,
            targets: context.targetsProvider(),
            tickTimestamp: timestamp
        )
        context.onEvent(event)
    }
}
