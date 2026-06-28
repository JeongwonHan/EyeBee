import Foundation

// MARK: - DisplayCard

enum FunctionCardType: String {
    case back
    case nextPage
}

/// A card slot: a function card (back/next) or a content card.
enum DisplayCard: Identifiable {
    case functionCard(FunctionCardType)
    case contentCard(CardItem)

    var id: String {
        switch self {
        case .functionCard(.back):    return "__back"
        case .functionCard(.nextPage): return "__next"
        case .contentCard(let item): return item.id
        }
    }

    var label: String {
        switch self {
        case .functionCard(.back):    return "이전"
        case .functionCard(.nextPage): return "다음"
        case .contentCard(let item): return item.label
        }
    }

    var emoji: String? {
        switch self {
        case .functionCard(.back):    return "◀"
        case .functionCard(.nextPage): return "▶"
        case .contentCard(let item): return item.emoji
        }
    }

    /// CardItem for rendering.
    var cardItem: CardItem {
        switch self {
        case .functionCard:
            return CardItem(id: id, label: label, emoji: emoji)
        case .contentCard(let item):
            return item
        }
    }
}

// MARK: - CardTreeResolver

/// Resolves a CardPath to the correct [CardItem] array using card_tree.json data.
class CardTreeResolver {
    private let treeData: CardTreeData

    init(treeData: CardTreeData) {
        self.treeData = treeData
    }

    /// Cards for the current step: static → fixed `cards`; dynamic → children keyed by
    /// `path.selections.last`; invalid flowId/step → `[]`.
    func resolve(path: CardPath, flows: [FlowDefinition]) -> [CardItem] {
        guard let flowTree = treeData[path.flowId] else { return [] }
        let step = path.currentStep
        guard step < flowTree.steps.count else { return [] }
        let stepData = flowTree.steps[step]

        if let parentKey = path.selections.last,
           let children = stepData.cardsByParent?[parentKey] {
            return children
        }
        return stepData.cards ?? []
    }

    /// Returns true when the path has consumed all steps in the flow.
    func isLastStep(path: CardPath, flows: [FlowDefinition]) -> Bool {
        guard let flow = flows.first(where: { $0.id == path.flowId }) else { return true }
        return path.currentStep >= flow.steps.count
    }
}
