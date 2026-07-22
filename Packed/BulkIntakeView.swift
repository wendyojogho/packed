import SwiftUI

private struct BulkIntakeDraft: Identifiable, Equatable {
    let id = UUID()
    var itemText: String
    var category: String
    var createsCategory: Bool
}

struct BulkIntakeView: View {
    @ObservedObject var store: InventoryStore
    let onCancel: () -> Void
    let onDone: () -> Void

    @State private var selectedMainCategory: String
    @State private var rawItems = ""
    @State private var drafts: [BulkIntakeDraft] = []
    @State private var statusText = ""

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)
    private let kraft = Color(red: 0.91, green: 0.86, blue: 0.78)
    private let tape = Color(red: 0.77, green: 0.57, blue: 0.18)

    init(store: InventoryStore, onCancel: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.store = store
        self.onCancel = onCancel
        self.onDone = onDone
        _selectedMainCategory = State(initialValue: store.mainCategoryOptions.first ?? "Other")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: "Bulk Intake", cancel: onCancel)
                mainCategorySection
                itemInputSection
                sortButton
                reviewSection
                statusLabel
            }
            .padding()
            .padding(.horizontal)
        }
        .background(Color.clear)
    }

    private var mainCategorySection: some View {
        fieldSection(title: "MAIN CATEGORY") {
            Menu {
                ForEach(store.mainCategoryOptions, id: \.self) { mainCategory in
                    Button(mainCategory) {
                        selectedMainCategory = mainCategory
                        if !drafts.isEmpty { sortDrafts() }
                    }
                }
            } label: {
                HStack {
                    Text(selectedMainCategory)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(marker)
                }
                .padding(12)
                .background(Color.white.opacity(0.9))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
        }
    }

    private var itemInputSection: some View {
        fieldSection(title: "ITEMS") {
            TextEditor(text: $rawItems)
                .font(.system(size: 15))
                .foregroundColor(ink)
                .frame(minHeight: 150)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(Color.white.opacity(0.9))
                .cornerRadius(8)
            Text("One item per line. Paste a list, then review the suggested subcategories.")
                .font(.system(size: 12))
                .foregroundColor(ink.opacity(0.58))
        }
    }

    private var sortButton: some View {
        Button(action: sortDrafts) {
            Text("Sort Items")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(marker)
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .disabled(parsedItems.isEmpty)
        .opacity(parsedItems.isEmpty ? 0.45 : 1)
    }

    @ViewBuilder
    private var reviewSection: some View {
        if !drafts.isEmpty {
            fieldSection(title: "REVIEW") {
                VStack(spacing: 10) {
                    ForEach($drafts) { $draft in
                        bulkDraftRow($draft)
                    }
                }
            }
            sheetSaveButton(title: "Add All", action: commitDrafts, disabled: drafts.isEmpty)
        }
    }

    @ViewBuilder
    private var statusLabel: some View {
        if !statusText.isEmpty {
            Text(statusText)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(marker)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var parsedItems: [String] {
        rawItems
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var existingSubcategories: [String] {
        store.categories(in: selectedMainCategory)
    }

    private func fieldSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.58))
            content()
        }
        .padding()
        .background(Color.white.opacity(0.72))
        .cornerRadius(8)
    }

    private func bulkDraftRow(_ draft: Binding<BulkIntakeDraft>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(draft.wrappedValue.itemText)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundColor(ink)
            HStack(spacing: 8) {
                TextField("Subcategory", text: draft.category)
                    .font(.system(size: 13.5))
                    .foregroundColor(ink)
                    .tint(marker)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(Color.white.opacity(0.9))
                    .cornerRadius(8)
                    .onChange(of: draft.wrappedValue.category) { _, newValue in
                        draft.wrappedValue.createsCategory = !categoryExists(newValue)
                    }
                subcategoryMenu(for: draft)
            }
            if draft.wrappedValue.createsCategory {
                Label("Creates new subcategory", systemImage: "plus.circle")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(marker.opacity(0.82))
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.82))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(tape.opacity(0.24), lineWidth: 1))
        .cornerRadius(8)
    }

    private func subcategoryMenu(for draft: Binding<BulkIntakeDraft>) -> some View {
        Menu {
            ForEach(existingSubcategories, id: \.self) { category in
                Button(category) {
                    draft.wrappedValue.category = category
                    draft.wrappedValue.createsCategory = false
                }
            }
        } label: {
            Image(systemName: "folder")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(marker)
                .frame(width: 34, height: 34)
                .background(kraft.opacity(0.72))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private func sortDrafts() {
        drafts = parsedItems.map { itemText in
            let category = suggestedCategory(for: itemText)
            return BulkIntakeDraft(itemText: itemText, category: category, createsCategory: !categoryExists(category))
        }
        statusText = drafts.isEmpty ? "" : "Review \(drafts.count) sorted items."
    }

    private func suggestedCategory(for itemText: String) -> String {
        bestExistingSubcategory(for: itemText) ?? BulkIntakeClassifier.fallbackCategory(
            for: itemText,
            mainCategory: selectedMainCategory
        )
    }

    private func bestExistingSubcategory(for itemText: String) -> String? {
        let itemTokens = Set(BulkIntakeClassifier.tokens(in: itemText))
        var bestMatch: (category: String, score: Int)?
        for category in existingSubcategories {
            let categoryTokens = Set(BulkIntakeClassifier.tokens(in: category))
            var score = categoryTokens.intersection(itemTokens).count * 4
            score += store.items(for: category).reduce(0) { partial, item in
                partial + Set(BulkIntakeClassifier.tokens(in: item.text)).intersection(itemTokens).count
            }
            score += BulkIntakeClassifier.existingCategoryBonus(itemTokens: itemTokens, category: category, mainCategory: selectedMainCategory)
            if score > (bestMatch?.score ?? 0) {
                bestMatch = (category, score)
            }
        }
        guard let bestMatch, bestMatch.score > 0 else { return nil }
        return bestMatch.category
    }

    private func categoryExists(_ category: String) -> Bool {
        let trimmed = category.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.categories.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    private func commitDrafts() {
        var addedCount = 0
        for draft in drafts {
            let category = draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !draft.itemText.isEmpty, !category.isEmpty else { continue }
            if !categoryExists(category) {
                store.addCategory(category, mainCategory: selectedMainCategory)
            }
            if store.addItem(from: draft.itemText, category: category, mergeDuplicate: true) {
                addedCount += 1
            }
        }
        statusText = "Added \(addedCount) items."
        onDone()
    }
}

private enum BulkIntakeClassifier {
    private struct Rule {
        let name: String
        let main: Set<String>
        let category: Set<String>
        let items: Set<String>

        init(_ name: String, main: Set<String>, category: Set<String>, items: Set<String>) {
            self.name = name
            self.main = main
            self.category = category
            self.items = items
        }
    }

    private static let descriptorWords: Set<String> = [
        "a", "an", "and", "big", "black", "blue", "clear", "dark", "green", "grey", "gray",
        "large", "light", "little", "metal", "new", "old", "orange", "pink", "plastic",
        "purple", "red", "small", "white", "wood", "wooden", "yellow"
    ]

    private static let rules: [Rule] = [
        Rule("Pots and Pans", main: ["kitchen"], category: ["pot", "pan", "cookware"], items: ["pot", "pots", "pan", "pans", "skillet", "skillets", "saucepan", "saucepans", "wok", "woks"]),
        Rule("Cutlery", main: ["kitchen"], category: ["cutlery", "silverware"], items: ["spoon", "spoons", "fork", "forks", "knife", "knives", "cutlery", "silverware", "chopstick", "chopsticks"]),
        Rule("Kitchen Utensils", main: ["kitchen"], category: ["utensil", "utensils", "tool", "tools"], items: ["spatula", "spatulas", "ladle", "ladles", "tongs", "whisk", "whisks", "peeler", "peelers", "chopper", "choppers", "masher", "utensil", "utensils"]),
        Rule("Bowls", main: ["kitchen"], category: ["bowl", "bowls"], items: ["bowl", "bowls", "mixing"]),
        Rule("Plates and Dishes", main: ["kitchen"], category: ["plate", "plates", "dish", "dishes"], items: ["plate", "plates", "dish", "dishes", "saucer", "saucers"]),
        Rule("Cups and Glasses", main: ["kitchen"], category: ["cup", "cups", "glass", "glasses"], items: ["cup", "cups", "mug", "mugs", "glass", "glasses", "tumbler", "tumblers"]),
        Rule("Measuring Tools", main: ["kitchen"], category: ["measuring", "tools"], items: ["measuring", "measure", "measurer", "measurers", "scale", "scales"]),
        Rule("Baking Supplies", main: ["kitchen"], category: ["baking", "supplies"], items: ["baking", "bake", "cookie", "muffin", "sheet", "sheets", "tray", "trays"]),
        Rule("Kitchen Appliances", main: ["kitchen"], category: ["appliance", "appliances"], items: ["blender", "toaster", "mixer", "processor", "kettle", "appliance", "appliances"]),
        Rule("Food Storage", main: ["kitchen"], category: ["storage", "containers"], items: ["container", "containers", "lid", "lids", "tupperware", "jar", "jars"]),
        Rule("Cleaning Supplies", main: ["kitchen", "cleaning", "bathroom"], category: ["cleaning", "supplies"], items: ["cleaner", "cleaners", "sponge", "sponges", "brush", "brushes", "soap", "detergent", "wipes"]),
        Rule("Tops", main: ["clothing", "clothes"], category: ["top", "tops", "shirt", "shirts"], items: ["shirt", "shirts", "top", "tops", "blouse", "blouses", "tee", "tees", "sweater", "sweaters", "hoodie", "hoodies"]),
        Rule("Bottoms", main: ["clothing", "clothes"], category: ["bottom", "bottoms", "pants"], items: ["pants", "jeans", "shorts", "skirt", "skirts", "leggings", "trousers"]),
        Rule("Outerwear", main: ["clothing", "clothes"], category: ["outerwear", "jacket", "coat"], items: ["jacket", "jackets", "coat", "coats", "vest", "vests", "parka", "parkas"]),
        Rule("Shoes", main: ["clothing", "clothes"], category: ["shoe", "shoes"], items: ["shoe", "shoes", "sneaker", "sneakers", "boot", "boots", "sandal", "sandals", "heel", "heels"]),
        Rule("Accessories", main: ["clothing", "clothes"], category: ["accessory", "accessories"], items: ["hat", "hats", "scarf", "scarves", "belt", "belts", "glove", "gloves", "tie", "ties"]),
        Rule("Chargers and Cables", main: ["tech", "electronics"], category: ["charger", "chargers", "cable", "cables"], items: ["charger", "chargers", "cable", "cables", "cord", "cords", "adapter", "adapters"]),
        Rule("Devices", main: ["tech", "electronics"], category: ["device", "devices"], items: ["phone", "tablet", "ipad", "laptop", "kindle", "camera", "cameras", "speaker", "speakers"]),
        Rule("Documents", main: ["office", "paper"], category: ["document", "documents"], items: ["document", "documents", "paper", "papers", "folder", "folders", "receipt", "receipts", "manual", "manuals"]),
        Rule("Writing Supplies", main: ["office", "school"], category: ["writing", "supplies"], items: ["pen", "pens", "pencil", "pencils", "marker", "markers", "highlighter", "highlighters"]),
        Rule("Personal Care", main: ["bathroom", "toiletries"], category: ["personal", "care"], items: ["toothbrush", "toothpaste", "lotion", "shampoo", "conditioner", "deodorant", "razor", "razors"]),
        Rule("Toys", main: ["kids", "baby"], category: ["toy", "toys"], items: ["toy", "toys", "doll", "dolls", "blocks", "lego", "game", "games", "puzzle", "puzzles"])
    ]

    static func fallbackCategory(for itemText: String, mainCategory: String) -> String {
        let itemTokens = Set(tokens(in: itemText).filter { !descriptorWords.contains($0) })
        return bestRule(for: itemTokens, mainCategory: mainCategory)?.name ?? genericFallback(mainCategory: mainCategory)
    }

    static func existingCategoryBonus(itemTokens: Set<String>, category: String, mainCategory: String) -> Int {
        guard let rule = bestRule(for: itemTokens, mainCategory: mainCategory) else { return 0 }
        let categoryTokens = Set(tokens(in: category))
        return categoryTokens.intersection(rule.category).isEmpty ? 0 : rule.score
    }

    static func tokens(in text: String) -> [String] {
        text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { $0.count > 1 }
    }

    private static func bestRule(for itemTokens: Set<String>, mainCategory: String) -> (name: String, category: Set<String>, score: Int)? {
        let mainTokens = Set(tokens(in: mainCategory))
        return rules.compactMap { rule -> (name: String, category: Set<String>, score: Int)? in
            let itemScore = itemTokens.intersection(rule.items).count * 10
            guard itemScore > 0 else { return nil }
            let mainScore = mainTokens.intersection(rule.main).isEmpty ? 0 : 4
            return (name: rule.name, category: rule.category, score: itemScore + mainScore)
        }
        .sorted { $0.score > $1.score }
        .first
    }

    private static func genericFallback(mainCategory: String) -> String {
        let normalized = mainCategory.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? "Misc" : "Other \(normalized)"
    }
}
