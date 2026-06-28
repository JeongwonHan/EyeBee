import Foundation

struct CardItem: Identifiable, Codable, Hashable {
    let id: String
    let label: String
    let emoji: String?
    let output: String?
    let variants: [String]?

    init(id: String, label: String, emoji: String? = nil, output: String? = nil, variants: [String]? = nil) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.output = output
        self.variants = variants
    }
}

extension CardItem {
    static let previewSamples: [CardItem] = [
        CardItem(id: "pain", label: "아파요", emoji: "😣"),
        CardItem(id: "hungry", label: "배고파요", emoji: "🍚"),
        CardItem(id: "thirsty", label: "목 말라요", emoji: "💧"),
        CardItem(id: "hot", label: "더워요", emoji: "🥵"),
    ]
}
