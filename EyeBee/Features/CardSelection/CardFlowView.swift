import SwiftUI

/// Live v2 flow host for one `FlowGraph`: depth-navigated 2x2 grid + top back peek +
/// sentence bar. A terminal card speaks immediately (dwell == confirmation) and flashes
/// its sentence on the amber bar for `outputFlashDuration`, then reverts to the breadcrumb.
struct CardFlowView: View {
    let graph: FlowGraph
    let engine: EyeTrackingEngine
    let fixationFilter: FixationFilter
    var configuration: GazeLayout.Configuration = .default
    var isActive: () -> Bool = { true }   // foreground route? gates ticking across transitions
    let onExit: () -> Void                // back at root depth leaves the flow

    @State private var navigator: DepthNavigator
    @State private var ttsService = TTSService()
    @State private var announcement: String?   // terminal sentence flashing on the bar (nil = breadcrumb)
    @State private var flashTask: Task<Void, Never>?

    init(
        graph: FlowGraph,
        engine: EyeTrackingEngine,
        fixationFilter: FixationFilter,
        configuration: GazeLayout.Configuration = .default,
        isActive: @escaping () -> Bool = { true },
        onExit: @escaping () -> Void
    ) {
        self.graph = graph
        self.engine = engine
        self.fixationFilter = fixationFilter
        self.configuration = configuration
        self.isActive = isActive
        self.onExit = onExit
        _navigator = State(initialValue: DepthNavigator(flow: graph, configuration: configuration))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let screen = navigator.current {
                CardGridView(
                    screen: screen,
                    engine: engine,
                    fixationFilter: fixationFilter,
                    configuration: gridConfiguration,
                    isActive: { isActive() && !navigator.isTransitioning },
                    reservesTopPeekSpace: true,
                    backTitle: backTitle,
                    onBack: handleBack,
                    onHome: handleHome,
                    onSelect: handleSelect
                )
                .id(screen.id)
                .transition(slideTransition)
            }

            SentenceBarView(
                outputs: navigator.stack.map(\.stageTitle),
                separator: " › ",
                announcement: announcement
            )
            .frame(height: configuration.sentenceBarHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.background)
    }

    // MARK: - Derived

    /// Parent stage title for the back peek; nil at root (no parent → no peek).
    private var backTitle: String? {
        navigator.previous?.stageTitle
    }

    /// Sentence bar is laid out by this host, so zero it in the grid's own metrics.
    private var gridConfiguration: GazeLayout.Configuration {
        var config = configuration
        config.sentenceBarHeight = 0
        return config
    }

    private var slideTransition: AnyTransition {
        switch navigator.lastDirection {
        case .down:
            return .asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top))
        case .up:
            return .asymmetric(insertion: .move(edge: .top), removal: .move(edge: .bottom))
        }
    }

    // MARK: - Actions

    private func handleSelect(_ card: Card) {
        // Terminal speaks + flashes now (dwell is the confirmation); navigation pushes deeper.
        if card.kind == .terminal {
            announce(card.output ?? card.label)
            return
        }
        clearFlash()
        navigator.select(card)
    }

    /// Speak + flash the terminal output on the amber bar, then auto-revert.
    private func announce(_ text: String) {
        ttsService.speak(text) {}
        InteractionLogger.shared.emit(.finalOutput(text))
        withAnimation { announcement = text }
        scheduleFlashClear()
    }

    private func scheduleFlashClear() {
        flashTask?.cancel()
        flashTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(EyeTrackingConfig().outputFlashDuration))
            guard !Task.isCancelled else { return }
            withAnimation { announcement = nil }
        }
    }

    private func clearFlash() {
        flashTask?.cancel()
        if announcement != nil { withAnimation { announcement = nil } }
    }

    private func handleBack() {
        clearFlash()
        if navigator.canGoBack {
            navigator.goBack()
        } else {
            onExit()
        }
    }

    private func handleHome() {
        clearFlash()
        navigator.goHome()
    }
}
