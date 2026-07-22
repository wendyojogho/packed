import Foundation

enum AskPackedResultTarget: Equatable {
    case item(UUID)
    case category(String)
    case bin(UUID)
}

struct AskPackedResult: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let systemImage: String
    let target: AskPackedResultTarget
    let score: Int
}

enum AskPackedEngine {
    static func results(store: InventoryStore, question: String, includesChecklist: Bool) -> [AskPackedResult] {
        let tokens = askTokens(from: question)
        guard !tokens.isEmpty else { return [] }

        var results: [AskPackedResult] = []
        var resultIDs = Set<String>()
        func append(_ result: AskPackedResult) {
            guard !resultIDs.contains(result.id) else { return }
            resultIDs.insert(result.id)
            results.append(result)
        }

        appendItemResults(store: store, tokens: tokens, includesChecklist: includesChecklist, append: append)
        appendCategoryResults(store: store, tokens: tokens, append: append)
        appendBinResults(store: store, tokens: tokens, append: append)
        if asksAboutRemainingPacking(tokens) {
            appendRemainingResults(store: store, append: append)
        }

        return results
            .sorted {
                if $0.score != $1.score { return $0.score > $1.score }
                return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            .prefix(24)
            .map { $0 }
    }

    private static func appendItemResults(
        store: InventoryStore,
        tokens: [String],
        includesChecklist: Bool,
        append: (AskPackedResult) -> Void
    ) {
        for item in store.items {
            let itemScore = askScore(tokens: tokens, in: [item.text, item.category])
            guard itemScore > 0 else { continue }
            let bins = store.storageBins(containing: item.category)
            let binText = bins.isEmpty ? "No linked bin" : bins.map(\.name).joined(separator: ", ")
            let checkedText = includesChecklist ? " • \(store.checkedQuantity(for: item))/\(item.quantity) checked" : ""
            append(AskPackedResult(
                id: "item-\(item.id.uuidString)",
                title: item.text,
                detail: "\(item.category) • \(binText)\(checkedText)",
                systemImage: "shippingbox",
                target: .item(item.id),
                score: itemScore + 3
            ))
        }
    }

    private static func appendCategoryResults(store: InventoryStore, tokens: [String], append: (AskPackedResult) -> Void) {
        for category in store.categories {
            let categoryItems = store.items(for: category)
            let bins = store.storageBins(containing: category)
            let score = askScore(tokens: tokens, in: [category] + categoryItems.map(\.text) + bins.map(\.name))
            guard score > 0 else { continue }
            let binText = bins.isEmpty ? "No linked bin" : bins.map(\.name).joined(separator: ", ")
            let quantity = categoryItems.reduce(0) { $0 + $1.quantity }
            append(AskPackedResult(
                id: "category-\(category)",
                title: category,
                detail: "\(quantity) items • \(binText)",
                systemImage: "folder",
                target: .category(category),
                score: score + 2
            ))
        }
    }

    private static func appendBinResults(store: InventoryStore, tokens: [String], append: (AskPackedResult) -> Void) {
        for bin in store.storageBins {
            let score = askScore(tokens: tokens, in: [bin.name, bin.location] + bin.categories)
            guard score > 0 else { continue }
            let locationText = bin.location.isEmpty ? "No location" : bin.location
            let contentsText = bin.categories.isEmpty ? "No linked subcategories" : bin.categories.prefix(6).joined(separator: ", ")
            let remainingCount = max(0, bin.categories.count - 6)
            let visibleContentsText = remainingCount > 0 ? "\(contentsText), +\(remainingCount) more" : contentsText
            append(AskPackedResult(
                id: "bin-\(bin.id.uuidString)",
                title: bin.name,
                detail: "\(visibleContentsText) • \(locationText)",
                systemImage: "archivebox",
                target: .bin(bin.id),
                score: score + 2
            ))
        }
    }

    private static func appendRemainingResults(store: InventoryStore, append: (AskPackedResult) -> Void) {
        for item in store.items.filter({ store.checkedQuantity(for: $0) < $0.quantity }).prefix(20) {
            append(AskPackedResult(
                id: "remaining-\(item.id.uuidString)",
                title: item.text,
                detail: "\(item.category) • \(max(0, item.quantity - store.checkedQuantity(for: item))) remaining",
                systemImage: "checklist",
                target: .item(item.id),
                score: 100
            ))
        }
    }

    private static func askTokens(from question: String) -> [String] {
        let stopWords: Set<String> = [
            "a", "an", "and", "are", "bin", "bins", "box", "boxes", "can", "contains", "do", "does", "find", "for", "have", "i", "in",
            "inside", "is", "it", "located", "location", "me", "my", "of", "on", "show", "stored", "the", "there", "to", "what", "where", "which"
        ]
        return question
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 1 && !stopWords.contains($0) }
    }

    private static func askScore(tokens: [String], in texts: [String]) -> Int {
        let searchable = texts.joined(separator: " ").lowercased()
        guard tokens.allSatisfy({ searchable.contains($0) }) else { return 0 }
        return tokens.reduce(0) { score, token in
            score + (searchable.split(separator: " ").contains(where: { $0 == token }) ? 3 : 1)
        }
    }

    private static func asksAboutRemainingPacking(_ tokens: [String]) -> Bool {
        tokens.contains("remaining") || tokens.contains("unpacked") || tokens.contains("missing") || tokens.contains("left") || tokens.contains("packing")
    }
}
