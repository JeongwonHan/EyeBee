import Foundation

enum GazeFocusDecision: Equatable {
    case unchanged
    case focus(String)
    case clear
}

final class GazeFocusStabilizer {
    private let switchConfirmationDuration: TimeInterval
    private let focusLossGraceDuration: TimeInterval

    private var candidateCardId: String?
    private var candidateStartTimestamp: TimeInterval?
    private var focusLossStartTimestamp: TimeInterval?

    init(
        switchConfirmationDuration: TimeInterval = 0.12,
        focusLossGraceDuration: TimeInterval = 0.25
    ) {
        self.switchConfirmationDuration = max(0, switchConfirmationDuration)
        self.focusLossGraceDuration = max(0, focusLossGraceDuration)
    }

    func update(
        hitCardId: String?,
        currentFocusedCardId: String?,
        isFixating: Bool,
        timestamp: TimeInterval
    ) -> GazeFocusDecision {
        guard isFixating, let hitCardId else {
            resetCandidate()
            return handleFocusLoss(currentFocusedCardId: currentFocusedCardId, timestamp: timestamp)
        }

        focusLossStartTimestamp = nil

        guard hitCardId != currentFocusedCardId else {
            resetCandidate()
            return .unchanged
        }

        guard currentFocusedCardId != nil else {
            resetCandidate()
            return .focus(hitCardId)
        }

        if candidateCardId == hitCardId, let candidateStartTimestamp {
            if timestamp - candidateStartTimestamp >= switchConfirmationDuration {
                resetCandidate()
                return .focus(hitCardId)
            }
        } else {
            candidateCardId = hitCardId
            candidateStartTimestamp = timestamp
        }

        return .unchanged
    }

    func reset() {
        resetCandidate()
        focusLossStartTimestamp = nil
    }

    private func handleFocusLoss(currentFocusedCardId: String?, timestamp: TimeInterval) -> GazeFocusDecision {
        guard currentFocusedCardId != nil else {
            focusLossStartTimestamp = nil
            return .unchanged
        }

        if let focusLossStartTimestamp {
            if timestamp - focusLossStartTimestamp > focusLossGraceDuration {
                self.focusLossStartTimestamp = nil
                return .clear
            }
        } else {
            focusLossStartTimestamp = timestamp
        }

        return .unchanged
    }

    private func resetCandidate() {
        candidateCardId = nil
        candidateStartTimestamp = nil
    }
}
