import Foundation

/// A speech-intent flow loaded from flows.json.
struct FlowDefinition: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let emoji: String?
    let steps: [StepDefinition]
    let requiresAI: Bool
}

struct StepDefinition: Codable, Hashable {
    let title: String       // shown in the TopBar
    let isStatic: Bool      // true = fixed card list; false = depends on previous selection
}
