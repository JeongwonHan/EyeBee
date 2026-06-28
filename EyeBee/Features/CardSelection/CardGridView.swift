import SwiftUI

/// v2 2x2 grid: the screen's first four cards plus optional top nav peeks, all driven by
/// the single active gaze controller. (>4-card conveyor paging was descoped on device;
/// `ConveyorController` is kept frozen for a future revisit.)
struct CardGridView: View {
    let screen: CardScreen
    let engine: EyeTrackingEngine
    let fixationFilter: FixationFilter
    var configuration: GazeLayout.Configuration = .default
    var isActive: () -> Bool = { true }
    /// Reserve the top peek band even when `backTitle` is nil, so Depth 0 keeps the same
    /// card size/position as deeper screens without rendering a back affordance.
    var reservesTopPeekSpace: Bool = false
    /// Non-nil surfaces a back peek; Depth 2+ also shows a root shortcut.
    var backTitle: String? = nil
    var onBack: () -> Void = {}
    var onHome: () -> Void = {}
    let onSelect: (Card) -> Void

    @Environment(GazeTickCoordinator.self) private var tickCoordinator
    @State private var cardFrames: [CardFrame] = []
    // Zero internal hit padding — gazeTargets() owns the activation core; gutters stay dead.
    @State private var gazeController = GazeCardInteractionController.directBounds()
    @State private var confirmedId: String?

    private let backTargetId = "__peek_back__"
    private let homeTargetId = "__peek_home__"
    private var showsTopPeek: Bool { backTitle != nil }
    private var showsHomePeek: Bool { showsTopPeek && screen.depth >= 2 }
    private var usesTopPeekLayoutSpace: Bool { reservesTopPeekSpace || showsTopPeek }

    private var visibleCards: [Card] {
        Array(screen.cards.prefix(GazeLayout.columnCount * GazeLayout.rowCount))
    }

    var body: some View {
        GeometryReader { proxy in
            let metrics = GazeLayout.metrics(in: proxy.size, configuration: configuration, showsTopPeek: usesTopPeekLayoutSpace)

            ZStack(alignment: .topLeading) {
                if backTitle != nil {
                    TopPeekView(
                        title: "이전으로",
                        accessibilityLabel: "이전으로",
                        isFocused: gazeController.focusedId == backTargetId,
                        progress: gazeController.focusedId == backTargetId ? Double(gazeController.dwellProgress) : 0,
                        onTap: handleBackTap
                    )
                    .frame(width: backPeekFrame(metrics: metrics).width, height: backPeekFrame(metrics: metrics).height)
                    .position(peekCenter(backPeekFrame(metrics: metrics)))

                    if showsHomePeek {
                        TopPeekView(
                            title: "처음으로",
                            systemImage: "house",
                            accessibilityLabel: "처음으로",
                            isFocused: gazeController.focusedId == homeTargetId,
                            progress: gazeController.focusedId == homeTargetId ? Double(gazeController.dwellProgress) : 0,
                            onTap: handleHomeTap
                        )
                        .frame(width: homePeekFrame(metrics: metrics).width, height: homePeekFrame(metrics: metrics).height)
                        .position(peekCenter(homePeekFrame(metrics: metrics)))
                    }
                }

                ForEach(Array(visibleCards.enumerated()), id: \.element.id) { index, card in
                    GazeCardView(
                        card: card.cardItem,
                        state: cardState(for: card.id),
                        onTap: { select(card, position: index) }
                    )
                    .frame(width: metrics.cardSize.width, height: metrics.cardSize.height)
                    .position(cardCenter(at: index, metrics: metrics))
                }
            }
            .frame(
                width: proxy.size.width,
                height: metrics.topPeekHeight + metrics.gridSize.height,
                alignment: .topLeading
            )
            .preference(
                key: CardFramePreferenceKey.self,
                value: gazeFrames(metrics: metrics, globalOrigin: proxy.frame(in: .global).origin)
            )
        }
        .onPreferenceChange(CardFramePreferenceKey.self) { cardFrames = $0 }
        .onAppear {
            fixationFilter.reset()
            gazeController.reset()
            gazeController.configure(
                engine: engine,
                fixationFilter: fixationFilter,
                isActive: isActive,
                targets: gazeTargets,
                onEvent: handleGazeEvent
            )
            tickCoordinator.activate(gazeController)
            InteractionLogger.shared.emit(.screenEnter(screenId: screen.id, depth: screen.depth))
        }
        .onDisappear {
            tickCoordinator.deactivate(gazeController)
        }
    }

