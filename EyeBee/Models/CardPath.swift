import Foundation

/// Tracks a user's position within a flow: which flow they are in and
/// which card IDs they have selected at each previous step.
struct CardPath: Hashable {
    let flowId: String
    var selections: [String]

    init(flowId: String, selections: [String] = []) {
        self.flowId = flowId
        self.selections = selections
    }

    /// Equals the number of selections made.
    var currentStep: Int { selections.count }

    func appending(_ cardId: String) -> CardPath {
        CardPath(flowId: flowId, selections: selections + [cardId])
    }

    /// Back navigation: drops the last selection.
    func droppingLast() -> CardPath {
        CardPath(flowId: flowId, selections: Array(selections.dropLast()))
    }
}
