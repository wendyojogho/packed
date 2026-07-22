import Foundation
import Combine
import SwiftData

struct InventoryItem: Identifiable, Codable, Equatable {
    let id: UUID
    var text: String
    var category: String
    var timestamp: Date
    var quantity: Int
    var imageData: Data?

    init(id: UUID = UUID(), text: String, category: String, timestamp: Date = Date(), quantity: Int = 1, imageData: Data? = nil) {
        let normalized = Self.normalizedTextAndQuantity(from: text)
        self.id = id
        self.text = normalized.text
        self.category = category
        self.timestamp = timestamp
        self.quantity = max(1, quantity * normalized.quantity)
        self.imageData = imageData
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case text
        case category
        case timestamp
        case quantity
        case imageData
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .text)
        let normalized = Self.normalizedTextAndQuantity(from: text)

        id = try container.decode(UUID.self, forKey: .id)
        self.text = normalized.text
        category = try container.decode(String.self, forKey: .category)
        timestamp = try container.decode(Date.self, forKey: .timestamp)
        quantity = max(1, (try container.decodeIfPresent(Int.self, forKey: .quantity) ?? 1) * normalized.quantity)
        imageData = try container.decodeIfPresent(Data.self, forKey: .imageData)
    }

    private static func normalizedTextAndQuantity(from text: String) -> (text: String, quantity: Int) {
        var workingText = text
        var quantity = 1

        while let range = workingText.range(of: #" ?\(([1-9][0-9]*)\)"#, options: .regularExpression) {
            let matchedText = String(workingText[range])
            let digits = matchedText.filter(\.isNumber)
            if let value = Int(digits) {
                quantity *= value
            }
            workingText.removeSubrange(range)
        }

        let cleanedText = workingText
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return (cleanedText, quantity)
    }
}

struct BinCategoryPhoto: Identifiable, Codable, Equatable {
    let id: UUID
    var imageData: Data
    var baseImageData: Data?
    var label: String

    init(id: UUID = UUID(), imageData: Data, baseImageData: Data? = nil, label: String = "") {
        self.id = id
        self.imageData = imageData
        self.baseImageData = baseImageData
        self.label = label
    }
}

struct StorageBin: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var location: String
    var imageData: Data?
    var categories: [String]
    var categoryPhotos: [String: [BinCategoryPhoto]]
    var timestamp: Date

    init(
        id: UUID = UUID(),
        name: String,
        location: String = "",
        imageData: Data? = nil,
        categories: [String] = [],
        categoryPhotos: [String: [BinCategoryPhoto]] = [:],
        timestamp: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.location = location
        self.imageData = imageData
        self.categories = categories
        self.categoryPhotos = categoryPhotos
        self.timestamp = timestamp
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case location
        case imageData
        case categories
        case categoryImageData
        case categoryImagesData
        case categoryPhotos
        case timestamp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        location = try container.decodeIfPresent(String.self, forKey: .location) ?? ""
        imageData = try container.decodeIfPresent(Data.self, forKey: .imageData)
        categories = try container.decodeIfPresent([String].self, forKey: .categories) ?? []
        if let photos = try container.decodeIfPresent([String: [BinCategoryPhoto]].self, forKey: .categoryPhotos) {
            categoryPhotos = photos
        } else if let images = try container.decodeIfPresent([String: [Data]].self, forKey: .categoryImagesData) {
            categoryPhotos = images.mapValues { $0.map { BinCategoryPhoto(imageData: $0) } }
        } else {
            let singleImages = try container.decodeIfPresent([String: Data].self, forKey: .categoryImageData) ?? [:]
            categoryPhotos = singleImages.mapValues { [BinCategoryPhoto(imageData: $0)] }
        }
        timestamp = try container.decodeIfPresent(Date.self, forKey: .timestamp) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(location, forKey: .location)
        try container.encodeIfPresent(imageData, forKey: .imageData)
        try container.encode(categories, forKey: .categories)
        try container.encode(categoryPhotos, forKey: .categoryPhotos)
        try container.encode(timestamp, forKey: .timestamp)
    }
}

@Model
final class StoredInventoryItem {
    var id: UUID
    var text: String
    var category: String
    var timestamp: Date
    var quantity: Int
    var imageData: Data?

    init(item: InventoryItem) {
        id = item.id
        text = item.text
        category = item.category
        timestamp = item.timestamp
        quantity = item.quantity
        imageData = item.imageData
    }

    var inventoryItem: InventoryItem {
        InventoryItem(
            id: id,
            text: text,
            category: category,
            timestamp: timestamp,
            quantity: quantity,
            imageData: imageData
        )
    }
}

struct InventoryBackup: Codable {
    var version: Int
    var exportedAt: Date
    var categories: [String]
    var items: [InventoryItem]
    var categoryMainCategoryOverrides: [String: String]
    var checkedCategories: Set<String>
    var checkedItemIDs: Set<UUID>?
    var checkedItemQuantities: [UUID: Int]?
    var clothingMetadata: [UUID: ClothingGalleryMetadata]?
    var storageBins: [StorageBin]?
}

@Model
final class StoredInventoryState {
    var key: String
    var categoriesData: Data
    var categoryMainCategoryOverridesData: Data
    var checkedCategoriesData: Data
    var seedVersion: Int

    init(
        key: String = "primary",
        categories: [String],
        categoryMainCategoryOverrides: [String: String],
        checkedCategories: Set<String>,
        seedVersion: Int
    ) {
        self.key = key
        categoriesData = (try? JSONEncoder().encode(categories)) ?? Data()
        categoryMainCategoryOverridesData = (try? JSONEncoder().encode(categoryMainCategoryOverrides)) ?? Data()
        checkedCategoriesData = (try? JSONEncoder().encode(checkedCategories)) ?? Data()
        self.seedVersion = seedVersion
    }

    var categories: [String] {
        (try? JSONDecoder().decode([String].self, from: categoriesData)) ?? []
    }

    var categoryMainCategoryOverrides: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: categoryMainCategoryOverridesData)) ?? [:]
    }

    var checkedCategories: Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: checkedCategoriesData)) ?? []
    }
}

final class InventoryStore: ObservableObject {
    @Published var categories: [String] {
        didSet { invalidateCategoryCaches() }
    }
    @Published var items: [InventoryItem] {
        didSet { invalidateItemCaches() }
    }
    @Published var categoryMainCategoryOverrides: [String: String] {
        didSet { invalidateCategoryCaches() }
    }
    @Published var checkedCategories: Set<String>
    @Published var checkedItemIDs: Set<UUID>
    @Published var checkedItemQuantities: [UUID: Int]
    @Published var storageBins: [StorageBin] {
        didSet { invalidateStorageBinCaches() }
    }

    private let categoriesKey = "packed.categories"
    private let itemsKey = "packed.items"
    private let categoryMainCategoryOverridesKey = "packed.categoryMainCategoryOverrides"
    private let checkedCategoriesKey = "packed.checkedCategories"
    private let checkedItemIDsKey = "packed.checkedItemIDs"
    private let checkedItemQuantitiesKey = "packed.checkedItemQuantities"
    private let storageBinsKey = "packed.storageBins"
    private let seedVersionKey = "packed.personalInventorySeedVersion"
    private let normalizationVersionKey = "packed.inventoryNormalizationVersion"
    private let lastLaunchBackupDateKey = "packed.lastLaunchBackupDate"
    private let automaticBackupDirectoryName = "Packed Automatic Backups"
    private let maximumAutomaticBackupCount = 30
    private let modelContainer = try? ModelContainer(for: StoredInventoryItem.self, StoredInventoryState.self)
    private static let currentNormalizationVersion = 1

    private var modelContext: ModelContext? {
        modelContainer?.mainContext
    }

    private var sortedItemsByCategoryCache: [String: [InventoryItem]]?
    private var recentItemsCache: [InventoryItem]?
    private var binsByCategoryCache: [String: [StorageBin]]?
    private var storageBinsByRecencyCache: [StorageBin]?
    private var categoriesByMainCategoryCache: [String: [String]]?
    private var mainCategoryOptionsCache: [String]?

    static let defaultCategories = PersonalInventorySeed.categories
    static let defaultItems = PersonalInventorySeed.items
    static let defaultMainCategories = [
        "Clothing & Linens",
        "Shoes",
        "Bedding & Linens",
        "Health & Beauty",
        "Kitchen & Food",
        "Home & Storage",
        "Cleaning & Utility",
        "Bags & Travel",
        "Sports & Outdoors",
        "Tech & Media",
        "Music & Instruments",
        "Office & Art",
        "Decor & Collectibles",
        "Documents & Keepsakes",
        "Other"
    ]
    private static let currentSeedVersion = 4
    private static let legacyCategories = ["Kitchen", "Bedroom", "Bathroom", "Living Room", "Electronics", "Garage", "Misc"]