    private func cardCenter(at index: Int, metrics: GazeLayout.Metrics) -> CGPoint {
        guard let frame = GazeLayout.cardFrame(at: index, metrics: metrics) else { return .zero }
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private func backPeekFrame(metrics: GazeLayout.Metrics) -> CGRect {
        showsHomePeek ? splitPeekFrame(left: true, metrics: metrics) : GazeLayout.topPeekFrame(metrics: metrics)
    }

    private func homePeekFrame(metrics: GazeLayout.Metrics) -> CGRect {
        splitPeekFrame(left: false, metrics: metrics)
    }

    private func splitPeekFrame(left: Bool, metrics: GazeLayout.Metrics) -> CGRect {
        CGRect(
            x: left ? 0 : metrics.sideBand + metrics.cardSize.width + metrics.horizontalGutter,
            y: 0,
            width: max(0, metrics.cardSize.width + metrics.sideBand),
            height: max(0, metrics.topPeekHeight - GazeLayout.peekInset)
        )
    }

    private func peekCenter(_ frame: CGRect) -> CGPoint {
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private func gazeFrames(metrics: GazeLayout.Metrics, globalOrigin: CGPoint) -> [CardFrame] {
        var frames = visibleCards.enumerated().compactMap { index, card -> CardFrame? in
            guard let localFrame = GazeLayout.cardFrame(at: index, metrics: metrics) else { return nil }
            return CardFrame(id: card.id, frame: localFrame.offsetBy(dx: globalOrigin.x, dy: globalOrigin.y))
        }

        if showsTopPeek {
            let backFrame = backPeekFrame(metrics: metrics)
            frames.append(CardFrame(id: backTargetId, frame: backFrame.offsetBy(dx: globalOrigin.x, dy: globalOrigin.y)))
            if showsHomePeek {
                let homeFrame = homePeekFrame(metrics: metrics)
                frames.append(CardFrame(id: homeTargetId, frame: homeFrame.offsetBy(dx: globalOrigin.x, dy: globalOrigin.y)))
            }
        }
        return frames
    }

    private func gazeTargets() -> [GazeCardTarget] {
        let config = EyeTrackingConfig()
        // Expand cards by the standard hit padding (directBounds treats it as a hard hit).
        var targets = visibleCards.enumerated().compactMap { index, card -> GazeCardTarget? in
            guard let frame = cardFrames.first(where: { $0.id == card.id })?.frame else { return nil }
            let isTopRow = index < GazeLayout.columnCount
            let expanded: CGRect
            if isTopRow && usesTopPeekLayoutSpace {
                // No upward padding for the reserved top row, so the peek band stays
                // exclusive and the peek↔card gap is a dead zone (hit geometry only).
                expanded = CGRect(
                    x: frame.minX - config.gazeHitPaddingX,
                    y: frame.minY,
                    width: frame.width + config.gazeHitPaddingX * 2,
                    height: frame.height + config.gazeHitPaddingY
                )
            } else {
                expanded = frame.insetBy(dx: -config.gazeHitPaddingX, dy: -config.gazeHitPaddingY)
            }
            return GazeCardTarget(
                id: card.id,
                frame: expanded,
                isEnabled: true,
                dwellDuration: config.dwellDuration
            )
        }

        if showsTopPeek, let backFrame = cardFrames.first(where: { $0.id == backTargetId })?.frame {
            // Back peek dwells faster than cards (backDwellDuration) for quicker back-out.
            targets.append(GazeCardTarget(id: backTargetId, frame: backFrame, isEnabled: true, dwellDuration: config.backDwellDuration))
        }
        if showsHomePeek, let homeFrame = cardFrames.first(where: { $0.id == homeTargetId })?.frame {
            targets.append(GazeCardTarget(id: homeTargetId, frame: homeFrame, isEnabled: true, dwellDuration: config.backDwellDuration))
        }
        return targets
    }

    private func cardState(for cardId: String) -> CardState {
        if confirmedId == cardId {
            return .confirmed
        }
        guard gazeController.focusedId == cardId else {
            return .default
        }
        if gazeController.isDwelling {
            return .dwelling(progress: gazeController.dwellProgress)
        }
        return .focused
    }

    private func handleGazeEvent(_ event: GazeCardInteractionEvent?) {
        guard isActive(), let event else { return }
        switch event {
        case .focusChanged:
            return
        case .activated(let id):
            activate(id)
            gazeController.reset()
        }
    }

    private func activate(_ id: String) {
        if id == backTargetId {
            onBack()
            return
        }
        if id == homeTargetId {
            onHome()
            return
        }
        guard let index = visibleCards.firstIndex(where: { $0.id == id }) else { return }
        select(visibleCards[index], position: index)
    }

    private func handleBackTap() {
        guard isActive() else { return }
        gazeController.reset()
        onBack()
    }

    private func handleHomeTap() {
        guard isActive() else { return }
        gazeController.reset()
        onHome()
    }

    private func select(_ card: Card, position: Int) {
        guard isActive() else { return }
        confirmedId = card.id
        HapticService.shared.trigger()
        InteractionLogger.shared.emit(.select(cardId: card.id, position: position))

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard isActive() else { return }
            confirmedId = nil
            onSelect(card)
        }
    }
}
