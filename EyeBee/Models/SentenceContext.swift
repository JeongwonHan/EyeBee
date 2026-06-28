import Foundation

struct SentenceContext {
    var flow: FlowDefinition?
    var path: CardPath = CardPath(flowId: "")
    var selectedCards: [CardItem] = []

    /// Flow title + card labels for the preview bar.
    var previewText: String {
        var labels: [String] = []
        if let flow { labels.append(flow.title) }
        labels.append(contentsOf: selectedCards.map(\.label))
        return labels.joined(separator: " > ")
    }

    /// GPT keywords.
    var keywords: [String] {
        selectedCards.map(\.label)
    }

    /// Output for non-AI flows (else nil).
    var instantSentence: String? {
        guard let flow, !flow.requiresAI else { return nil }
        return selectedCards.last?.output ?? selectedCards.last?.label
    }

    /// Resolved sentence when selections need no GPT.
    var resolvedSentence: String {
        selectedCards.last?.output ?? selectedCards.last?.label ?? ""
    }

    mutating func reset() {
        flow = nil
        path = CardPath(flowId: "")
        selectedCards = []
    }
}
