import Foundation

enum InteractionLogEvent: Equatable {
    case screenEnter(screenId: String, depth: Int)
    case select(cardId: String, position: Int)
    case back(depth: Int)
    case scroll(fromColumn: Int, toColumn: Int)
    case finalOutput(String)
}

final class InteractionLogger {
    static let shared = InteractionLogger()

    var onEvent: ((InteractionLogEvent) -> Void)?

    func emit(_ event: InteractionLogEvent) {
        onEvent?(event)
        #if DEBUG
        print("[Interaction] \(event)")
        #endif
    }
}
