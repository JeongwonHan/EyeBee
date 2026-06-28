import SwiftUI

enum DSColor {
    static let background = Color(hex: "FFF8E7")       // Warm ivory (60%)
    static let cardDefault = Color.white                // Default card (30%)
    static let focus = Color(hex: "A5E8BE")             // Mint green focus
    static let focusBorder = Color(hex: "4CAF82")       // Focus ring
    static let dwellProgress = Color(hex: "2E8B57")     // Dwell progress (dark green)
    static let confirmed = Color(hex: "6FCF97")         // Selection confirmed
    static let warning = Color(hex: "FFD237")           // Alerts/guidance (gold)
    static let accent = Color(hex: "FFB74D")            // Brand orange (NOT for card bg)
    static let textPrimary = Color(hex: "222222")       // Body text
    static let textOnFocus = Color(hex: "1A5C3A")       // Text on focus state
    static let textOnConfirmed = Color(hex: "0D3D1F")   // Text on confirmed state
    static let amber = Color(hex: "F59E0B")             // "Back" function card
    static let purple = Color(hex: "8B5CF6")            // "Emoji" function card (future)
}

// MARK: - Color hex initializer

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 6: // RGB
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
