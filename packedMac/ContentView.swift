import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var store = MacInventoryStore.load()
    @State private var selectedCategory: String?
    @State private var isImportingBackup = false
    @State private var isConfirmingReset = false
    @State private var statusText = "Import a Packed backup JSON to start."

    private var selectedItems: [MacInventoryItem] {
        guard let selectedCategory else { return [] }
        return store.items(in: selectedCategory)
    }

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 12) {
                header
                List(selection: $selectedCategory) {
                    ForEach(store.categories, id: \.self) { category in
                        HStack {
                            Text(category)
                            Spacer()
                            Text("\(store.itemCount(in: category))")
                                .foregroundStyle(.secondary)
                        }
                        .tag(category as String?)
                    }
                }
            }
            .padding()
            .frame(minWidth: 260)
        } detail: {
            detailView
        }
        .fileImporter(isPresented: $isImportingBackup, allowedContentTypes: [.json]) { result in
            importBackup(result)
        }
        .toolbar {
            Button(role: .destructive) {
                isConfirmingReset = true
            } label: {
                Label("Reset Mac", systemImage: "trash")
            }
            .disabled(store.items.isEmpty)

            Button {
                isImportingBackup = true
            } label: {
                Label("Import Backup", systemImage: "square.and.arrow.down")
            }
        }
        .confirmationDialog("Reset Mac inventory?", isPresented: $isConfirmingReset) {
            Button("Reset Mac Inventory", role: .destructive) {
                resetMacInventory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears only the Mac app's imported copy. It does not change the iPhone inventory or backup files.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("PACKED.")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.red)
            Text("\(store.totalQuantity) items across \(store.categories.count) subcategories")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private var detailView: some View {
        if let selectedCategory {
            VStack(alignment: .leading, spacing: 12) {
                Text(selectedCategory)
                    .font(.largeTitle.bold())
                List(selectedItems) { item in
                    HStack(spacing: 12) {
                        if let image = item.image {
                            Image(nsImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 56, height: 56)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.text)
                                .font(.headline)
                            if item.quantity > 1 {
                                Text("Quantity: \(item.quantity)")
                                    .foregroundStyle(.secondary)
                            }
                            if let metadata = store.clothingMetadata[item.id], metadata.hasValues {
                                HStack(spacing: 10) {
                                    if let size = metadata.normalizedSize {
                                        Text("Size: \(size)")
                                    }
                                    if let fitsText = metadata.fitsText {
                                        Text("Fits: \(fitsText)")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding()
        } else {
            ContentUnavailableView(
                "No Subcategory Selected",
                systemImage: "shippingbox",
                description: Text("Choose a subcategory or import a Packed backup JSON.")
            )
        }
    }

    private func resetMacInventory() {
        store = MacInventoryStore()
        selectedCategory = nil
        store.save()
        statusText = "Mac inventory reset to 0 items."
    }

    private func importBackup(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess { url.stopAccessingSecurityScopedResource() }
            }

            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let backup = try decoder.decode(MacInventoryBackup.self, from: data)
            store = MacInventoryStore(
                categories: backup.categories,
                items: backup.items,
                clothingMetadata: backup.clothingMetadata ?? [:]
            )
            store.save()
            selectedCategory = store.categories.first
            statusText = "Imported \(store.totalQuantity) items from \(url.lastPathComponent)."
        } catch {
            statusText = "Import failed: \(error.localizedDescription)"
        }
    }
}

private struct MacInventoryStore: Codable {
    var categories: [String]
    var items: [MacInventoryItem]
    var clothingMetadata: [UUID: MacClothingMetadata]

    private enum CodingKeys: String, CodingKey {
        case categories
        case items
        case clothingMetadata
    }

    var totalQuantity: Int {
        items.reduce(0) { $0 + $1.quantity }
    }

    init(
        categories: [String] = [],
        items: [MacInventoryItem] = [],
        clothingMetadata: [UUID: MacClothingMetadata] = [:]
    ) {
        let categoriesWithItems = Set(items.map(\.category))
        self.categories = Array(Set(categories).union(categoriesWithItems))
            .filter { categoriesWithItems.contains($0) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        self.items = items
        let itemIDs = Set(items.map(\.id))
        self.clothingMetadata = clothingMetadata.filter { itemIDs.contains($0.key) && $0.value.hasValues }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedCategories = try container.decode([String].self, forKey: .categories)
        let decodedItems = try container.decode([MacInventoryItem].self, forKey: .items)
        let decodedMetadata = try container.decodeIfPresent([UUID: MacClothingMetadata].self, forKey: .clothingMetadata) ?? [:]
        self.init(categories: decodedCategories, items: decodedItems, clothingMetadata: decodedMetadata)
    }

    static func load() -> MacInventoryStore {
        guard let data = UserDefaults.standard.data(forKey: "packed.mac.inventory"),
              let decoded = try? JSONDecoder().decode(MacInventoryStore.self, from: data) else {
            return MacInventoryStore()
        }
        return MacInventoryStore(
            categories: decoded.categories,
            items: decoded.items,
            clothingMetadata: decoded.clothingMetadata
        )
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "packed.mac.inventory")
        }
    }

    func itemCount(in category: String) -> Int {
        items(in: category).reduce(0) { $0 + $1.quantity }
    }

    func items(in category: String) -> [MacInventoryItem] {
        items
            .filter { $0.category == category }
            .sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending }
    }
}

private struct MacInventoryBackup: Codable {
    var categories: [String]
    var items: [MacInventoryItem]
    var clothingMetadata: [UUID: MacClothingMetadata]?
}

private struct MacInventoryItem: Identifiable, Codable, Hashable {
    var id: UUID
    var text: String
    var category: String
    var timestamp: Date
    var quantity: Int
    var imageData: Data?

    var image: NSImage? {
        guard let imageData else { return nil }
        return NSImage(data: imageData)
    }
}

private struct MacClothingMetadata: Codable, Hashable {
    var size: String?
    var fits: Bool?

    var normalizedSize: String? {
        let trimmedSize = (size ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedSize.isEmpty ? nil : trimmedSize
    }

    var fitsText: String? {
        guard let fits else { return nil }
        return fits ? "Yes" : "No"
    }

    var hasValues: Bool {
        normalizedSize != nil || fits != nil
    }
}

#Preview {
    ContentView()
}
