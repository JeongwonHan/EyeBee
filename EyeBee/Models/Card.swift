import Foundation

/// A selectable card in the v2 depth-navigation graph.
struct Card: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, Hashable {
        case navigation
        case terminal
    }

    let id: String
    let label: String
    let emoji: String?
    let kind: Kind
    let output: String?
    let variants: [String]?
    let destinationScreenId: String?
    /// Terminal that speaks immediately on selection, skipping the final
    /// confirmation screen (e.g. emergency / fast replies). Ignored for navigation.
    let isImmediate: Bool

    init(
        id: String,
        label: String,
        emoji: String? = nil,
        kind: Kind = .terminal,
        output: String? = nil,
        variants: [String]? = nil,
        destinationScreenId: String? = nil,
        isImmediate: Bool = false
    ) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.kind = kind
        self.output = output
        self.variants = variants
        self.destinationScreenId = destinationScreenId
        self.isImmediate = isImmediate
    }

    init(cardItem: CardItem, destinationScreenId: String? = nil) {
        self.init(
            id: cardItem.id,
            label: cardItem.label,
            emoji: cardItem.emoji,
            kind: destinationScreenId == nil ? .terminal : .navigation,
            output: destinationScreenId == nil ? cardItem.output ?? cardItem.label : nil,
            variants: cardItem.variants,
            destinationScreenId: destinationScreenId
        )
    }

    // Tolerant decoding so older payloads without `isImmediate` still decode.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji)
        kind = try c.decode(Kind.self, forKey: .kind)
        output = try c.decodeIfPresent(String.self, forKey: .output)
        variants = try c.decodeIfPresent([String].self, forKey: .variants)
        destinationScreenId = try c.decodeIfPresent(String.self, forKey: .destinationScreenId)
        isImmediate = try c.decodeIfPresent(Bool.self, forKey: .isImmediate) ?? false
    }

    var cardItem: CardItem {
        CardItem(id: id, label: label, emoji: emoji, output: output, variants: variants)
    }
}
