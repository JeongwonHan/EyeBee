import SwiftUI

struct CardFrame: Equatable {
    let id: String
    let frame: CGRect
}

struct CardFramePreferenceKey: PreferenceKey {
    static var defaultValue: [CardFrame] = []
    static func reduce(value: inout [CardFrame], nextValue: () -> [CardFrame]) {
        value.append(contentsOf: nextValue())
    }
}
