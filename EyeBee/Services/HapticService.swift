import UIKit

class HapticService {

    static let shared = HapticService()

    private init() {}

    func trigger() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
    }
}