    private static func cacheKey(for text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func invalidateItemCaches() {
        sortedItemsByCategoryCache = nil
        recentItemsCache = nil
    }

    private func invalidateStorageBinCaches() {
        binsByCategoryCache = nil
        storageBinsByRecencyCache = nil
    }

    private func invalidateCategoryCaches() {
        categoriesByMainCategoryCache = nil
        mainCategoryOptionsCache = nil
    }

    private static let mainCategoryMap: [String: String] = [
        "Cameras & Photography": "Tech & Media",
        "Computers, Tablets & Desktop Tech": "Tech & Media",
        "Phones & Mobile Accessories": "Tech & Media",
        "Smart Home & Entertainment": "Tech & Media",
        "Storage Media & USB Hubs": "Tech & Media",
        "Charging, Power Strips & Batteries": "Tech & Media",
        "Cables & Connectors": "Tech & Media",
        "Headphones & Personal Audio": "Tech & Media",
        "Microphones & Recording Gear": "Music & Instruments",
        "Music Production & Keyboards": "Music & Instruments",
        "Guitars & String Instruments": "Music & Instruments",
        "Guitars": "Music & Instruments",
        "Amps & Amp Accessories": "Music & Instruments",
        "Guitar Accessories": "Music & Instruments",
        "Drums & Percussion": "Music & Instruments",
        "Other Instruments": "Music & Instruments",
        "Luggage & Suitcases": "Bags & Travel",
        "Backpacks & Duffel Bags": "Bags & Travel",
        "Designer Bags & Pouches": "Bags & Travel",
        "Lanyards": "Bags & Travel",
        "Airline Amenity & Flight Bags": "Bags & Travel",
        "Canvas Totes & Drawstring Bags": "Bags & Travel",
        "Canvas Totes & Grocery/Drawstring Bags": "Bags & Travel",
        "Grocery Bags": "Bags & Travel",
        "Hats & Beanies": "Clothing & Linens",
        "Socks": "Clothing & Linens",
        "Underwear": "Clothing & Linens",
        "Sleepwear": "Clothing & Linens",
        "Shirts & Tops": "Clothing & Linens",
        "Jackets & Outerwear": "Clothing & Linens",
        "Bottoms (Pants, Skirts & Shorts)": "Clothing & Linens",
        "Dresses": "Clothing & Linens",
        "Athletic Shirts": "Clothing & Linens",
        "Athletic Shorts": "Clothing & Linens",
        "Belts": "Clothing & Linens",
        "Clothing Accessories & Apparel": "Clothing & Linens",
        "Towels, Robes & Cold Weather Wear": "Clothing & Linens",
        "Towels & Robes": "Clothing & Linens",
        "Cold Weather Wear": "Clothing & Linens",
        "Bedding & Linens": "Bedding & Linens",
        "Twin Bedding & Linens": "Bedding & Linens",
        "Full & Queen Bedding": "Bedding & Linens",
        "Pillowcases": "Bedding & Linens",
        "Sneakers & Athletic Shoes": "Shoes",
        "Streetwear & Casual Shoes": "Shoes",
        "Sandals & Slip-Ons": "Shoes",
        "Outdoor & Skate Shoes": "Shoes",
        "Shoelaces & Shoe Care": "Shoes",
        "Skateboarding Hardware & Tools": "Sports & Outdoors",
        "Fitness, Massage & Recovery": "Sports & Outdoors",
        "Tennis, Golf & Water Recreation": "Sports & Outdoors",
        "Tennis": "Sports & Outdoors",
        "Golf": "Sports & Outdoors",
        "Misc Sports": "Sports & Outdoors",
        "Camping & Wilderness Gear": "Sports & Outdoors",
        "Water Bottles & Drinkware": "Kitchen & Food",
        "Small Plastic & Desktop Storage Trays": "Home & Storage",
        "Large Totes, Hard Cases & Shelving": "Home & Storage",
        "Home, Holiday & Ambient Decor": "Home & Storage",
        "Laundry & Garment Care": "Cleaning & Utility",
        "Floor Care & Vacuums": "Cleaning & Utility",
        "Cleaning Sprays, Brushes & Bathroom Utility": "Cleaning & Utility",
        "Household Sundries & Paper Goods": "Cleaning & Utility",
        "Medical, First Aid & Personal Safety": "Health & Beauty",
        "Oral Care": "Health & Beauty",
        "Hair Styling, Brushes & Accessories": "Health & Beauty",
        "Bath, Shaving, Mirrors & Cosmetics": "Health & Beauty",
        "Bathroom Storage & Hooks": "Health & Beauty",
        "Guest Toiletries": "Health & Beauty",
        "Sunscreen & Deodorant": "Health & Beauty",
        "Designer Fragrances & Cosmetics": "Health & Beauty",
        "Nail Care & Nail Stuff": "Health & Beauty",
        "Eyewear & Sunglasses": "Health & Beauty",
        "Notebooks, Planners & Journals": "Office & Art",
        "Stationery, Arts & Writing Supplies": "Office & Art",
        "Office Tools, Adhesives & Fasteners": "Office & Art",
        "Crafting, Sewing & Adhesives": "Office & Art",
        "Tools, Utility Blades & Pocket Knives": "Office & Art",
        "Tools, Utility Blades & Hardware": "Office & Art",
        "Wall Fine Art & Large Posters": "Office & Art",
        "Fine Jewelry & Keepsakes": "Decor & Collectibles",
        "Pins & Badges": "Decor & Collectibles",
        "Lighters & Fire Starters": "Decor & Collectibles",
        "Plushies, Board Games & Novelties": "Decor & Collectibles",
        "Small Trinkets & Desk Decor": "Decor & Collectibles",
        "LEGO Model Sets": "Decor & Collectibles",
        "Personal Records, IDs & Credentials": "Documents & Keepsakes",
        "Kitchenware": "Kitchen & Food"
    ]

    // Edit these lists any time to teach the app new words. Keys must match
    // a category name exactly (case-sensitive) for the matching to apply.
    private let keywordMap: [String: [String]] = [
        "Kitchen": ["plate", "plates", "mug", "mugs", "cup", "cups", "bowl", "bowls", "pan", "pans", "pot", "pots",
                    "utensil", "utensils", "knife", "knives", "fork", "forks", "spoon", "spoons", "blender",
                    "toaster", "microwave", "kettle", "cutting board", "tupperware", "glassware", "cookware",
                    "spatula", "colander", "dish", "dishes"],
        "Bedroom": ["pillow", "pillows", "blanket", "blankets", "sheet", "sheets", "mattress", "dresser",
                    "nightstand", "hanger", "hangers", "comforter", "alarm clock"],
        "Bathroom": ["towel", "towels", "shampoo", "soap", "toothbrush", "toothpaste", "razor", "hairdryer",
                     "bath mat", "shower curtain", "medicine cabinet"],
        "Living Room": ["couch", "sofa", "tv", "television", "remote", "coffee table", "lamp", "lamps", "rug",
                        "bookshelf", "books", "picture frame", "frames", "curtains", "throw pillow"],
        "Electronics": ["charger", "chargers", "cable", "cables", "laptop", "computer", "monitor", "router",
                        "modem", "speaker", "speakers", "headphones", "phone", "tablet", "game console",
                        "controller", "hard drive"],
        "Garage": ["tools", "toolbox", "hammer", "drill", "ladder", "bike", "bicycle", "lawnmower", "hose",
                   "extension cord", "garden", "rake", "shovel"],
        "Stationery, Arts & Writing Supplies": [
            "charcoal", "charcoal stick", "drawing", "sketch", "sketchbook", "pencil", "pencils", "colored pencil",
            "pen", "pens", "marker", "markers", "crayon", "crayons", "paint", "paints", "paint set", "brush",
            "brushes", "pastel", "pastels", "eraser", "erasers", "ink"
        ],
        "Wall Fine Art & Large Posters": ["painting", "poster", "print", "canvas", "wall art", "framed art"],
        "Drums & Percussion": ["drum", "drums", "drumstick", "drumsticks", "percussion", "snare", "cymbal"]
    ]

    init() {
        self.categories = []
        self.items = []
        self.categoryMainCategoryOverrides = [:]
        self.checkedCategories = []
        self.checkedItemIDs = []
        self.checkedItemQuantities = [:]
        self.storageBins = []

        if loadFromSwiftData() {
            loadCheckedItemIDsFromUserDefaults()
            loadStorageBinsFromUserDefaults()
            normalizeLoadedInventoryIfNeeded()
            createLaunchBackupIfNeeded()
            return
        }

        let savedCategories: [String]?
        if let data = UserDefaults.standard.data(forKey: categoriesKey),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            savedCategories = decoded
        } else {
            savedCategories = nil
        }

        let savedItems: [InventoryItem]?
        if let data = UserDefaults.standard.data(forKey: itemsKey),
           let decoded = try? JSONDecoder().decode([InventoryItem].self, from: data) {
            savedItems = decoded
        } else {
            savedItems = nil
        }

        if let data = UserDefaults.standard.data(forKey: categoryMainCategoryOverridesKey),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            self.categoryMainCategoryOverrides = decoded
        } else {
            self.categoryMainCategoryOverrides = [:]
        }

        if let data = UserDefaults.standard.data(forKey: checkedCategoriesKey),
           let decoded = try? JSONDecoder().decode(Set<String>.self, from: data) {
            self.checkedCategories = decoded
        } else {
            self.checkedCategories = []
        }

        loadCheckedItemIDsFromUserDefaults()
        loadStorageBinsFromUserDefaults()

