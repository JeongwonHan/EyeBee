import SwiftUI

enum DSFont {
    static func cardText() -> Font {
        .system(size: 28, weight: .bold)
    }

    static func stepTitle() -> Font {
        .system(size: 28, weight: .bold)
    }

    static func preview() -> Font {
        .system(size: 24, weight: .bold)
    }

    static func caption() -> Font {
        .system(size: 14, weight: .regular)
    }
}
