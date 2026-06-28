import SwiftUI

enum DSCard {
    /// Minimum card size: 35mm × 35mm → ~132pt at 163ppi (2° visual angle at 50cm)
    static let minSize: CGFloat = 132
    /// Minimum card gap: 17mm → ~64pt (1° visual angle)
    static let minGap: CGFloat = 64
    /// Maximum cards per page (excluding function cards)
    static let maxCardsPerPage: Int = 4
    /// Corner radius for cards
    static let cornerRadius: CGFloat = 16
    /// Card shadow radius
    static let shadowRadius: CGFloat = 2
    /// Card border width
    static let borderWidth: CGFloat = 2
    /// Focus scale factor
    static let focusScale: CGFloat = 1.05
}
