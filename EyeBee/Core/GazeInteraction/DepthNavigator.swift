import SwiftUI

/// Owns the depth stack for one `FlowGraph`: down (navigate) / up (back) transitions,
/// accumulated terminal outputs, and the `isTransitioning` gaze-lock that makes the grid
/// ignore ticks mid-slide.
@MainActor
@Observable
final class DepthNavigator {

    enum Direction: Equatable {
        case down   // entering a deeper depth
        case up     // returning to a shallower depth
    }

    enum SelectionOutcome: Equatable {
        case pushed
        case completed(sentence: String)
    }

    // MARK: - State

    private(set) var stack: [CardScreen]
    private(set) var outputs: [String] = []
    private(set) var isTransitioning = false
    private(set) var lastDirection: Direction = .down

    let flow: FlowGraph
    let configuration: GazeLayout.Configuration

    init(flow: FlowGraph, configuration: GazeLayout.Configuration = .default) {
        self.flow = flow
        self.configuration = configuration
        self.stack = flow.rootScreen.map { [$0] } ?? []
    }

    // MARK: - Derived

    var current: CardScreen? { stack.last }

    /// The depth below the current one — surfaced by the top peek for back navigation.
    var previous: CardScreen? {
        guard stack.count >= 2 else { return nil }
        return stack[stack.count - 2]
    }

    var canGoBack: Bool { stack.count > 1 }

    var sentence: String { outputs.joined(separator: " ") }

    // MARK: - Navigation

    /// Handle a card dwell: `navigation` pushes the destination (down slide); `terminal`
    /// accumulates its output and reports completion.
    @discardableResult
    func select(_ card: Card) -> SelectionOutcome? {
        guard !isTransitioning else { return nil }
        guard let result = flow.advance(with: card) else { return nil }

        switch result {
        case .navigation(let destination):
            lastDirection = .down
            beginTransition { self.stack.append(destination) }
            return .pushed

        case .terminal(let output):
            outputs.append(output)
            return .completed(sentence: sentence)
        }
    }

    /// Pop one depth (up slide) and drop the most recent accumulated word.
    func goBack() {
        guard canGoBack, !isTransitioning else { return }
        lastDirection = .up
        InteractionLogger.shared.emit(.back(depth: current?.depth ?? 0))
        beginTransition {
            self.stack.removeLast()
            if !self.outputs.isEmpty {
                self.outputs.removeLast()
            }
        }
    }

    /// Return directly to the root depth and clear accumulated words.
    func goHome() {
        guard canGoBack, !isTransitioning, let root = stack.first else { return }
        lastDirection = .up
        InteractionLogger.shared.emit(.back(depth: current?.depth ?? 0))
        beginTransition {
            self.stack = [root]
            self.outputs.removeAll()
        }
    }

    /// Drop the last output without popping — the final screen returns to the terminal's
    /// own screen, which `goBack()` would wrongly pop a level past.
    func cancelLastOutput() {
        if !outputs.isEmpty { outputs.removeLast() }
    }

    func reset() {
        stack = flow.rootScreen.map { [$0] } ?? []
        outputs = []
        isTransitioning = false
        lastDirection = .down
    }

    // MARK: - Transition

    private func beginTransition(_ change: () -> Void) {
        isTransitioning = true
        withAnimation(.easeInOut(duration: configuration.transitionDuration)) {
            change()
        }
        // Unlock gaze when the slide settles (same duration as the animation).
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(configuration.transitionDuration))
            isTransitioning = false
        }
    }
}
