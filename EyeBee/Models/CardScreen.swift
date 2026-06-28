import Foundation

/// One depth level displayed by the v2 2x2 card grid.
struct CardScreen: Identifiable, Codable, Hashable {
    let id: String
    let flowId: String
    let depth: Int
    let stageTitle: String
    let cards: [Card]

    init(id: String, flowId: String, depth: Int, stageTitle: String, cards: [Card]) {
        self.id = id
        self.flowId = flowId
        self.depth = depth
        self.stageTitle = stageTitle
        self.cards = cards
    }
}
