import SwiftUI

@Observable
class AppCoordinator {
    var path = NavigationPath()
    var context = SentenceContext()
    var generatedSentence: String = ""
    private var routeStack: [Route] = []
    private(set) var activeRoute: Route?

    let flows: [FlowDefinition]
    let resolver: CardTreeResolver
    let settings: UserSettingsStore
    let v2Graphs: [FlowGraph]

    init(
        flows: [FlowDefinition],
        resolver: CardTreeResolver,
        settings: UserSettingsStore,
        v2Graphs: [FlowGraph] = []
    ) {
        self.flows = flows
        self.resolver = resolver
        self.settings = settings
        self.v2Graphs = v2Graphs
    }

    /// The v2 navigation graph for a flow, when one was built from JSON.
    func graph(for flowId: String) -> FlowGraph? {
        v2Graphs.first { $0.id == flowId }
    }

    // MARK: - Navigation

    /// Push onboarding if first launch; otherwise the app root (unified `CardFlowView`) is shown.
    func start() {
        if !settings.settings.hasCompletedOnboarding {
            push(.onboarding)
        }
    }

    /// Called when onboarding completes — pops back to the app root.
    func completeOnboarding() {
        pop()
    }

    func selectIntent(_ flow: FlowDefinition) {
        context.reset()
        context.flow = flow
        context.path = CardPath(flowId: flow.id)
        // Prefer the v2 depth-navigation flow when a graph exists; otherwise fall
        // back to the v1 step-based card selection.
        if graph(for: flow.id) != nil {
            push(.cardFlowV2(flowId: flow.id))
        } else {
            push(.cardSelection(flowId: flow.id, step: 0))
        }
    }

    func isCardFlowActive(flowId: String) -> Bool {
        activeRoute == .cardFlowV2(flowId: flowId)
    }

    func selectCard(_ card: CardItem) {
        context.selectedCards.append(card)
        context.path = context.path.appending(card.id)

        let isLast = resolver.isLastStep(path: context.path, flows: flows)

        if isLast {
            generatedSentence = context.resolvedSentence
            push(.review)
        } else {
            push(.cardSelection(flowId: context.path.flowId, step: context.path.currentStep))
        }
    }

    var isIntentSelectionActive: Bool {
        activeRoute == nil
    }

    func isCardSelectionActive(flowId: String, step: Int) -> Bool {
        activeRoute == .cardSelection(flowId: flowId, step: step)
    }

    var isReviewActive: Bool {
        activeRoute == .review
    }

    func goBack() {
        pop()
        if !context.selectedCards.isEmpty {
            context.selectedCards.removeLast()
            context.path = context.path.droppingLast()
        }
        if activeRoute == nil {
            context.reset()
            generatedSentence = ""
        }
    }

    /// Reset navigation to the app root (empty path = root shown).
    func returnToStart() {
        resetNavigation()
        context.reset()
        generatedSentence = ""
    }

    private func push(_ route: Route) {
        routeStack.append(route)
        activeRoute = route
        path.append(route)
    }

    private func pop() {
        guard !routeStack.isEmpty else { return }
        routeStack.removeLast()
        if !path.isEmpty {
            path.removeLast()
        }
        activeRoute = routeStack.last
    }

    private func resetNavigation() {
        routeStack = []
        activeRoute = nil
        path = NavigationPath()
    }
}