        self.categories = savedCategories ?? []
        self.items = savedItems ?? []
        UserDefaults.standard.set(Self.currentSeedVersion, forKey: seedVersionKey)
        save()
        normalizeLoadedInventoryIfNeeded()
        createLaunchBackupIfNeeded()
    }

    @discardableResult
    func addItem(from text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let category = categorize(trimmed)
        return addItem(from: trimmed, category: category)
    }

    @discardableResult
    func addItem(from text: String, category: String, quantity: Int? = nil, imageData: Data? = nil, mergeDuplicate: Bool = false) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let categoryName = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !categoryName.isEmpty else { return false }

        if !categories.contains(where: { $0.caseInsensitiveCompare(categoryName) == .orderedSame }) {
            categories.append(categoryName)
        }

        let resolvedCategory = categories.first { $0.caseInsensitiveCompare(categoryName) == .orderedSame } ?? categoryName
        let displayText = Self.normalizedItemName(trimmed, category: resolvedCategory)
        let normalizedItem = InventoryItem(text: displayText, category: resolvedCategory)
        if let index = items.firstIndex(where: {
            $0.category.caseInsensitiveCompare(resolvedCategory) == .orderedSame &&
                $0.text.caseInsensitiveCompare(normalizedItem.text) == .orderedSame
        }) {
            guard mergeDuplicate else { return false }
            items[index].quantity += max(1, quantity ?? normalizedItem.quantity)
            refreshCheckedCategoryState(for: items[index].category)
            saveItem(items[index])
            return true
        }

        let item = InventoryItem(
            text: normalizedItem.text,
            category: resolvedCategory,
            quantity: max(1, quantity ?? normalizedItem.quantity),
            imageData: imageData
        )
        items.insert(item, at: 0)
        checkedCategories.remove(resolvedCategory)
        save()
        return true
    }

    @discardableResult
    func addItems(fromVoiceCommand text: String, fallbackCategory: String?) -> Int {
        let updateCommands = Self.updateCategoryCommands(from: text, categories: categories)
        if !updateCommands.isEmpty {
            var addedCount = 0
            for command in updateCommands {
                let resolvedCategory = voiceResolvedCategory(command.category, item: command.item)
                if addItem(from: command.item, category: resolvedCategory, quantity: command.quantity, mergeDuplicate: true) {
                    addedCount += 1
                }
            }
            return addedCount
        }

        let commands = Self.addCommands(from: text)
        if commands.isEmpty {
            let addOnlyCommands = Self.addOnlyCommands(from: text)
            if !addOnlyCommands.isEmpty {
                var addedCount = 0
                for command in addOnlyCommands {
                    if addItem(
                        from: command.item,
                        category: categorize(command.item),
                        quantity: command.quantity,
                        mergeDuplicate: true
                    ) {
                        addedCount += 1
                    }
                }
                return addedCount
            }

            let category = fallbackCategory?.trimmingCharacters(in: .whitespacesAndNewlines)
            return addItem(from: text, category: category?.isEmpty == false ? category! : categorize(text)) ? 1 : 0
        }

        var addedCount = 0
        for command in commands {
            let resolvedCategory = voiceResolvedCategory(command.category, item: command.item)
            if addItem(from: command.item, category: resolvedCategory, quantity: command.quantity, mergeDuplicate: true) {
                addedCount += 1
            }
        }

        return addedCount
    }

    @discardableResult
    func setQuantity(for itemName: String, quantity: Int) -> Bool {
        guard let index = indexOfItem(matching: itemName) else { return false }
        let newQuantity = max(1, quantity)
        items[index].quantity = newQuantity
        if let checkedQuantity = checkedItemQuantities[items[index].id], checkedQuantity > newQuantity {
            checkedItemQuantities[items[index].id] = newQuantity
        }
        refreshCheckedCategoryState(for: items[index].category)
        saveItem(items[index])
        return true
    }

    @discardableResult
    func changeQuantity(for itemName: String, by delta: Int) -> Bool {
        guard let index = indexOfItem(matching: itemName) else { return false }
        let newQuantity = max(1, items[index].quantity + delta)
        items[index].quantity = newQuantity
        if let checkedQuantity = checkedItemQuantities[items[index].id], checkedQuantity > newQuantity {
            checkedItemQuantities[items[index].id] = newQuantity
        }
        refreshCheckedCategoryState(for: items[index].category)
        saveItem(items[index])
        return true
    }

    func item(matching itemName: String) -> InventoryItem? {
        guard let index = indexOfItem(matching: itemName) else { return nil }
        return items[index]
    }

    func item(matching itemName: String, category: String) -> InventoryItem? {
        let normalizedName = Self.normalizedItemName(itemName, category: category).lowercased()
        return items.first { item in
            item.category.caseInsensitiveCompare(category) == .orderedSame &&
                (item.text.lowercased() == normalizedName || item.text.lowercased().contains(itemName.lowercased()))
        }
    }

    private func indexOfItem(matching itemName: String) -> Int? {
        let query = itemName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return nil }
        return items.firstIndex { item in
            item.text.lowercased() == query || item.text.lowercased().contains(query)
        }
    }

    func categorize(_ text: String) -> String {
        let lower = text.lowercased()
        let textTokens = Self.tokens(in: lower)
        var bestMatch: (category: String, score: Int)?

        for category in categories {
            var score = 0
            let keywords = keywordMap[category] ?? []
            for keyword in keywords where Self.containsKeyword(keyword, in: lower) {
                score += 8
            }

            let categoryTokens = Self.tokens(in: category)
            score += categoryTokens.filter { lower.contains($0) }.count * 3

            let seededItems = Self.defaultItems.filter { $0.category == category }
            for item in seededItems {
                let itemLower = item.text.lowercased()
                if lower.contains(itemLower) || itemLower.contains(lower) {
                    score += 10
                }

                let itemTokens = Self.tokens(in: itemLower)
                score += textTokens.intersection(itemTokens).count
            }

            if score > (bestMatch?.score ?? 0) {
                bestMatch = (category, score)
            }
        }

        if let bestMatch, bestMatch.score > 0 {
            return bestMatch.category
        }

        return categories.contains("Misc") ? "Misc" : (categories.first ?? "Misc")
    }

    func voiceResolvedCategory(_ spokenCategory: String, item: String) -> String {
        let trimmed = spokenCategory.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        let lower = trimmed.lowercased()
        let newPrefixes = ["new subcategory", "new sub category", "new subcategories", "new sub categories"]

        if let prefix = newPrefixes.first(where: { lower.hasPrefix($0) }) {
            let newCategory = String(trimmed.dropFirst(prefix.count))
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            guard !newCategory.isEmpty else { return categorize(item) }
            if !categories.contains(where: { $0.caseInsensitiveCompare(newCategory) == .orderedSame }) {
                addCategory(newCategory, mainCategory: mainCategory(for: categorize(item)))
            }
            return categories.first { $0.caseInsensitiveCompare(newCategory) == .orderedSame } ?? newCategory
        }

        return Self.resolvedCategoryName(trimmed, categories: categories) ?? categorize(item)
    }

    func deleteItem(_ item: InventoryItem) {
        createAutomaticBackup(reason: "before-item-delete")
        items.removeAll { $0.id == item.id }
        checkedItemIDs.remove(item.id)
        checkedItemQuantities.removeValue(forKey: item.id)
        refreshCheckedCategoryState(for: item.category)
        save()
    }

    func deleteItems(withIDs itemIDs: Set<UUID>) {
        guard !itemIDs.isEmpty else { return }
        createAutomaticBackup(reason: "before-items-delete")
        let affectedCategories = Set(items.filter { itemIDs.contains($0.id) }.map(\.category))
        items.removeAll { itemIDs.contains($0.id) }
        checkedItemIDs.subtract(itemIDs)
        checkedItemQuantities = checkedItemQuantities.filter { !itemIDs.contains($0.key) }
        for category in affectedCategories {
            refreshCheckedCategoryState(for: category)
        }
        save()
    }

    func updateItemText(_ item: InventoryItem, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let normalizedItem = InventoryItem(
            id: items[index].id,
            text: Self.normalizedItemName(trimmed, category: items[index].category),
            category: items[index].category,
            timestamp: items[index].timestamp,
            quantity: items[index].quantity,
            imageData: items[index].imageData
        )
        items[index] = normalizedItem
        save()
    }

    func updateItem(_ item: InventoryItem, text: String, category: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let categoryName = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !categoryName.isEmpty else { return false }
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return false }

        let normalizedItem = InventoryItem(
            id: items[index].id,
            text: Self.normalizedItemName(trimmed, category: categoryName),
            category: categoryName,
            timestamp: items[index].timestamp,
            quantity: items[index].quantity,
            imageData: items[index].imageData
        )
        let oldCategory = items[index].category
        let duplicateExists = items.contains {
            $0.id != item.id &&
                $0.category.caseInsensitiveCompare(categoryName) == .orderedSame &&
                $0.text.caseInsensitiveCompare(normalizedItem.text) == .orderedSame
        }
        guard !duplicateExists else { return false }

        if !categories.contains(where: { $0.caseInsensitiveCompare(categoryName) == .orderedSame }) {
            categories.append(categoryName)
        }
        items[index] = normalizedItem
        if oldCategory != categoryName {
            refreshCheckedCategoryState(for: oldCategory)
            refreshCheckedCategoryState(for: categoryName)
        }
        save()
        return true
    }

    @discardableResult
    func moveItem(named itemName: String, to category: String) -> Bool {
        let destination = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !destination.isEmpty, let index = indexOfItem(matching: itemName) else { return false }

        if !categories.contains(where: { $0.caseInsensitiveCompare(destination) == .orderedSame }) {
            categories.append(destination)
        }
        let resolvedDestination = categories.first { $0.caseInsensitiveCompare(destination) == .orderedSame } ?? destination
        let oldCategory = items[index].category
        let normalizedText = Self.normalizedItemName(items[index].text, category: resolvedDestination)

        if let duplicateIndex = items.firstIndex(where: {
            $0.id != items[index].id &&
                $0.category.caseInsensitiveCompare(resolvedDestination) == .orderedSame &&
                $0.text.caseInsensitiveCompare(normalizedText) == .orderedSame
        }) {
            items[duplicateIndex].quantity += items[index].quantity
            checkedItemIDs.remove(items[index].id)
            checkedItemQuantities.removeValue(forKey: items[index].id)
            items.remove(at: index)
        } else {
            items[index].text = normalizedText
            items[index].category = resolvedDestination
        }

        refreshCheckedCategoryState(for: oldCategory)
        refreshCheckedCategoryState(for: resolvedDestination)
        save()
        return true
    }

    func moveItems(withIDs itemIDs: Set<UUID>, to category: String) -> Bool {
        let destination = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !destination.isEmpty, !itemIDs.isEmpty else { return false }

        if !categories.contains(where: { $0.caseInsensitiveCompare(destination) == .orderedSame }) {
            categories.append(destination)
        }
        let resolvedDestination = categories.first { $0.caseInsensitiveCompare(destination) == .orderedSame } ?? destination
        let affectedCategories = Set(items.filter { itemIDs.contains($0.id) }.map(\.category) + [resolvedDestination])

        for id in itemIDs {
            guard let index = items.firstIndex(where: { $0.id == id }) else { continue }
            let normalizedText = Self.normalizedItemName(items[index].text, category: resolvedDestination)
            if let duplicateIndex = items.firstIndex(where: {
                $0.id != id &&
                    $0.category.caseInsensitiveCompare(resolvedDestination) == .orderedSame &&
                    $0.text.caseInsensitiveCompare(normalizedText) == .orderedSame
            }) {
                items[duplicateIndex].quantity += items[index].quantity
                checkedItemIDs.remove(id)
                checkedItemQuantities.removeValue(forKey: id)
                items.remove(at: index)
            } else {
                items[index].text = normalizedText
                items[index].category = resolvedDestination
            }
        }

        for category in affectedCategories {
            refreshCheckedCategoryState(for: category)
        }
        save()
        return true
    }

    @discardableResult
    func updateExpirationDate(for itemName: String, expirationDate: String) -> Bool {
        let itemQuery = itemName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let dateText = expirationDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !itemQuery.isEmpty, !dateText.isEmpty else { return false }
        guard let index = items.firstIndex(where: { $0.text.lowercased().contains(itemQuery) }) else {
            return false
        }

        let baseText = items[index].text.replacingOccurrences(
            of: #" ?[-–—]? ?(?:expires|exp\.) .*$"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        items[index].text = "\(baseText) - exp. \(Self.abbreviatedExpirationDate(from: dateText))"
        save()
        return true
    }

    static func abbreviatedExpirationDate(from text: String) -> String {
        var result = text
            .replacingOccurrences(of: #"(?i)\bexpires\b"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bexp\.?\b"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let numericPattern = #"\b(\d{1,2})/(\d{2,4})\b"#
        if let regex = try? NSRegularExpression(pattern: numericPattern) {
            let nsResult = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsResult.length)).reversed()
            for match in matches {
                guard match.numberOfRanges == 3 else { continue }
                let month = nsResult.substring(with: match.range(at: 1))
                let year = nsResult.substring(with: match.range(at: 2))
                let paddedMonth = month.count == 1 ? "0\(month)" : month
                let shortYear = String(year.suffix(2))
                result = (result as NSString).replacingCharacters(in: match.range, with: "\(paddedMonth)/\(shortYear)")
            }
        }

        let monthNumbers = [
            "january": "01", "february": "02", "march": "03", "april": "04",
            "may": "05", "june": "06", "july": "07", "august": "08",
            "september": "09", "october": "10", "november": "11", "december": "12"
        ]
        let monthPattern = #"\b(January|February|March|April|May|June|July|August|September|October|November|December)\s+(\d{4})\b"#
        if let regex = try? NSRegularExpression(pattern: monthPattern, options: [.caseInsensitive]) {
            let nsResult = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsResult.length)).reversed()
            for match in matches {
                guard match.numberOfRanges == 3 else { continue }
                let monthName = nsResult.substring(with: match.range(at: 1)).lowercased()
                let year = nsResult.substring(with: match.range(at: 2))
                guard let month = monthNumbers[monthName] else { continue }
                result = (result as NSString).replacingCharacters(in: match.range, with: "\(month)/\(String(year.suffix(2)))")
            }
        }

        return result
    }

    func updateItemQuantity(_ item: InventoryItem, quantity: Int) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let newQuantity = max(1, quantity)
        guard items[index].quantity != newQuantity else { return }
        items[index].quantity = newQuantity
        if let checkedQuantity = checkedItemQuantities[item.id], checkedQuantity > newQuantity {
            checkedItemQuantities[item.id] = newQuantity
        }
        refreshCheckedCategoryState(for: items[index].category)
        saveItem(items[index])
    }

    func updateItemPhoto(_ item: InventoryItem, imageData: Data?) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].imageData = imageData
        save()
    }

    @discardableResult
    func addStorageBin(
        name: String,
        location: String,
        imageData: Data?,
        categories: [String],
        categoryPhotos: [String: [BinCategoryPhoto]] = [:]
    ) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        guard !storageBins.contains(where: { $0.name.caseInsensitiveCompare(trimmedName) == .orderedSame }) else { return false }
        let normalizedCategories = normalizedBinCategories(categories)

        let bin = StorageBin(
            name: trimmedName,
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            imageData: imageData,
            categories: normalizedCategories,
            categoryPhotos: normalizedBinCategoryPhotos(categoryPhotos, categories: normalizedCategories)
        )
        storageBins.insert(bin, at: 0)
        saveStorageBinsToUserDefaults()
        return true
    }

    @discardableResult
    func updateStorageBin(
        _ bin: StorageBin,
        name: String,
        location: String,
        imageData: Data?,
        categories: [String],
        categoryPhotos: [String: [BinCategoryPhoto]] = [:]
    ) -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        guard let index = storageBins.firstIndex(where: { $0.id == bin.id }) else { return false }
        guard !storageBins.contains(where: { $0.id != bin.id && $0.name.caseInsensitiveCompare(trimmedName) == .orderedSame }) else {
            return false
        }
        let normalizedCategories = normalizedBinCategories(categories)

        storageBins[index].name = trimmedName
        storageBins[index].location = location.trimmingCharacters(in: .whitespacesAndNewlines)
        storageBins[index].imageData = imageData
        storageBins[index].categories = normalizedCategories
        storageBins[index].categoryPhotos = normalizedBinCategoryPhotos(categoryPhotos, categories: normalizedCategories)
        saveStorageBinsToUserDefaults()
        return true
    }

    func deleteStorageBin(_ bin: StorageBin) {
        storageBins.removeAll { $0.id == bin.id }
        saveStorageBinsToUserDefaults()
    }

    func storageBins(containing category: String) -> [StorageBin] {
        binsByCategory()[Self.cacheKey(for: category)] ?? []
    }

    private func normalizedBinCategories(_ binCategories: [String]) -> [String] {
        var result: [String] = []
        for category in binCategories {
            guard let resolved = Self.resolvedCategoryName(category, categories: categories) else { continue }
            if !result.contains(where: { $0.caseInsensitiveCompare(resolved) == .orderedSame }) {
                result.append(resolved)
            }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private func normalizedBinCategoryPhotos(_ photos: [String: [BinCategoryPhoto]], categories: [String]) -> [String: [BinCategoryPhoto]] {
        var result: [String: [BinCategoryPhoto]] = [:]
        let categorySet = Set(categories)
        for (category, categoryPhotos) in photos {
            guard let resolved = Self.resolvedCategoryName(category, categories: categories),
                  categorySet.contains(resolved) else { continue }
            let nonEmptyPhotos = categoryPhotos.filter { !$0.imageData.isEmpty }
            if !nonEmptyPhotos.isEmpty {
                result[resolved] = nonEmptyPhotos
            }
        }
        return result
    }

    @discardableResult
    func addCategory(_ name: String, mainCategory: String? = nil) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard !categories.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return false }
        categories.append(trimmed)
        if let mainCategory {
            let trimmedMainCategory = mainCategory.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedMainCategory.isEmpty {
                categoryMainCategoryOverrides[trimmed] = trimmedMainCategory
            }
        }
        save()
        return true
    }

    func deleteCategory(_ name: String) {
        // Refuse to delete a category that still has items, same safeguard as the web version.
        guard !items.contains(where: { $0.category == name }) else { return }
        categories.removeAll { $0 == name }
        categoryMainCategoryOverrides.removeValue(forKey: name)
        checkedCategories.remove(name)
        removeCategoryFromStorageBins(name)
        save()
    }

    func emptyCategories() -> [String] {
        categories
            .filter { category in !items.contains { $0.category == category } }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    @discardableResult
    func deleteEmptyCategories() -> Int {
        let empty = Set(emptyCategories())
        guard !empty.isEmpty else { return 0 }
        categories.removeAll { empty.contains($0) }
        checkedCategories.subtract(empty)
        save()
        return empty.count
    }

    func miscItems() -> [InventoryItem] {
        items(for: "Misc")
    }

    func likelyDuplicateGroups() -> [[InventoryItem]] {
        let grouped = Dictionary(grouping: items) { item in
            item.text
                .lowercased()
                .replacingOccurrences(of: "&", with: "and")
                .replacingOccurrences(of: #"[^a-z0-9]+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return grouped.values
            .filter { $0.count > 1 }
            .map { group in group.sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending } }
            .sorted { lhs, rhs in
                (lhs.first?.text ?? "").localizedStandardCompare(rhs.first?.text ?? "") == .orderedAscending
            }
    }

    @discardableResult
    func sortCategoriesAlphabetically() -> Bool {
        let sorted = categories.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        guard sorted != categories else { return false }
        categories = sorted
        save()
        return true
    }

    @discardableResult
    func sortCategoriesBySmartOrder() -> Bool {
        let sorted = categories.sorted { lhs, rhs in
            let lhsMain = mainCategory(for: lhs)
            let rhsMain = mainCategory(for: rhs)
            let lhsMainKey = Self.mainCategorySortKey(lhsMain)
            let rhsMainKey = Self.mainCategorySortKey(rhsMain)
            if lhsMainKey != rhsMainKey {
                return lhsMainKey < rhsMainKey
            }
            if lhsMain != rhsMain {
                return lhsMain.localizedCaseInsensitiveCompare(rhsMain) == .orderedAscending
            }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }
        guard sorted != categories else { return false }
        categories = sorted
        save()
        return true
    }

    func deleteCategoriesAndItems(_ names: [String]) {
        createAutomaticBackup(reason: "before-category-delete")
        let categoriesToDelete = Set(names)
        categories.removeAll { categoriesToDelete.contains($0) }
        let deletedItemIDs = Set(items.filter { categoriesToDelete.contains($0.category) }.map(\.id))
        items.removeAll { categoriesToDelete.contains($0.category) }
        checkedCategories.subtract(categoriesToDelete)
        checkedItemIDs.subtract(deletedItemIDs)
        checkedItemQuantities = checkedItemQuantities.filter { !deletedItemIDs.contains($0.key) }
        removeCategoriesFromStorageBins(categoriesToDelete)
        save()
    }

    func renameCategory(_ oldName: String, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard oldName.caseInsensitiveCompare(trimmed) != .orderedSame else { return }
        guard !categories.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return }
        guard let index = categories.firstIndex(of: oldName) else { return }

        categories[index] = trimmed
        for itemIndex in items.indices where items[itemIndex].category == oldName {
            items[itemIndex].category = trimmed
        }
        renameCategoryInStorageBins(oldName, to: trimmed)
        if checkedCategories.remove(oldName) != nil {
            checkedCategories.insert(trimmed)
        }
        save()
    }

    func updateCategory(_ oldName: String, name newName: String, mainCategory: String) -> Bool {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMain = mainCategory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedMain.isEmpty else { return false }
        guard let index = categories.firstIndex(of: oldName) else { return false }
        if oldName.caseInsensitiveCompare(trimmedName) != .orderedSame,
           categories.contains(where: { $0.caseInsensitiveCompare(trimmedName) == .orderedSame }) {
            return false
        }

        categories[index] = trimmedName
        for itemIndex in items.indices where items[itemIndex].category == oldName {
            items[itemIndex].category = trimmedName
        }
        renameCategoryInStorageBins(oldName, to: trimmedName)
        categoryMainCategoryOverrides.removeValue(forKey: oldName)
        categoryMainCategoryOverrides[trimmedName] = trimmedMain
        if checkedCategories.remove(oldName) != nil {
            checkedCategories.insert(trimmedName)
        }
        save()
        return true
    }

    @discardableResult
    func moveCategory(_ category: String, toMainCategory mainCategory: String) -> Bool {
        let trimmedCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMainCategory = mainCategory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCategory.isEmpty, !trimmedMainCategory.isEmpty else { return false }
        guard let resolvedCategory = Self.resolvedCategoryName(trimmedCategory, categories: categories) else { return false }
        categoryMainCategoryOverrides[resolvedCategory] = trimmedMainCategory
        save()
        return true
    }

    @discardableResult
    func renameMainCategory(_ oldName: String, to newName: String) -> Bool {
        let trimmedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        guard oldName.caseInsensitiveCompare(trimmedName) != .orderedSame else { return true }

        let affectedCategories = categories.filter { mainCategory(for: $0) == oldName }
        guard !affectedCategories.isEmpty else { return false }

        for category in affectedCategories {
            categoryMainCategoryOverrides[category] = trimmedName
        }
        save()
        return true
    }

    func isCategoryChecked(_ category: String) -> Bool {
        checkedCategories.contains(category)
    }

    func setCategoryChecked(_ category: String, isChecked: Bool) {
        let categoryItems = items(for: category)
        let previousCheckedCategories = checkedCategories
        let previousCheckedItemIDs = checkedItemIDs
        let previousCheckedItemQuantities = checkedItemQuantities
        if isChecked {
            checkedCategories.insert(category)
            checkedItemIDs.formUnion(categoryItems.map(\.id))
            for item in categoryItems {
                checkedItemQuantities[item.id] = item.quantity
            }
        } else {
            checkedCategories.remove(category)
            checkedItemIDs.subtract(categoryItems.map(\.id))
            for item in categoryItems {
                checkedItemQuantities.removeValue(forKey: item.id)
            }
        }
        guard previousCheckedCategories != checkedCategories ||
            previousCheckedItemIDs != checkedItemIDs ||
            previousCheckedItemQuantities != checkedItemQuantities else { return }
        saveChecklistState()
    }

    func checkedQuantity(for item: InventoryItem) -> Int {
        min(max(0, checkedItemQuantities[item.id] ?? (checkedItemIDs.contains(item.id) ? item.quantity : 0)), item.quantity)
    }

    func isItemChecked(_ item: InventoryItem) -> Bool {
        checkedQuantity(for: item) >= item.quantity
    }

    func setItemChecked(_ item: InventoryItem, isChecked: Bool) {
        setCheckedQuantity(for: item, quantity: isChecked ? item.quantity : 0)
    }

    func setCheckedQuantity(for item: InventoryItem, quantity: Int) {
        let newCheckedQuantity = min(max(0, quantity), item.quantity)
        guard newCheckedQuantity != checkedQuantity(for: item) else { return }
        if newCheckedQuantity > 0 {
            checkedItemQuantities[item.id] = newCheckedQuantity
        } else {
            checkedItemQuantities.removeValue(forKey: item.id)
        }

        if newCheckedQuantity >= item.quantity {
            checkedItemIDs.insert(item.id)
        } else {
            checkedItemIDs.remove(item.id)
        }
        refreshCheckedCategoryState(for: item.category)
        saveChecklistState()
    }

    func items(for category: String) -> [InventoryItem] {
        sortedItemsByCategory()[category] ?? []
    }

    func sortedItemsByCategory() -> [String: [InventoryItem]] {
        if let sortedItemsByCategoryCache {
            return sortedItemsByCategoryCache
        }

        let grouped = Dictionary(grouping: items, by: \.category)
        let sorted = grouped.mapValues { categoryItems in
            guard let category = categoryItems.first?.category else { return categoryItems }
            return Self.sortedItems(categoryItems, in: category)
        }
        sortedItemsByCategoryCache = sorted
        return sorted
    }

    func recentItems(limit: Int = 30) -> [InventoryItem] {
        if recentItemsCache == nil {
            recentItemsCache = items.sorted { $0.timestamp > $1.timestamp }
        }
        return Array((recentItemsCache ?? []).prefix(limit))
    }

    func storageBinsByRecency() -> [StorageBin] {
        if let storageBinsByRecencyCache {
            return storageBinsByRecencyCache
        }

        let sorted = storageBins.sorted { $0.timestamp > $1.timestamp }
        storageBinsByRecencyCache = sorted
        return sorted
    }

    private func binsByCategory() -> [String: [StorageBin]] {
        if let binsByCategoryCache {
            return binsByCategoryCache
        }

        var grouped: [String: [StorageBin]] = [:]
        for bin in storageBins {
            for category in bin.categories {
                grouped[Self.cacheKey(for: category), default: []].append(bin)
            }
        }
        for category in grouped.keys {
            grouped[category]?.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        binsByCategoryCache = grouped
        return grouped
    }

    private static func sortedItems(_ categoryItems: [InventoryItem], in _: String) -> [InventoryItem] {
        return categoryItems.sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending }
    }

    private static func shouldSortByBrand(category: String) -> Bool {
        let lower = category.lowercased()
        return lower.contains("shoe") || lower.contains("sneaker") || lower.contains("sandal") ||
            lower.contains("slip-on") || lower.contains("sock")
    }

    private static func brandSortKey(for text: String) -> String {
        let lower = text.lowercased()
        if let brand = knownShoeAndSockBrands.first(where: { lower.contains($0) }) {
            return brand
        }
        return lower
    }

    static func isBookCategory(_ category: String) -> Bool {
        category.localizedCaseInsensitiveContains("book")
    }

    static func bookAuthorLine(from text: String) -> String? {
        guard let range = text.range(of: #"\s+by\s+.+$"#, options: [.regularExpression, .caseInsensitive]) else {
            return nil
        }
        let author = text[range]
            .replacingOccurrences(of: #"(?i)^\s*by\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return author.isEmpty ? nil : author
    }

    static func bookTitle(from text: String) -> String {
        guard let range = text.range(of: #"\s+by\s+.+$"#, options: [.regularExpression, .caseInsensitive]) else {
            return text
        }
        return text[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func bookAuthorSortKey(for text: String) -> String {
        guard let authorLine = bookAuthorLine(from: text) else {
            return text.lowercased()
        }
        return authorLine.lowercased()
    }

    private func refreshCheckedCategoryState(for category: String) {
        let categoryItems = items(for: category)
        if !categoryItems.isEmpty, categoryItems.allSatisfy({ checkedQuantity(for: $0) >= $0.quantity }) {
            checkedCategories.insert(category)
        } else {
            checkedCategories.remove(category)
        }
    }

    private func fullCheckedQuantities(from itemIDs: Set<UUID>) -> [UUID: Int] {
        var quantities: [UUID: Int] = [:]
        for item in items where itemIDs.contains(item.id) {
            quantities[item.id] = item.quantity
        }
        return quantities
    }

    private func sanitizedCheckedItemQuantities(_ quantities: [UUID: Int]) -> [UUID: Int] {
        var sanitized: [UUID: Int] = [:]
        for item in items {
            let checkedQuantity = min(max(0, quantities[item.id] ?? 0), item.quantity)
            if checkedQuantity > 0 {
                sanitized[item.id] = checkedQuantity
            }
        }
        return sanitized
    }

    private func normalizeLoadedInventoryIfNeeded() {
        guard UserDefaults.standard.integer(forKey: normalizationVersionKey) < Self.currentNormalizationVersion else { return }
        defer {
            UserDefaults.standard.set(Self.currentNormalizationVersion, forKey: normalizationVersionKey)
        }

        let normalizedItems = items.map { item -> InventoryItem in
            var normalized = item
            normalized.category = Self.normalizedCategoryName(item.category)
            normalized.text = Self.normalizedItemName(item.text, category: normalized.category)
            return normalized
        }
        let normalizedCategories = categories.map(Self.normalizedCategoryName)
        var normalizedOverrides: [String: String] = [:]
        for (category, mainCategory) in categoryMainCategoryOverrides {
            normalizedOverrides[Self.normalizedCategoryName(category)] = Self.normalizedCategoryName(mainCategory)
        }
        let normalizedCheckedCategories = Set(checkedCategories.map(Self.normalizedCategoryName))
        guard normalizedItems != items ||
            normalizedCategories != categories ||
            normalizedOverrides != categoryMainCategoryOverrides ||
            normalizedCheckedCategories != checkedCategories else { return }

        createAutomaticBackup(reason: "before-normalize")
        items = normalizedItems
        categories = Self.normalizedCategories(normalizedCategories + normalizedItems.map(\.category))
        categoryMainCategoryOverrides = normalizedOverrides
        checkedCategories = normalizedCheckedCategories.intersection(Set(categories))
        save()
    }

    private static let knownShoeAndSockBrands = [
        "adidas", "nike", "vans", "sanuk", "sanuks", "crocs", "birkenstock", "converse", "reebok",
        "new balance", "puma", "asics", "brooks", "hoka", "on cloud", "dr. martens", "doc martens",
        "timberland", "ugg", "teva", "chaco", "sorel", "clarks", "skechers", "fila", "under armour",
        "onitsuka tiger", "stance", "bombas", "hanes", "fruit of the loom", "gold toe", "uniqlo", "nike sb"
    ]

    nonisolated private static func normalizedCategoryName(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"\s+\band\b\s+"#, with: " & ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func mainCategory(for category: String) -> String {
        if let override = categoryMainCategoryOverrides[category] {
            return override
        }
        return Self.mainCategoryMap[category] ?? "Other"
    }

    var mainCategoryOptions: [String] {
        if let mainCategoryOptionsCache {
            return mainCategoryOptionsCache
        }

        let options = Set(Self.defaultMainCategories + categoryMainCategoryOverrides.values)
        let sorted = Self.sortedMainCategories(Array(options))
        mainCategoryOptionsCache = sorted
        return sorted
    }

    func mainCategories(for categories: [String]) -> [String] {
        Self.sortedMainCategories(Array(Set(categories.map { mainCategory(for: $0) })))
    }

    private func categoriesByMainCategory() -> [String: [String]] {
        if let categoriesByMainCategoryCache {
            return categoriesByMainCategoryCache
        }

        let grouped = categoriesByMainCategory(from: categories)
        categoriesByMainCategoryCache = grouped
        return grouped
    }

    private func categoriesByMainCategory(from categories: [String]) -> [String: [String]] {
        var grouped: [String: [String]] = [:]
        for category in categories {
            grouped[mainCategory(for: category), default: []].append(category)
        }
        for mainCategory in grouped.keys {
            grouped[mainCategory]?.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
        return grouped
    }

    private static func sortedMainCategories(_ categories: [String]) -> [String] {
        categories.sorted { lhs, rhs in
            let lhsKey = mainCategorySortKey(lhs)
            let rhsKey = mainCategorySortKey(rhs)
            if lhsKey == rhsKey {
                return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
            }
            return lhsKey < rhsKey
        }
    }

    private static func mainCategorySortKey(_ category: String) -> Int {
        let lower = category.lowercased()
        if lower.contains("cloth") || lower.contains("linen") || lower.contains("apparel") {
            return 0
        }
        if lower.contains("shoe") || lower.contains("sneaker") {
            return 1
        }
        if lower.contains("bed") || lower.contains("pillow") {
            return 2
        }
        if lower.contains("health") || lower.contains("beauty") || lower.contains("bath") {
            return 3
        }
        if lower.contains("kitchen") || lower.contains("food") {
            return 4
        }
        if lower.contains("home") || lower.contains("storage") {
            return 5
        }
        if lower.contains("clean") || lower.contains("utility") {
            return 6
        }
        if lower.contains("bag") || lower.contains("travel") {
            return 7
        }
        if lower.contains("sport") || lower.contains("outdoor") {
            return 8
        }
        if lower.contains("tech") || lower.contains("media") {
            return 9
        }
        if lower.contains("music") || lower.contains("instrument") {
            return 10
        }
        if lower.contains("office") || lower.contains("art") {
            return 11
        }
        if lower.contains("decor") || lower.contains("collect") {
            return 12
        }
        if lower.contains("document") || lower.contains("keepsake") {
            return 13
        }
        if lower == "other" {
            return 999
        }
        return 998
    }

    func categories(in mainCategory: String, from categories: [String]? = nil) -> [String] {
        if categories == nil {
            return categoriesByMainCategory()[mainCategory] ?? []
        }

        return categoriesByMainCategory(from: categories ?? self.categories)[mainCategory] ?? []
    }

    func totalQuantity(for mainCategory: String, in categories: [String]? = nil) -> Int {
        let categorySet = Set(self.categories(in: mainCategory, from: categories))
        return items
            .filter { categorySet.contains($0.category) }
            .reduce(0) { $0 + $1.quantity }
    }

    var totalQuantity: Int {
        items.reduce(0) { $0 + $1.quantity }
    }

    func backupData(clothingMetadata: [UUID: ClothingGalleryMetadata] = [:]) throws -> Data {
        let itemIDs = Set(items.map(\.id))
        let exportableClothingMetadata = clothingMetadata.filter { itemIDs.contains($0.key) && $0.value.hasValues }
        let backup = InventoryBackup(
            version: Self.currentSeedVersion,
            exportedAt: Date(),
            categories: categories,
            items: items,
            categoryMainCategoryOverrides: categoryMainCategoryOverrides,
            checkedCategories: checkedCategories,
            checkedItemIDs: checkedItemIDs,
            checkedItemQuantities: checkedItemQuantities,
            clothingMetadata: exportableClothingMetadata.isEmpty ? nil : exportableClothingMetadata,
            storageBins: storageBins.isEmpty ? nil : storageBins
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(backup)
    }

    func importBackupData(_ data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(InventoryBackup.self, from: data)
        createAutomaticBackup(reason: "before-import")
        let normalizedBackupItems = Self.normalizedItems(backup.items)
        let itemCategories = normalizedBackupItems.map(\.category)

        categories = Self.normalizedImportedCategories(backup.categories, itemCategories: itemCategories)
        items = normalizedBackupItems
        let importedCategorySet = Set(categories)
        categoryMainCategoryOverrides = backup.categoryMainCategoryOverrides.filter { importedCategorySet.contains($0.key) }
        checkedCategories = backup.checkedCategories.intersection(importedCategorySet)
        checkedItemIDs = (backup.checkedItemIDs ?? []).intersection(Set(items.map(\.id)))
        checkedItemQuantities = sanitizedCheckedItemQuantities(backup.checkedItemQuantities ?? [:])
        if checkedItemQuantities.isEmpty {
            checkedItemQuantities = fullCheckedQuantities(from: checkedItemIDs)
        }
        storageBins = sanitizedStorageBins(backup.storageBins ?? [])
        save()
        saveStorageBinsToUserDefaults()
        UserDefaults.standard.set(Self.currentSeedVersion, forKey: seedVersionKey)
    }

    private func createLaunchBackupIfNeeded() {
        let now = Date()
        if let lastBackupDate = UserDefaults.standard.object(forKey: lastLaunchBackupDateKey) as? Date,
           now.timeIntervalSince(lastBackupDate) < 6 * 60 * 60 {
            return
        }

        createAutomaticBackup(reason: "launch")
        UserDefaults.standard.set(now, forKey: lastLaunchBackupDateKey)
    }

    private func createAutomaticBackup(reason: String) {
        guard let directoryURL = automaticBackupDirectoryURL else { return }

        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let backupURL = directoryURL.appendingPathComponent(automaticBackupFileName(reason: reason))
            try backupData().write(to: backupURL, options: [.atomic])
            pruneAutomaticBackups(in: directoryURL)
        } catch {
            // Backups should never block normal inventory use.
        }
    }

    private var automaticBackupDirectoryURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(automaticBackupDirectoryName, isDirectory: true)
    }

    private func automaticBackupFileName(reason: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let safeReason = reason
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        return "Packed Backup \(formatter.string(from: Date())) \(safeReason).json"
    }

    private func pruneAutomaticBackups(in directoryURL: URL) {
        let backupFiles = (try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let sortedBackupFiles = backupFiles
            .filter { $0.pathExtension == "json" }
            .sorted { lhs, rhs in
                let lhsDate = (try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let rhsDate = (try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return lhsDate > rhsDate
            }

        for backupURL in sortedBackupFiles.dropFirst(maximumAutomaticBackupCount) {
            try? FileManager.default.removeItem(at: backupURL)
        }
    }

    private func save() {
        guard let modelContext else {
            saveLegacyUserDefaults()
            return
        }

        do {
            let existingStates = try modelContext.fetch(FetchDescriptor<StoredInventoryState>())
            for state in existingStates {
                modelContext.delete(state)
            }

            let existingItems = try modelContext.fetch(FetchDescriptor<StoredInventoryItem>())
            for item in existingItems {
                modelContext.delete(item)
            }

            modelContext.insert(
                StoredInventoryState(
                    categories: categories,
                    categoryMainCategoryOverrides: categoryMainCategoryOverrides,
                    checkedCategories: checkedCategories,
                    seedVersion: Self.currentSeedVersion
                )
            )
            for item in items {
                modelContext.insert(StoredInventoryItem(item: item))
            }
            try modelContext.save()
            saveCheckedItemIDsToUserDefaults()
        } catch {
            saveLegacyUserDefaults()
        }
    }

    private func saveItem(_ item: InventoryItem) {
        guard let modelContext else {
            saveLegacyUserDefaults()
            return
        }

        do {
            let itemID = item.id
            var descriptor = FetchDescriptor<StoredInventoryItem>(
                predicate: #Predicate { storedItem in
                    storedItem.id == itemID
                }
            )
            descriptor.fetchLimit = 1

            if let storedItem = try modelContext.fetch(descriptor).first {
                storedItem.text = item.text
                storedItem.category = item.category
                storedItem.timestamp = item.timestamp
                storedItem.quantity = item.quantity
                storedItem.imageData = item.imageData
            } else {
                modelContext.insert(StoredInventoryItem(item: item))
            }

            try modelContext.save()
            saveCheckedItemIDsToUserDefaults()
        } catch {
            saveLegacyUserDefaults()
        }
    }

    private func saveLegacyUserDefaults() {
        if let data = try? JSONEncoder().encode(categories) {
            UserDefaults.standard.set(data, forKey: categoriesKey)
        }
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: itemsKey)
        }
        if let data = try? JSONEncoder().encode(categoryMainCategoryOverrides) {
            UserDefaults.standard.set(data, forKey: categoryMainCategoryOverridesKey)
        }
        if let data = try? JSONEncoder().encode(checkedCategories) {
            UserDefaults.standard.set(data, forKey: checkedCategoriesKey)
        }
        saveCheckedItemIDsToUserDefaults()
        saveStorageBinsToUserDefaults()
    }

    private func loadCheckedItemIDsFromUserDefaults() {
        if let data = UserDefaults.standard.data(forKey: checkedItemIDsKey),
           let decoded = try? JSONDecoder().decode(Set<UUID>.self, from: data) {
            checkedItemIDs = decoded.intersection(Set(items.map(\.id)))
        } else {
            checkedItemIDs = []
        }

        if let data = UserDefaults.standard.data(forKey: checkedItemQuantitiesKey),
           let decoded = try? JSONDecoder().decode([UUID: Int].self, from: data) {
            checkedItemQuantities = sanitizedCheckedItemQuantities(decoded)
        } else {
            checkedItemQuantities = fullCheckedQuantities(from: checkedItemIDs)
        }

        checkedCategories = []
        for category in categories {
            refreshCheckedCategoryState(for: category)
        }
    }

    private func saveCheckedItemIDsToUserDefaults() {
        if let data = try? JSONEncoder().encode(checkedCategories) {
            UserDefaults.standard.set(data, forKey: checkedCategoriesKey)
        }
        if let data = try? JSONEncoder().encode(checkedItemIDs) {
            UserDefaults.standard.set(data, forKey: checkedItemIDsKey)
        }
        if let data = try? JSONEncoder().encode(checkedItemQuantities) {
            UserDefaults.standard.set(data, forKey: checkedItemQuantitiesKey)
        }
    }

    private func saveChecklistState() {
        saveCheckedItemIDsToUserDefaults()
    }

    private func loadStorageBinsFromUserDefaults() {
        guard let data = UserDefaults.standard.data(forKey: storageBinsKey),
              let decoded = try? JSONDecoder().decode([StorageBin].self, from: data) else {
            storageBins = []
            return
        }
        storageBins = sanitizedStorageBins(decoded)
    }

    private func saveStorageBinsToUserDefaults() {
        if let data = try? JSONEncoder().encode(storageBins) {
            UserDefaults.standard.set(data, forKey: storageBinsKey)
        }
    }

    private func sanitizedStorageBins(_ bins: [StorageBin]) -> [StorageBin] {
        bins.map { bin in
            StorageBin(
                id: bin.id,
                name: bin.name,
                location: bin.location,
                imageData: bin.imageData,
                categories: normalizedBinCategories(bin.categories),
                categoryPhotos: normalizedBinCategoryPhotos(bin.categoryPhotos, categories: normalizedBinCategories(bin.categories)),
                timestamp: bin.timestamp
            )
        }
        .filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .sorted { $0.timestamp > $1.timestamp }
    }

    private func renameCategoryInStorageBins(_ oldName: String, to newName: String) {
        var didChange = false
        for index in storageBins.indices {
            let updatedCategories = storageBins[index].categories.map { category in
                category == oldName ? newName : category
            }
            if updatedCategories != storageBins[index].categories {
                storageBins[index].categories = normalizedBinCategories(updatedCategories)
                if let photos = storageBins[index].categoryPhotos.removeValue(forKey: oldName) {
                    storageBins[index].categoryPhotos[newName] = photos
                }
                storageBins[index].categoryPhotos = normalizedBinCategoryPhotos(
                    storageBins[index].categoryPhotos,
                    categories: storageBins[index].categories
                )
                didChange = true
            }
        }
        if didChange {
            saveStorageBinsToUserDefaults()
        }
    }

    private func removeCategoryFromStorageBins(_ category: String) {
        removeCategoriesFromStorageBins(Set([category]))
    }

    private func removeCategoriesFromStorageBins(_ categoriesToRemove: Set<String>) {
        guard !categoriesToRemove.isEmpty else { return }
        var didChange = false
        for index in storageBins.indices {
            let updatedCategories = storageBins[index].categories.filter { !categoriesToRemove.contains($0) }
            if updatedCategories != storageBins[index].categories {
                storageBins[index].categories = updatedCategories
                for category in categoriesToRemove {
                    storageBins[index].categoryPhotos.removeValue(forKey: category)
                }
                didChange = true
            }
        }
        if didChange {
            saveStorageBinsToUserDefaults()
        }
    }

    private func loadFromSwiftData() -> Bool {
        guard let modelContext else { return false }

        do {
            let states = try modelContext.fetch(FetchDescriptor<StoredInventoryState>())
            guard let state = states.first else { return false }
            let storedItems = try modelContext.fetch(FetchDescriptor<StoredInventoryItem>())

            categories = state.categories
            items = storedItems.map(\.inventoryItem)
            categoryMainCategoryOverrides = state.categoryMainCategoryOverrides
            checkedCategories = state.checkedCategories
            if state.seedVersion < Self.currentSeedVersion {
                save()
            }
            return true
        } catch {
            return false
        }
    }

    private static func itemKey(text: String, category: String) -> String {
        "\(category.lowercased())|\(text.lowercased())"
    }

    private static func normalizedCategories(_ categories: [String]) -> [String] {
        var result: [String] = []
        for category in categories {
            let normalized = categoryRenameMap[category] ?? category
            if !removedCategories.contains(normalized),
               !result.contains(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                result.append(normalized)
            }
        }
        return result
    }

    private static func normalizedImportedCategories(_ backupCategories: [String], itemCategories: [String]) -> [String] {
        let normalizedItemCategories = Set(normalizedCategories(itemCategories).map { $0.lowercased() })
        let normalizedDefaultCategories = Set(normalizedCategories(defaultCategories).map { $0.lowercased() })
        var result = normalizedCategories(itemCategories)

        for category in backupCategories {
            let normalized = categoryRenameMap[category] ?? category
            let key = normalized.lowercased()
            let hasItems = normalizedItemCategories.contains(key)
            let isOldSeedCategory = normalizedDefaultCategories.contains(key)
            guard hasItems || !isOldSeedCategory else { continue }
            if !removedCategories.contains(normalized),
               !result.contains(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                result.append(normalized)
            }
        }

        return result
    }

    private static func normalizedItems(_ items: [InventoryItem]) -> [InventoryItem] {
        var normalized: [InventoryItem] = []
        var itemIndexesByKey: [String: Int] = [:]

        for item in items {
            let cleanedText = normalizedText(item.text)

            let category = recategorizedCategory(for: cleanedText, originalCategory: item.category)
            let displayText = normalizedItemName(cleanedText, category: category)
            let normalizedItem = InventoryItem(
                id: item.id,
                text: displayText,
                category: category,
                timestamp: item.timestamp,
                quantity: item.quantity,
                imageData: item.imageData
            )
            let key = itemKey(text: normalizedItem.text, category: normalizedItem.category)
            if let existingIndex = itemIndexesByKey[key] {
                normalized[existingIndex].quantity += normalizedItem.quantity
                normalized[existingIndex].timestamp = max(normalized[existingIndex].timestamp, normalizedItem.timestamp)
                if normalized[existingIndex].imageData == nil {
                    normalized[existingIndex].imageData = normalizedItem.imageData
                }
            } else {
                itemIndexesByKey[key] = normalized.count
                normalized.append(normalizedItem)
            }
        }

        return normalized
    }

    private static func normalizedText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "exp 2028", with: "expires 2028")
            .replacingOccurrences(of: "exp 05/26", with: "expires May 2026")
            .replacingOccurrences(of: "exp 06/26 ; exp 09/27", with: "expires June 2026 and September 2027")
            .replacingOccurrences(of: "exp 12/27", with: "expires December 2027")
            .replacingOccurrences(of: "exp 07/27", with: "expires July 2027")
            .replacingOccurrences(of: "exp 02/27", with: "expires February 2027")
            .replacingOccurrences(of: "exp 12/28", with: "expires December 2028")
            .replacingOccurrences(of: "(07/26)", with: "expires July 2026")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func recategorizedCategory(for text: String, originalCategory: String) -> String {
        let lower = text.lowercased()

        if originalCategory == "Canvas Totes & Grocery/Drawstring Bags" {
            return lower.contains("grocery") || lower.contains("freezer") || lower.contains("target") || lower.contains("lidl") || lower.contains("bónus") || lower.contains("potato")
                ? "Grocery Bags"
                : "Canvas Totes & Drawstring Bags"
        }

        if originalCategory == "Towels, Robes & Cold Weather Wear" {
            return lower.contains("scarf") || lower.contains("head cover") ? "Cold Weather Wear" : "Towels & Robes"
        }

        if originalCategory == "Bedding & Linens" {
            if lower.contains("pillowcase") {
                return "Pillowcases"
            }
            if lower.contains("full") || lower.contains("queen") || lower.contains("king") {
                return "Full & Queen Bedding"
            }
            return "Twin Bedding & Linens"
        }

        if originalCategory == "Guitars & String Instruments" {
            if lower.contains("amp") || lower.contains("foot pedal") || lower.contains("key holder") {
                return "Amps & Amp Accessories"
            }
            if lower.contains("guitar") {
                if lower.contains("fender sonoran") ||
                    lower.contains("fender dreadnought") ||
                    lower.contains("fender tele") ||
                    lower.contains("martin mini") ||
                    lower.contains("acoustic guitar electric addition") ||
                    lower.contains("hardcase") {
                    return "Guitars"
                }
                return "Guitar Accessories"
            }
            if lower.contains("capo") || lower.contains("pick") || lower.contains("strings") ||
                lower.contains("tuner") || lower.contains("jack") || lower.contains("wall mount") {
                return "Guitar Accessories"
            }
            return "Guitar Accessories"
        }

        if originalCategory == "Tennis, Golf & Water Recreation" {
            if lower.contains("tennis") || lower.contains("babolat") {
                return "Tennis"
            }
            if lower.contains("golf") {
                return "Golf"
            }
            return "Misc Sports"
        }

        if originalCategory == "Water Bottles & Drinkware" {
            return "Kitchenware"
        }

        if originalCategory == "Tools, Utility Blades & Pocket Knives" {
            return "Tools, Utility Blades & Hardware"
        }

        if lower.contains("suction cup corner basket") || lower.contains("triple hook suction cup") {
            return "Bathroom Storage & Hooks"
        }

        if lower.contains("9inch storage tray") {
            return "Large Totes, Hard Cases & Shelving"
        }

        if lower.contains("bonnaroo bracelets") {
            return "Fine Jewelry & Keepsakes"
        }

        if guestToiletryNames.contains(lower) {
            return "Guest Toiletries"
        }

        return categoryRenameMap[originalCategory] ?? originalCategory
    }

    private static let categoryRenameMap: [String: String] = [
        "Canvas Totes & Grocery/Drawstring Bags": "Canvas Totes & Drawstring Bags",
        "Towels, Robes & Cold Weather Wear": "Towels & Robes",
        "Bedding & Linens": "Twin Bedding & Linens",
        "Water Bottles & Drinkware": "Kitchenware",
        "Tools, Utility Blades & Pocket Knives": "Tools, Utility Blades & Hardware"
    ]

    private static let removedCategories: Set<String> = [
        "Water Bottles & Drinkware"
    ]

    private static let guestToiletryNames: Set<String> = [
        "mini square toothbrushes",
        "disposable tongue scrape",
        "qatar toothbrush",
        "misc toothbrush",
        "5ml toothpaste",
        "20ml mini mouthwash",
        "hotel brush/comb",
        "qatar shaving stick",
        "hotel shower cap",
        "20ml diptyque conditioner",
        "20ml diptyque lotion"
    ]

    private static func updateCategoryCommands(from text: String, categories: [String]) -> [(item: String, category: String, quantity: Int?)] {
        let pattern = #"\bupdate\s+(.+?)\s+add\s+(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges >= 3 else {
            return []
        }

        let categoryText = nsText.substring(with: match.range(at: 1))
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        guard !categoryText.isEmpty else { return [] }

        let itemsText = nsText.substring(with: match.range(at: 2))
        return splitUpdatedItems(from: itemsText).map { itemText in
            let parsed = itemAndQuantity(from: itemText)
            return (item: parsed.item, category: categoryText, quantity: parsed.quantity)
        }
    }

    private static func addCommands(from text: String) -> [(item: String, category: String, quantity: Int?)] {
        let pattern = #"\badd\s+(.+?)\s+to\s+(.+?)(?:\s+category)?(?=(?:[,.;]\s*)?(?:and\s+)?add\b|$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges >= 3 else { return nil }
            let item = nsText.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let category = nsText.substring(with: match.range(at: 2))
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            guard !item.isEmpty, !category.isEmpty else { return nil }
            let parsed = itemAndQuantity(from: item)
            return (parsed.item, category, parsed.quantity)
        }
    }

    private static func addOnlyCommands(from text: String) -> [(item: String, quantity: Int?)] {
        let pattern = #"\badd\s+(.+?)(?=(?:[,.;]\s*)?(?:and\s+)?add\b|$)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        return regex.matches(in: text, range: range).compactMap { match in
            guard match.numberOfRanges >= 2 else { return nil }
            let item = nsText.substring(with: match.range(at: 1))
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            guard !item.isEmpty else { return nil }
            return itemAndQuantity(from: item)
        }
    }

    private static func splitUpdatedItems(from text: String) -> [String] {
        text
            .replacingOccurrences(of: #"\s+(?:and|&)\s+"#, with: "|", options: [.regularExpression, .caseInsensitive])
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)) }
            .filter { !$0.isEmpty }
    }

    private static func itemAndQuantity(from text: String) -> (item: String, quantity: Int?) {
        let trimmed = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        if let digitMatch = quantityMatch(in: trimmed, pattern: #"^(\d+)\s+(?:of\s+)?(.+)$"#) {
            return digitMatch
        }

        let words = trimmed.split(separator: " ").map(String.init)
        guard words.count > 1 else {
            return (trimmed, nil)
        }

        if let ofIndex = words.firstIndex(where: { $0.caseInsensitiveCompare("of") == .orderedSame }),
           ofIndex > 0,
           ofIndex < words.index(before: words.endIndex),
           let quantity = spokenNumberValue(words[0..<ofIndex]) {
            let item = words[words.index(after: ofIndex)...].joined(separator: " ")
            return (item, quantity)
        }

        for endIndex in stride(from: min(4, words.count - 1), through: 1, by: -1) {
            let quantityWords = words[0..<endIndex]
            guard let quantity = spokenNumberValue(quantityWords) else { continue }
            let itemStart = endIndex
            guard itemStart < words.count else { continue }
            let item = words[itemStart...].joined(separator: " ")
            return (item, quantity)
        }

        return (trimmed, nil)
    }

    private static func quantityMatch(in text: String, pattern: String) -> (item: String, quantity: Int?)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 else {
            return nil
        }

        let quantityText = nsText.substring(with: match.range(at: 1))
        let item = nsText.substring(with: match.range(at: 2))
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        guard let quantity = Int(quantityText), !item.isEmpty else {
            return nil
        }
        return (item, quantity)
    }

    private static func spokenNumberValue<S: Sequence>(_ words: S) -> Int? where S.Element == String {
        var total = 0
        var current = 0
        var foundNumber = false

        for rawWord in words {
            let word = rawWord
                .lowercased()
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            if word == "and" {
                continue
            }
            if let value = smallNumberWords[word] {
                current += value
                foundNumber = true
            } else if let value = tensNumberWords[word] {
                current += value
                foundNumber = true
            } else if word == "hundred", current > 0 {
                current *= 100
                foundNumber = true
            } else {
                return nil
            }
        }

        total += current
        return foundNumber && total > 0 ? total : nil
    }

    private static func normalizedItemName(_ text: String, category: String) -> String {
        let cleaned = normalizedMeasurements(
            in: text
                .replacingOccurrences(of: #"\s+\band\b\s+"#, with: " & ", options: [.regularExpression, .caseInsensitive])
        )
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        let lowerCategory = category.lowercased()
        let lower = cleaned.lowercased()

        if lowerCategory.contains("sock") || lower.hasSuffix("socks") || lower.hasSuffix("sock") {
            return capitalizedItemName(normalizedSockName(cleaned))
        }

        if lowerCategory.contains("storage media") || lowerCategory.contains("usb") || lowerCategory.contains("hub") {
            return capitalizedItemName(normalizedStorageMediaName(cleaned))
        }

        if lowerCategory.contains("charging") || lowerCategory.contains("power") ||
            lower.contains("power strip") || lower.contains("extension cord") ||
            lower.contains("wall tap") || lower.contains("travel adapter") {
            return capitalizedItemName(normalizedPowerName(cleaned))
        }

        return capitalizedItemName(cleaned)
    }

    private static func normalizedSockName(_ text: String) -> String {
        let lower = text.lowercased()
        let lengths = ["hidden", "ankle", "short", "medium", "crew", "long"]
        let colors = [
            "white", "black", "grey", "gray", "blue", "orange", "pink", "purple",
            "red", "green", "brown", "pastel", "coloured", "colored", "multi colour",
            "multi color", "striped", "tie dye", "tye dye"
        ]
        let rawWords = lower.split(separator: " ").map(String.init)
        var remainingWords = rawWords.filter { $0 != "sock" && $0 != "socks" }
        let length = lengths.first { remainingWords.contains($0) }
        if let length {
            remainingWords.removeAll { $0 == length }
        }

        var selectedColors: [String] = []
        for color in colors {
            let colorWords = color.split(separator: " ").map(String.init)
            if colorWords.count == 1 {
                if remainingWords.contains(color) {
                    selectedColors.append(color)
                    remainingWords.removeAll { $0 == color }
                }
            } else if containsWords(colorWords, in: remainingWords) {
                selectedColors.append(color)
                removeWords(colorWords, from: &remainingWords)
            }
        }

        var parts: [String] = []
        if let length {
            parts.append(length)
        }
        parts.append(contentsOf: selectedColors)
        if !remainingWords.isEmpty {
            parts.append(remainingWords.joined(separator: " "))
        }
        parts.append("socks")
        return parts.joined(separator: " ")
    }

    private static func containsWords(_ words: [String], in source: [String]) -> Bool {
        guard words.count <= source.count else { return false }
        for startIndex in 0...(source.count - words.count) {
            if Array(source[startIndex..<(startIndex + words.count)]) == words {
                return true
            }
        }
        return false
    }

    private static func removeWords(_ words: [String], from source: inout [String]) {
        guard words.count <= source.count else { return }
        for startIndex in (0...(source.count - words.count)).reversed() {
            if Array(source[startIndex..<(startIndex + words.count)]) == words {
                source.removeSubrange(startIndex..<(startIndex + words.count))
                return
            }
        }
    }

    private static func normalizedStorageMediaName(_ text: String) -> String {
        let lower = text.lowercased()
        guard let capacityRange = text.range(of: #"\b\d+\s*(?:gb|tb|mb)\b"#, options: [.regularExpression, .caseInsensitive]) else {
            return text
        }

        let capacity = String(text[capacityRange])
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
        var remainder = text
        remainder.removeSubrange(capacityRange)
        remainder = remainder
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))

        if lower.contains("sd card") {
            return "SD card \(capacity)"
        }
        if lower.contains("usb/usb-c") {
            return "USB/USB-C drive \(capacity)"
        }
        if lower.contains("usb-c") && lower.contains("drive") {
            return "USB-C drive \(capacity)"
        }
        if lower.contains("usb") && lower.contains("drive") {
            return "USB drive \(capacity)"
        }
        if !remainder.isEmpty {
            return "\(remainder) \(capacity)"
        }
        return text
    }

    private static func normalizedPowerName(_ text: String) -> String {
        let lower = text.lowercased()
        let identifiers = ["travel adapter", "power strip", "extension cord", "wall tap", "surge protector"]
        guard let identifier = identifiers.first(where: { lower.contains($0) }) else {
            return text
        }

        var remainder = lower
            .replacingOccurrences(of: identifier, with: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))

        if identifier == "travel adapter" {
            remainder = remainder
                .replacingOccurrences(of: "adapter", with: "")
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        }

        return remainder.isEmpty ? identifier : "\(identifier) \(remainder)"
    }

    private static func capitalizedItemName(_ text: String) -> String {
        let protectedWords: [String: String] = [
            "sd": "SD", "usb": "USB", "usb-c": "USB-C", "usb/usb-c": "USB/USB-C",
            "gb": "GB", "tb": "TB", "mb": "MB", "ssa": "SSA", "uk": "UK", "eu": "EU",
            "au": "AU", "us": "US", "ac": "AC", "dc": "DC", "ikea": "IKEA",
            "ml": "ml", "oz": "oz", "fl": "fl", "lb": "lb", "lbs": "lb"
        ]
        let words = text.split(separator: " ").map { word -> String in
            let raw = String(word)
            let lowered = raw.lowercased()
            if let protected = protectedWords[lowered] {
                return protected
            }
            let letters = raw.filter(\.isLetter)
            if letters.count > 1, letters.allSatisfy(\.isUppercase) {
                return raw
            }
            if raw.range(of: #"\d+(?:GB|TB|MB)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
                return raw.uppercased()
            }
            return raw.prefix(1).uppercased() + raw.dropFirst().lowercased()
        }
        return words.joined(separator: " ")
    }

    private static func normalizedMeasurements(in text: String) -> String {
        var working = text
            .replacingOccurrences(of: #"(?i)\bfluid ounces?\b"#, with: "fl oz", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bfl\.?\s*ounces?\b"#, with: "fl oz", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bpounds?\b"#, with: "lb", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\blbs?\b"#, with: "lb", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bmilliliters?\b"#, with: "ml", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bounces?\b"#, with: "oz", options: .regularExpression)

        let pattern = #"(?i)\b(\d+(?:\.\d+)?)\s*(fl\s*oz|ml|oz|lb)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return working }
        let nsWorking = working as NSString
        let matches = regex.matches(in: working, range: NSRange(location: 0, length: nsWorking.length)).reversed()
        var measurements: [String] = []
        for match in matches {
            guard match.numberOfRanges == 3 else { continue }
            let amount = nsWorking.substring(with: match.range(at: 1))
            let unit = nsWorking.substring(with: match.range(at: 2))
                .lowercased()
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            measurements.insert("\(amount) \(unit)", at: 0)
            working = (working as NSString).replacingCharacters(in: match.range, with: "")
        }

        working = working
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        guard !measurements.isEmpty else { return working }
        return ([working] + measurements).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func resolvedCategoryName(_ spokenCategory: String, categories: [String]) -> String? {
        let trimmed = spokenCategory.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        if let exact = categories.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }

        let spokenTokens = tokens(in: trimmed)
        if let tokenMatch = categories.first(where: { category in
            let categoryTokens = tokens(in: category)
            return !spokenTokens.isEmpty && spokenTokens.isSubset(of: categoryTokens)
        }) {
            return tokenMatch
        }

        let scoredCategories = categories.compactMap { category -> (category: String, score: Int)? in
            let categoryTokens = tokens(in: category)
            let score = spokenTokens.intersection(categoryTokens).count
            return score > 0 ? (category, score) : nil
        }
        return scoredCategories.sorted { lhs, rhs in
            if lhs.score == rhs.score {
                return lhs.category.localizedCaseInsensitiveCompare(rhs.category) == .orderedAscending
            }
            return lhs.score > rhs.score
        }.first?.category
    }

    private static func tokens(in text: String) -> Set<String> {
        let separators = CharacterSet.alphanumerics.inverted
        return Set(
            text.lowercased()
                .components(separatedBy: separators)
                .filter { $0.count > 2 && !ignoredTokens.contains($0) }
        )
    }

    private static func containsKeyword(_ keyword: String, in lowercasedText: String) -> Bool {
        let keywordWords = words(in: keyword)
        guard !keywordWords.isEmpty else { return false }

        let textWords = words(in: lowercasedText)
        guard keywordWords.count <= textWords.count else { return false }

        if keywordWords.count == 1 {
            let keyword = keywordWords[0]
            return textWords.contains(keyword) || textWords.contains("\(keyword)s")
        }

        for startIndex in 0...(textWords.count - keywordWords.count) {
            if Array(textWords[startIndex..<(startIndex + keywordWords.count)]) == keywordWords {
                return true
            }
        }
        return false
    }

    private static func words(in text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static let ignoredTokens: Set<String> = [
        "and", "the", "with", "for", "from", "bag", "bags", "misc", "mini", "small", "long", "white", "black",
        "blue", "pink", "green", "red", "brown", "grey", "gray"
    ]

    private static let smallNumberWords: [String: Int] = [
        "a": 1,
        "an": 1,
        "one": 1,
        "two": 2,
        "three": 3,
        "four": 4,
        "five": 5,
        "six": 6,
        "seven": 7,
        "eight": 8,
        "nine": 9,
        "ten": 10,
        "eleven": 11,
        "twelve": 12,
        "thirteen": 13,
        "fourteen": 14,
        "fifteen": 15,
        "sixteen": 16,
        "seventeen": 17,
        "eighteen": 18,
        "nineteen": 19
    ]

    private static let tensNumberWords: [String: Int] = [
        "twenty": 20,
        "thirty": 30,
        "forty": 40,
        "fourty": 40,
        "fifty": 50,
        "sixty": 60,
        "seventy": 70,
        "eighty": 80,
        "ninety": 90
    ]
}
