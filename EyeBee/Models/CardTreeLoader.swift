import Foundation

// MARK: - Card Tree JSON types

/// Card content for one step in card_tree.json.
struct StepTreeData: Codable {
    let cards: [CardItem]?                       // static step (FlowDefinition.isStatic)
    let cardsByParent: [String: [CardItem]]?     // dynamic step: cards keyed by parent id
}

/// All steps for a single flow in card_tree.json
struct FlowTreeData: Codable {
    let steps: [StepTreeData]
}

/// The full card_tree.json structure: flowId → FlowTreeData
typealias CardTreeData = [String: FlowTreeData]

// MARK: - Unified word model (word_model.json)

/// One row of the flat unified card model; `FlowGraph.init(unifiedRows:)` groups rows
/// into screens and derives nav links (a nav card's `term` matches its child `stageTitle`).
struct WordModelRow: Codable {
    let depth: Int
    let flowId: String
    let stageTitle: String
    let term: String
    /// "navigate" | "outputImmediate" | "outputConfirm"
    let action: String
    let output: String?
    let variants: [String]?
}

// MARK: - CardTreeLoader

/// Loads flow metadata and card content from JSON bundle resources.
class CardTreeLoader {

    func loadFlows() -> [FlowDefinition] {
        loadJSONResource("flows", fallback: [])
    }

    func loadTree() -> CardTreeData {
        loadJSONResource("card_tree", fallback: [:])
    }

    /// Builds the v2 navigation graphs from the existing JSON resources.
    /// Existing `FlowDefinition` / `CardTreeData` remain the persisted source of truth.
    func loadV2Graphs() -> [FlowGraph] {
        let tree = loadTree()
        return loadFlows().compactMap { definition in
            guard let treeData = tree[definition.id] else { return nil }
            return FlowGraph(definition: definition, treeData: treeData)
        }
    }

    func loadUnifiedGraph() -> FlowGraph? {
        guard let wordRows: [WordModelRow] = loadJSONResource("word_model") else { return nil }
        return FlowGraph(unifiedRows: wordRows)
    }

    private func loadJSONResource<T: Decodable>(_ resourceName: String, fallback: T) -> T {
        loadJSONResource(resourceName) ?? fallback
    }

    private func loadJSONResource<T: Decodable>(_ resourceName: String) -> T? {
        guard let resourceURL = Bundle.main.url(forResource: resourceName, withExtension: "json"),
              let resourcePayload = try? Data(contentsOf: resourceURL),
              let decodedResource = try? JSONDecoder().decode(T.self, from: resourcePayload)
        else {
            print("[CardTreeLoader] Failed to load \(resourceName).json")
            return nil
        }

        return decodedResource
    }
}
