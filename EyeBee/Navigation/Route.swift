import Foundation

enum Route: Hashable {
    case onboarding
    case intentSelection
    case cardSelection(flowId: String, step: Int)
    case cardFlowV2(flowId: String)
    case sentenceCompletion
    case review
}
