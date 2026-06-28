import Foundation

protocol EyeBeePreviewProvider: AnyObject {
    var previewText: String { get }
}

@Observable
class KeywordPreviewProvider: EyeBeePreviewProvider {
    var selectedKeywords: [String] = []

    var previewText: String {
        selectedKeywords.joined(separator: " > ")
    }

    func addKeyword(_ keyword: String) {
        selectedKeywords.append(keyword)
    }

    func reset() {
        selectedKeywords.removeAll()
    }
}
