import Foundation

/// A data-driven graph of v2 card screens.
struct FlowGraph: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let emoji: String?
    let rootScreenId: String
    let screens: [CardScreen]

    enum AdvanceResult: Equatable {
        case navigation(CardScreen)
        case terminal(output: String)
    }

    init(
        id: String,
        title: String,
        emoji: String? = nil,
        rootScreenId: String,
        screens: [CardScreen]
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.rootScreenId = rootScreenId
        self.screens = screens
    }

    init?(definition: FlowDefinition, treeData: FlowTreeData) {
        guard !treeData.steps.isEmpty else { return nil }

        let screens = treeData.steps.enumerated().flatMap { depth, stepData -> [CardScreen] in
            let stageTitle = definition.steps.indices.contains(depth)
                ? definition.steps[depth].title
                : definition.title

            if let cards = stepData.cards {
                return [
                    Self.makeScreen(
                        flowId: definition.id,
                        depth: depth,
                        stageTitle: stageTitle,
                        parentId: nil,
                        cards: cards,
                        steps: treeData.steps
                    )
                ]
            }

            return (stepData.cardsByParent ?? [:]).keys.sorted().compactMap { parentId in
                guard let cards = stepData.cardsByParent?[parentId] else { return nil }
                return Self.makeScreen(
                    flowId: definition.id,
                    depth: depth,
                    stageTitle: stageTitle,
                    parentId: parentId,
                    cards: cards,
                    steps: treeData.steps
                )
            }
        }

        let rootScreenId = Self.screenId(flowId: definition.id, depth: 0, parentId: nil)
        guard screens.contains(where: { $0.id == rootScreenId }) else { return nil }

        self.init(
            id: definition.id,
            title: definition.title,
            emoji: definition.emoji,
            rootScreenId: rootScreenId,
            screens: screens
        )
    }

    /// Builds the single unified graph from the flat word model: depth-0 rows form one
    /// `root` screen, deeper rows group by `flowId` (→ screen id). A `navigate` card links
    /// to the depth+1 screen whose `stageTitle` matches its `term`; a terminal's output is
    /// `output` ?? `variants.first` ?? `term`. All screens carry `flowId == "root"` so
    /// existing validation holds (sub-flow identity lives in `screen.id`).
    init?(unifiedRows rows: [WordModelRow]) {
        guard !rows.isEmpty else { return nil }

        func screenKey(_ row: WordModelRow) -> String { row.depth == 0 ? "root" : row.flowId }
        func stageKey(depth: Int, stage: String) -> String { "\(depth)\u{1}\(stage)" }

        let rowsByScreenKey = Dictionary(grouping: rows, by: screenKey)
        let orderedScreenKeys = rows.reduce(into: [String]()) { keys, row in
            let key = screenKey(row)
            if !keys.contains(key) {
                keys.append(key)
            }
        }

        // (depth, stageTitle) → screenId, for navigation link resolution.
        var screenIdByStage: [String: String] = [:]
        for key in orderedScreenKeys {
            guard let first = rowsByScreenKey[key]?.first else { continue }
            screenIdByStage[stageKey(depth: first.depth, stage: first.stageTitle)] = key
        }

        let screens: [CardScreen] = orderedScreenKeys.compactMap { key in
            guard let rowsForScreen = rowsByScreenKey[key], let first = rowsForScreen.first else { return nil }
            let cards = rowsForScreen.enumerated().map { index, row -> Card in
                let isNavigation = row.action == "navigate"
                let destinationId = isNavigation
                    ? screenIdByStage[stageKey(depth: row.depth + 1, stage: row.term)]
                    : nil
                return Card(
                    id: "\(key)-\(index)",
                    label: row.term,
                    emoji: nil,
                    kind: isNavigation ? .navigation : .terminal,
                    output: isNavigation ? nil : (row.output ?? row.variants?.first ?? row.term),
                    variants: row.variants,
                    destinationScreenId: destinationId,
                    isImmediate: row.action == "outputImmediate"
                )
            }
            return CardScreen(id: key, flowId: "root", depth: first.depth, stageTitle: first.stageTitle, cards: cards)
        }

        guard screens.contains(where: { $0.id == "root" }) else { return nil }

        self.init(
            id: "root",
            title: rowsByScreenKey["root"]?.first?.stageTitle ?? "",
            emoji: nil,
            rootScreenId: "root",
            screens: screens
        )
    }

    var rootScreen: CardScreen? {
        screen(id: rootScreenId)
    }

    func screen(id: String) -> CardScreen? {
        screens.first { $0.id == id }
    }

    func advance(with card: Card) -> AdvanceResult? {
        switch card.kind {
        case .navigation:
            guard let destinationScreenId = card.destinationScreenId,
                  let destination = screen(id: destinationScreenId)
            else { return nil }
            return .navigation(destination)
        case .terminal:
            guard let output = card.output else { return nil }
            return .terminal(output: output)
        }
    }

    /// Structural problems that must be resolved before the graph is presented.
    var validationIssues: [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let screenIds = screens.map(\.id)
        let knownScreenIds = Set(screenIds)

        if !knownScreenIds.contains(rootScreenId) {
            issues.append(.missingRootScreen(rootScreenId))
        }

        for duplicateId in Self.duplicateValues(in: screenIds) {
            issues.append(.duplicateScreenId(duplicateId))
        }

        for screen in screens {
            if screen.flowId != id {
                issues.append(.mismatchedFlowId(screenId: screen.id, flowId: screen.flowId))
            }

            for duplicateId in Self.duplicateValues(in: screen.cards.map(\.id)) {
                issues.append(.duplicateCardId(screenId: screen.id, cardId: duplicateId))
            }

            for card in screen.cards {
                switch card.kind {
                case .navigation:
                    guard let destinationScreenId = card.destinationScreenId,
                          knownScreenIds.contains(destinationScreenId)
                    else {
                        issues.append(.missingDestinationScreen(cardId: card.id))
                        continue
                    }
                case .terminal:
                    if card.output == nil {
                        issues.append(.missingTerminalOutput(cardId: card.id))
                    }
                }
            }
        }

        return issues
    }

    var isValid: Bool {
        validationIssues.isEmpty
    }

    enum ValidationIssue: Equatable {
        case missingRootScreen(String)
        case duplicateScreenId(String)
        case duplicateCardId(screenId: String, cardId: String)
        case mismatchedFlowId(screenId: String, flowId: String)
        case missingDestinationScreen(cardId: String)
        case missingTerminalOutput(cardId: String)
    }

    private static func makeScreen(
        flowId: String,
        depth: Int,
        stageTitle: String,
        parentId: String?,
        cards: [CardItem],
        steps: [StepTreeData]
    ) -> CardScreen {
        let nextDepth = depth + 1
        let nextStep = steps.indices.contains(nextDepth) ? steps[nextDepth] : nil
        let v2Cards = cards.map { cardItem -> Card in
            let destinationId: String?
            if nextStep?.cards != nil {
                destinationId = screenId(flowId: flowId, depth: nextDepth, parentId: nil)
            } else if nextStep?.cardsByParent?[cardItem.id] != nil {
                destinationId = screenId(flowId: flowId, depth: nextDepth, parentId: cardItem.id)
            } else {
                destinationId = nil
            }
            return Card(cardItem: cardItem, destinationScreenId: destinationId)
        }

        return CardScreen(
            id: screenId(flowId: flowId, depth: depth, parentId: parentId),
            flowId: flowId,
            depth: depth,
            stageTitle: stageTitle,
            cards: v2Cards
        )
    }

    private static func screenId(flowId: String, depth: Int, parentId: String?) -> String {
        [flowId, "depth", String(depth), parentId].compactMap { $0 }.joined(separator: "-")
    }

    private static func duplicateValues(in values: [String]) -> [String] {
        var seen = Set<String>()
        var duplicates = Set<String>()

        for value in values where !seen.insert(value).inserted {
            duplicates.insert(value)
        }

        return duplicates.sorted()
    }
}
