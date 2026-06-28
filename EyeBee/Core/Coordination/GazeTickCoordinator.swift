import UIKit
import QuartzCore

/// Single source for gaze ticks. Only one subscriber receives ticks at a time, which
/// prevents `FixationFilter` pollution when two Views briefly coexist across a transition.
/// Activating a new subscriber replaces the previous one, so `.onAppear`(new) /
/// `.onDisappear`(old) ordering does not matter.
///
///   .onAppear    { tickCoordinator.activate(gazeController) }
///   .onDisappear { tickCoordinator.deactivate(gazeController) }
@MainActor
@Observable
final class GazeTickCoordinator {

    // MARK: - Subscriber Protocol

    /// Conform on the Controller/ViewModel owned by the View, not the View itself.
    protocol Subscriber: AnyObject {
        @MainActor func gazeTick(timestamp: Double)
    }

    // MARK: - State

    private weak var activeSubscriber: Subscriber?
    private var displayLink: CADisplayLink?

    private(set) var isRunning: Bool = false

    /// Must stay outside Observation tracking — at 30fps it would re-evaluate
    /// every environment-injected View 30 times per second.
    @ObservationIgnored
    private(set) var lastTimestamp: Double = 0

    #if DEBUG
    @ObservationIgnored
    private(set) var concurrentTickAttempts: Int = 0
    @ObservationIgnored
    private var isInsideTick = false
    #endif

    // MARK: - Configuration

    /// Match with `ARSession` / `GazeFilterConfig.expectedFrequency`.
    private let targetFrameRate: Int

    init(targetFrameRate: Int = 30) {
        self.targetFrameRate = targetFrameRate
    }

    // MARK: - Subscriber Management

    /// Activates a new subscriber, automatically replacing any previous one.
    func activate(_ subscriber: Subscriber) {
        activeSubscriber = subscriber
        startDisplayLinkIfNeeded()
    }

    /// Deactivates a subscriber. No-op if it is not the current active subscriber
    /// (e.g. the old View's `.onDisappear` fires after a new View already took over).
    func deactivate(_ subscriber: Subscriber) {
        guard activeSubscriber === subscriber else { return }
        activeSubscriber = nil
        stopDisplayLink()
    }

    // MARK: - CADisplayLink Management

    private func startDisplayLinkIfNeeded() {
        guard displayLink == nil else { return }

        let link = CADisplayLink(target: self, selector: #selector(handleTick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: Float(targetFrameRate),
            maximum: Float(targetFrameRate),
            preferred: Float(targetFrameRate)
        )
        link.add(to: .main, forMode: .common)
        displayLink = link
        isRunning = true
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        isRunning = false
    }

    @objc private func handleTick(_ link: CADisplayLink) {
        #if DEBUG
        if isInsideTick { concurrentTickAttempts += 1 }
        assert(!isInsideTick, "Re-entrant tick detected — concurrent tick occurred")
        isInsideTick = true
        defer { isInsideTick = false }
        #endif

        lastTimestamp = link.timestamp
        activeSubscriber?.gazeTick(timestamp: link.timestamp)
    }

    deinit {
        MainActor.assumeIsolated {
            displayLink?.invalidate()
        }
    }
}
