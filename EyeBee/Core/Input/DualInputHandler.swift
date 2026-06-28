import Foundation

/// Unifies two input modalities — gaze dwell and touch tap —
/// into a single `onCardConfirmed` callback.
///
/// Touch bypasses Dwell entirely and confirms instantly.
/// Gaze dwell fires after the dwell timer completes.
@Observable
class DualInputHandler {

    enum InputSource {
        case gaze   // Dwell timer completed
        case touch  // Direct tap (instant)
    }

    /// Called when any input modality confirms a card
    var onCardConfirmed: ((CardItem, InputSource) -> Void)?

    // MARK: - Input entry points

    func handleGazeDwellComplete(card: CardItem) {
        onCardConfirmed?(card, .gaze)
    }

    /// Instant confirmation — skips dwell
    func handleTap(card: CardItem) {
        onCardConfirmed?(card, .touch)
    }
}
