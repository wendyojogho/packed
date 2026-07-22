//
//  ContentView.swift
//  Packed
//
//  Created by Wendy Ojogho on 7/7/26.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum PackedTab: Hashable {
    case mic
    case ask
    case contents
    case recent
    case bins
    case inventory
}

private enum ManageSection: Hashable {
    case backups
    case settings
    case cleanup
    case sorting
}

private struct InventoryViewSnapshot {
    var visibleCategories: [String]
    var mainCategories: [String]
    var subcategoriesByMainCategory: [String: [String]]
    var displayedItemsByCategory: [String: [InventoryItem]]
    var progressByCategory: [String: (checked: Int, total: Int)]
    var progressByMainCategory: [String: (checked: Int, total: Int)]
}

private struct ClothingGalleryPresentation: Identifiable {
    let category: String?
    let itemID: UUID?

    var id: String {
        [category ?? "all-clothing", itemID?.uuidString ?? "first"].joined(separator: "-")
    }
}

private struct BinEditorPresentation: Identifiable {
    let bin: StorageBin?

    var id: String {
        bin?.id.uuidString ?? "new-bin"
    }
}

private struct CategoryBinsPresentation: Identifiable {
    let category: String

    var id: String { category }
}

private struct BinCategoryPhotosPresentation: Identifiable {
    let binName: String
    let category: String
    let photos: [BinCategoryPhoto]

    var id: String {
        "\(binName)-\(category)"
    }
}

struct ContentView: View {
    @StateObject private var store = InventoryStore()
    @StateObject private var speech = SpeechManager()
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedTab: PackedTab = .inventory
    @State private var addItemCategory: String?
    @State private var addItemText: String = ""
    @State private var addSubcategoryMainCategory: String?
    @State private var newSubcategoryText: String = ""
    @State private var newCategoryText: String = ""
    @State private var searchText: String = ""
    @State private var askQuestion: String = ""
    @State private var contentsShowsAsk = false
    @State private var showAddCategory = false
    @State private var showBulkIntake = false
    @State private var micStatus = "Tap the mic and say: add item to category"
    @State private var authDenied = false
    @State private var editingCategoryName: String?
    @State private var editingCategoryText: String = ""
    @State private var editingCategoryMainCategory: String = ""
    @State private var editingMainCategoryName: String?
    @State private var editingMainCategoryText: String = ""
    @State private var editingItem: InventoryItem?
    @State private var editingItemText: String = ""
    @State private var editingItemCategory: String = ""
    @State private var adjustingQuantityID: UUID?
    @State private var scrollTarget: String?
    @State private var scrollTargetAnchor: UnitPoint = .top
    @State private var scrollAttempt = 0
    @State private var scrollRequestID = 0
    @State private var backupDocument = InventoryBackupDocument()
    @State private var inventoryPDFDocument = InventoryPDFDocument()
    @State private var backupShareFile: ShareFile?
    @State private var isExportingBackup = false
    @State private var isExportingInventoryPDF = false
    @State private var isImportingBackup = false
    @State private var backupStatus: String?
    @State private var collapsedCategories = Set<String>()
    @State private var collapsedMainCategories = Set<String>()
    @State private var pendingDeleteItem: InventoryItem?
    @State private var pendingDeleteCategory: String?
    @State private var pendingDeleteContentsCategory: String?
    @State private var showDuplicateWarning = false
    @State private var duplicateWarningText = ""
    @State private var stoppedByDoneCommand = false
    @State private var visibleVoiceTranscript = ""
    @State private var processedTranscriptCharacterCount = 0
    @State private var didInitializeCollapsedInventory = false
    @State private var highlightedItemID: UUID?
    @State private var showManageDrawer = false
    @State private var selectedManageSection: ManageSection = .backups
    @State private var newAddCommandAlias = ""
    @State private var newDoneCommandAlias = ""
    @State private var newCancelCommandAlias = ""
    @State private var cleanupStatus = ""
    @State private var sortingStatus = ""
    @State private var clothingGalleryPresentation: ClothingGalleryPresentation?
    @State private var clothingMetadata = ClothingGalleryMetadataStore.load()
    @State private var addItemDetails: [AddItemDraftDetail] = []
    @State private var isSelectingRecentItems = false
    @State private var isSelectingInventoryItems = false
    @State private var selectedRecentItemIDs = Set<UUID>()
    @State private var selectedInventoryItemIDs = Set<UUID>()
    @State private var pendingBulkDeleteItemIDs = Set<UUID>()
    @State private var bulkMoveItemIDs = Set<UUID>()
    @State private var bulkEditItemIDs = Set<UUID>()
    @State private var bulkMoveCategory = ""
    @State private var binEditorPresentation: BinEditorPresentation?
    @State private var categoryBinsPresentation: CategoryBinsPresentation?
    @State private var binCategoryPhotosPresentation: BinCategoryPhotosPresentation?
    @State private var binAllPhotosPresentation: BinAllPhotosPresentation?
    @State private var fullBinPhotoPresentation: FullBinPhotoPresentation?
    @AppStorage("packed.showSubcategoryChecklist") private var showSubcategoryChecklist = false
    @AppStorage("packed.packingMode") private var isPackingMode = false
    @AppStorage("packed.shortcut.startMic") private var shouldStartMicFromShortcut = false
    @AppStorage("packed.voice.addAliases") private var addCommandAliasesStorage = ""
    @AppStorage("packed.voice.doneAliases") private var doneCommandAliasesStorage = ""
    @AppStorage("packed.voice.cancelAliases") private var cancelCommandAliasesStorage = ""

    private let kraft = Color(red: 0.91, green: 0.86, blue: 0.78)
    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)
    private let tape = Color(red: 0.77, green: 0.57, blue: 0.18)

    private var normalizedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var searchTokens: [String] {
        normalizedSearchText
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    private var visibleCategories: [String] {
        let searchedCategories: [String]
        if normalizedSearchText.isEmpty {
            searchedCategories = store.categories
        } else {
            searchedCategories = store.categories.filter { category in
                matchesSearch(category) ||
                    store.items.contains { $0.category == category && matchesSearch($0.text) }
            }
        }

        guard isPackingMode else { return searchedCategories }
        let unpackedCategories = Set(store.items.filter(isUnpacked).map(\.category))
        return searchedCategories.filter { unpackedCategories.contains($0) }
    }

    private var visibleMainCategories: [String] {
        store.mainCategories(for: visibleCategories)
    }

    private func inventoryViewSnapshot() -> InventoryViewSnapshot {
        let sortedItemsByCategory = store.sortedItemsByCategory()
        let isSearching = !searchTokens.isEmpty
        var visibleCategories: [String] = []
        var subcategoriesByMainCategory: [String: [String]] = [:]
        var displayedItemsByCategory: [String: [InventoryItem]] = [:]
        var progressByCategory: [String: (checked: Int, total: Int)] = [:]
        var progressByMainCategory: [String: (checked: Int, total: Int)] = [:]

        for category in store.categories {
            let categoryItems = sortedItemsByCategory[category] ?? []
            let categoryMatchesSearch = matchesSearch(category)
            let itemMatchesSearch = isSearching && categoryItems.contains { matchesSearch($0.text) }
            guard !isSearching || categoryMatchesSearch || itemMatchesSearch else { continue }
            guard !isPackingMode || categoryItems.contains(where: isUnpacked) else { continue }

            let searchedItems: [InventoryItem]
            if !isSearching || categoryMatchesSearch {
                searchedItems = categoryItems
            } else {
                searchedItems = categoryItems.filter { matchesSearch($0.text) }
            }
            let displayedItems = isPackingMode ? searchedItems.filter(isUnpacked) : searchedItems
            let checkedTotal = displayedItems.reduce(0) { $0 + store.checkedQuantity(for: $1) }
            let quantityTotal = displayedItems.reduce(0) { $0 + $1.quantity }
            let mainCategory = store.mainCategory(for: category)

            visibleCategories.append(category)
            subcategoriesByMainCategory[mainCategory, default: []].append(category)
            displayedItemsByCategory[category] = displayedItems
            progressByCategory[category] = (checkedTotal, quantityTotal)
            let currentMainProgress = progressByMainCategory[mainCategory] ?? (0, 0)
            progressByMainCategory[mainCategory] = (
                currentMainProgress.checked + checkedTotal,
                currentMainProgress.total + quantityTotal
            )
        }

        let mainCategories = store.mainCategories(for: visibleCategories)
        return InventoryViewSnapshot(
            visibleCategories: visibleCategories,
            mainCategories: mainCategories,
            subcategoriesByMainCategory: subcategoriesByMainCategory,
            displayedItemsByCategory: displayedItemsByCategory,
            progressByCategory: progressByCategory,
            progressByMainCategory: progressByMainCategory
        )
    }

    private var shouldShowSearchAddButton: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && visibleCategories.isEmpty
    }

    private var headerStats: (quantity: Int, subcategoryCount: Int) {
        guard isPackingMode else {
            return (store.totalQuantity, store.categories.count)
        }

        let unpackedItems = store.items.filter(isUnpacked)
        let remainingQuantity = unpackedItems.reduce(0) { total, item in
            total + max(0, item.quantity - store.checkedQuantity(for: item))
        }
        return (remainingQuantity, Set(unpackedItems.map(\.category)).count)
    }

    private var clothingGalleryItems: [InventoryItem] {
        clothingGalleryItems(in: nil)
    }

    private func clothingGalleryItems(in category: String?) -> [InventoryItem] {
        store.items
            .filter { item in
                item.imageData != nil &&
                    isClothingMainCategory(store.mainCategory(for: item.category)) &&
                    (category == nil || item.category == category)
            }
            .sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending }
    }

    private func isClothingGalleryCategory(_ category: String) -> Bool {
        isClothingMainCategory(store.mainCategory(for: category))
    }

    private func isClothingMainCategory(_ mainCategory: String) -> Bool {
        mainCategory.localizedCaseInsensitiveContains("clothing")
    }

    private func clothingMetadataBinding(for itemID: UUID) -> Binding<ClothingGalleryMetadata> {
        Binding(
            get: { clothingMetadata[itemID] ?? ClothingGalleryMetadata() },
            set: { newValue in
                clothingMetadata[itemID] = newValue
                ClothingGalleryMetadataStore.save(clothingMetadata)
            }
        )
    }

    private var addCommandWords: [String] {
        commandWords(defaults: ["add"], storage: addCommandAliasesStorage)
    }

    private var doneCommandWords: [String] {
        commandWords(defaults: ["done"], storage: doneCommandAliasesStorage)
    }

    private var cancelCommandWords: [String] {
        commandWords(defaults: ["restart"], storage: cancelCommandAliasesStorage)
    }

    private var itemDeleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingDeleteItem != nil },
            set: { isPresented in
                if !isPresented {
                    pendingDeleteItem = nil
                }
            }
        )
    }

    private var categoryDeleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingDeleteCategory != nil },
            set: { isPresented in
                if !isPresented {
                    pendingDeleteCategory = nil
                }
            }
        )
    }

    private var contentsCategoryDeleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { pendingDeleteContentsCategory != nil },
            set: { isPresented in
                if !isPresented {
                    pendingDeleteContentsCategory = nil
                }
            }
        )
    }

    private var addItemSheetBinding: Binding<Bool> {
        Binding(
            get: { addItemCategory != nil },
            set: { isPresented in
                if !isPresented {
                    cancelAddItem()
                }
            }
        )
    }

    private var categoryEditSheetBinding: Binding<Bool> {
        Binding(
            get: { editingCategoryName != nil },
            set: { isPresented in
                if !isPresented {
                    cancelCategoryEdit()
                }
            }
        )
    }

    private var mainCategoryEditAlertBinding: Binding<Bool> {
        Binding(
            get: { editingMainCategoryName != nil },
            set: { isPresented in
                if !isPresented {
                    cancelMainCategoryEdit()
                }
            }
        )
    }

    private var addSubcategoryBinding: Binding<Bool> {
        Binding(
            get: { addSubcategoryMainCategory != nil },
            set: { isPresented in
                if !isPresented {
                    cancelAddSubcategory()
                }
            }
        )
    }

    private var bulkDeleteConfirmationBinding: Binding<Bool> {
        Binding(
            get: { !pendingBulkDeleteItemIDs.isEmpty },
            set: { isPresented in
                if !isPresented {
                    pendingBulkDeleteItemIDs.removeAll()
                }
            }
        )
    }

    private var bulkMoveSheetBinding: Binding<Bool> {
        Binding(
            get: { !bulkMoveItemIDs.isEmpty },
            set: { isPresented in
                if !isPresented {
                    cancelBulkMove()
                }
            }
        )
    }

    private var bulkEditSheetBinding: Binding<Bool> {
        Binding(
            get: { !bulkEditItemIDs.isEmpty },
            set: { isPresented in
                if !isPresented {
                    cancelBulkEdit()
                }
            }
        )
    }

    var body: some View {
        rootContent
    }

    private var rootContent: some View {
        rootFileTransfers(
            rootAlerts(
                rootSheets(
                    rootLifecycle(rootBase)
                )
            )
        )
    }

    private var rootBase: some View {
        Group {
            if shouldUseIPadLayout {
                iPadRootBase
            } else {
                phoneRootBase
            }
        }
    }

    private var shouldUseIPadLayout: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }

    private var phoneRootBase: some View {
        ZStack(alignment: .leading) {
            TabView(selection: $selectedTab) {
                micMenu
                    .tabItem {
                        Label("Mic", systemImage: "mic.fill")
                    }
                    .tag(PackedTab.mic)

                contentsMenu
                    .tabItem {
                        Label(contentsShowsAsk ? "Ask" : "Contents", systemImage: contentsShowsAsk ? "questionmark.bubble.fill" : "list.bullet.rectangle")
                    }
                    .tag(PackedTab.contents)

                recentMenu
                    .tabItem {
                        Label("Recent", systemImage: "clock.fill")
                    }
                    .tag(PackedTab.recent)

                binsMenu
                    .tabItem {
                        Label("Bins", systemImage: "archivebox.fill")
                    }
                    .tag(PackedTab.bins)

                inventoryMenu
                    .tabItem {
                        Label("Inventory", systemImage: "shippingbox.fill")
                    }
                    .tag(PackedTab.inventory)
            }
            .disabled(showManageDrawer)

            manageDrawerOverlay
        }
    }

    private var iPadRootBase: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                iPadSidebar
                    .frame(width: 260)
                    .background(Color.white.opacity(0.55))
                Divider()
                    .background(tape.opacity(0.25))
                iPadDetailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .disabled(showManageDrawer)
            .background(kraft.ignoresSafeArea())

            manageDrawerOverlay
        }
    }

    private var iPadSidebar: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("PACKED")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.58))
                Text("\(headerStats.quantity) items")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(marker)
                Text("\(headerStats.subcategoryCount) subcategories")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(ink.opacity(0.55))
            }
            .padding(.bottom, 6)

            VStack(spacing: 8) {
                iPadSidebarButton(tab: .inventory, title: "Inventory", systemImage: "shippingbox.fill")
                iPadSidebarButton(tab: .bins, title: "Bins", systemImage: "archivebox.fill")
                iPadSidebarButton(tab: .contents, title: "Contents", systemImage: "list.bullet.rectangle")
                iPadSidebarButton(tab: .ask, title: "Ask", systemImage: "questionmark.bubble.fill")
                iPadSidebarButton(tab: .recent, title: "Recent", systemImage: "clock.fill")
                iPadSidebarButton(tab: .mic, title: "Mic", systemImage: "mic.fill")
            }

            iPadSidebarSearchField

            Divider()
                .background(tape.opacity(0.35))

            Toggle(isOn: $isPackingMode) {
                Label("Packing Mode", systemImage: isPackingMode ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ink.opacity(0.72))
            }
            .tint(marker)
            .onChange(of: isPackingMode) { _, isEnabled in
                if isEnabled {
                    showSubcategoryChecklist = true
                }
            }

            Toggle(isOn: $showSubcategoryChecklist) {
                Label("Checklist", systemImage: "checklist")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ink.opacity(0.72))
            }
            .tint(marker)

            Spacer()

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                    showManageDrawer = true
                }
            } label: {
                Label("Manage", systemImage: "gearshape.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(marker)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
                    .background(Color.white.opacity(0.78))
                    .cornerRadius(8)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
    }

    private var iPadSidebarSearchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(ink.opacity(0.52))
                .frame(width: 18)
            TextField("Search items, subcategories, bins", text: $searchText)
                .font(.system(size: 13.5))
                .foregroundColor(ink)
                .tint(marker)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(ink.opacity(0.42))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.76))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(searchText.isEmpty ? 0.24 : 0.5), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private func iPadSidebarButton(tab: PackedTab, title: String, systemImage: String) -> some View {
        Button {
            selectedTab = tab
        } label: {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
            }
            .foregroundColor(selectedTab == tab ? .white : ink.opacity(0.72))
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(selectedTab == tab ? marker : Color.white.opacity(0.62))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var iPadDetailContent: some View {
        switch selectedTab {
        case .inventory:
            iPadInventoryWorkspace
        case .bins:
            iPadBinsMenu
        case .contents:
            iPadContentsMenu
        case .ask:
            iPadAskMenu
        case .recent:
            iPadRecentMenu
        case .mic:
            iPadMicMenu
        }
    }

    private func rootLifecycle<Content: View>(_ content: Content) -> some View {
        content
        .tint(marker)
        .background(kraft.ignoresSafeArea())
        .onAppear {
            removeCommandAlias("no", from: $cancelCommandAliasesStorage)
            consumeMicShortcutIfNeeded()
        }
        .onChange(of: shouldStartMicFromShortcut) { _, _ in
            consumeMicShortcutIfNeeded()
        }
        .onChange(of: speech.isListening) { _, isListening in
            if !isListening {
                commitTranscriptIfNeeded()
            }
        }
        .onChange(of: speech.transcript) { _, transcript in
            if speech.isListening {
                handleLiveTranscript(transcript)
            }
        }
    }

    private func rootSheets<Content: View>(_ content: Content) -> some View {
        content
        .sheet(item: $editingItem) { item in
            ItemEditView(
                store: store,
                item: item,
                draftText: $editingItemText,
                selectedCategory: $editingItemCategory,
                metadata: clothingMetadataBinding(for: item.id),
                onCancel: cancelItemEdit,
                onSave: { commitItemEdit(item) },
                onDelete: {
                    pendingDeleteItem = item
                    cancelItemEdit()
                }
            )
            .presentationDetents([.fraction(0.5), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: addItemSheetBinding) {
            let category = addItemCategory ?? ""
            AddItemView(
                category: category,
                draftText: $addItemText,
                itemDetails: $addItemDetails,
                onCancel: cancelAddItem,
                onSave: { commitAddItem(to: category) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: categoryEditSheetBinding) {
            let category = editingCategoryName ?? ""
            CategoryEditView(
                category: category,
                draftName: $editingCategoryText,
                selectedMainCategory: $editingCategoryMainCategory,
                mainCategoryOptions: store.mainCategoryOptions,
                onCancel: cancelCategoryEdit,
                onSave: { commitCategoryEdit(originalName: category) },
                onDelete: {
                    pendingDeleteContentsCategory = category
                    cancelCategoryEdit()
                }
            )
            .presentationDetents([.fraction(0.5), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: bulkMoveSheetBinding) {
            BulkMoveItemsView(
                itemCount: bulkMoveItemIDs.count,
                categories: store.categories.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending },
                selectedCategory: $bulkMoveCategory,
                onCancel: cancelBulkMove,
                onMove: commitBulkMove
            )
            .presentationDetents([.height(260), .medium])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: bulkEditSheetBinding) {
            BulkEditItemsView(
                store: store,
                itemIDs: bulkEditItemIDs,
                metadata: $clothingMetadata,
                onDone: cancelBulkEdit
            )
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: $showBulkIntake) {
            BulkIntakeView(
                store: store,
                onCancel: { showBulkIntake = false },
                onDone: { showBulkIntake = false }
            )
            .presentationDetents([.fraction(0.78), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(item: $clothingGalleryPresentation) { presentation in
            ClothingGalleryView(
                items: clothingGalleryItems,
                initialCategory: presentation.category,
                initialItemID: presentation.itemID
            )
                .id(presentation.id)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $binEditorPresentation) { presentation in
            StorageBinEditView(
                store: store,
                bin: presentation.bin,
                onCancel: { binEditorPresentation = nil },
                onSave: { name, location, imageData, categories, categoryPhotos in
                    let didSave: Bool
                    if let bin = presentation.bin {
                        didSave = store.updateStorageBin(
                            bin,
                            name: name,
                            location: location,
                            imageData: imageData,
                            categories: categories,
                            categoryPhotos: categoryPhotos
                        )
                    } else {
                        didSave = store.addStorageBin(
                            name: name,
                            location: location,
                            imageData: imageData,
                            categories: categories,
                            categoryPhotos: categoryPhotos
                        )
                    }
                    if didSave {
                        binEditorPresentation = nil
                    } else {
                        duplicateWarningText = "Could not save this bin. The name may already exist."
                        showDuplicateWarning = true
                    }
                },
                onDelete: { bin in
                    store.deleteStorageBin(bin)
                    binEditorPresentation = nil
                }
            )
            .presentationDetents([.fraction(0.78), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(item: $categoryBinsPresentation) { presentation in
            CategoryBinsView(
                category: presentation.category,
                bins: store.storageBins(containing: presentation.category),
                onOpenBin: { bin in
                    categoryBinsPresentation = nil
                    binEditorPresentation = BinEditorPresentation(bin: bin)
                },
                onOpenCategory: { category in
                    categoryBinsPresentation = nil
                    openInventory(at: category, expandCategory: true)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(item: $binCategoryPhotosPresentation) { presentation in
            BinCategoryPhotosView(
                binName: presentation.binName,
                category: presentation.category,
                photos: presentation.photos
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(item: $binAllPhotosPresentation) { presentation in
            BinAllPhotosView(
                binName: presentation.binName,
                items: presentation.items,
                onSavePhoto: { item, imageData, label, baseImageData in
                    updateBinPhoto(
                        binID: presentation.binID,
                        item: item,
                        imageData: imageData,
                        label: label,
                        baseImageData: baseImageData
                    )
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(item: $backupShareFile) { file in
            ActivityView(activityItems: [file.url])
        }
    }

    private func rootAlerts<Content: View>(_ content: Content) -> some View {
        content
        .alert("Edit Category", isPresented: mainCategoryEditAlertBinding) {
            TextField("Category name", text: $editingMainCategoryText)
                .foregroundColor(ink)
            Button("Cancel", role: .cancel) {
                cancelMainCategoryEdit()
            }
            Button("Save") {
                commitMainCategoryEdit()
            }
        } message: {
            Text("This renames the main category and keeps its subcategories inside it.")
        }
        .alert("Delete item?", isPresented: itemDeleteConfirmationBinding) {
            Button("Cancel", role: .cancel) { pendingDeleteItem = nil }
            Button("Delete", role: .destructive) {
                if let pendingDeleteItem {
                    store.deleteItem(pendingDeleteItem)
                }
                pendingDeleteItem = nil
            }
        } message: {
            Text(pendingDeleteItem?.text ?? "This item will be removed.")
        }
        .alert("Delete category?", isPresented: categoryDeleteConfirmationBinding) {
            Button("Cancel", role: .cancel) { pendingDeleteCategory = nil }
            Button("Delete", role: .destructive) {
                if let pendingDeleteCategory {
                    store.deleteCategory(pendingDeleteCategory)
                }
                pendingDeleteCategory = nil
            }
        } message: {
            Text("Only empty categories can be deleted from the main page.")
        }
        .alert("Delete subcategory?", isPresented: contentsCategoryDeleteConfirmationBinding) {
            Button("Cancel", role: .cancel) { pendingDeleteContentsCategory = nil }
            Button("Delete", role: .destructive) {
                if let pendingDeleteContentsCategory {
                    store.deleteCategoriesAndItems([pendingDeleteContentsCategory])
                    collapsedCategories.remove(pendingDeleteContentsCategory)
                }
                pendingDeleteContentsCategory = nil
            }
        } message: {
            Text("This removes the subcategory and every item inside it.")
        }
        .alert("Delete selected items?", isPresented: bulkDeleteConfirmationBinding) {
            Button("Cancel", role: .cancel) {
                pendingBulkDeleteItemIDs.removeAll()
            }
            Button("Delete", role: .destructive) {
                deleteSelectedItems()
            }
        } message: {
            Text("\(pendingBulkDeleteItemIDs.count) items will be removed.")
        }
        .alert("Add Subcategory", isPresented: addSubcategoryBinding) {
            TextField("Subcategory name", text: $newSubcategoryText)
                .foregroundColor(ink)
            Button("Cancel", role: .cancel) {
                cancelAddSubcategory()
            }
            Button("Add") {
                confirmAddSubcategory()
            }
        } message: {
            Text("This will be added under \(addSubcategoryMainCategory ?? "this category").")
        }
        .alert("Microphone or speech access is off", isPresented: $authDenied) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enable microphone and speech recognition access in Settings > Privacy to use voice entry.")
        }
        .alert("Duplicate item", isPresented: $showDuplicateWarning) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(duplicateWarningText)
        }
    }

    private func rootFileTransfers<Content: View>(_ content: Content) -> some View {
        content
        .fileExporter(
            isPresented: $isExportingBackup,
            document: backupDocument,
            contentType: .json,
            defaultFilename: backupFileName()
        ) { result in
            switch result {
            case .success:
                backupStatus = "Backup exported"
            case .failure:
                backupStatus = "Backup export failed"
            }
        }
        .fileExporter(
            isPresented: $isExportingInventoryPDF,
            document: inventoryPDFDocument,
            contentType: .pdf,
            defaultFilename: "Packed Inventory.pdf"
        ) { result in
            switch result {
            case .success:
                backupStatus = "PDF exported"
            case .failure:
                backupStatus = "PDF export failed"
            }
        }
        .fileImporter(
            isPresented: $isImportingBackup,
            allowedContentTypes: [.json, .data]
        ) { result in
            importBackup(from: result)
        }
    }

    // MARK: - Sections

    private var micMenu: some View {
        ScrollView {
            LazyVStack(spacing: 28) {
                header
                micSection
                voiceCommandCard
            }
            .padding()
        }
        .background(kraft.ignoresSafeArea())
    }

    private var contentsMenu: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                header
                contentsAskSwitcher
                if contentsShowsAsk {
                    askPanel
                } else {
                    searchSection
                    contentsHeader
                    contentsList
                }
            }
            .padding()
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var recentMenu: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                header
                recentHeader
                if recentItems.isEmpty {
                    Text("No items yet.")
                        .font(.system(size: 13))
                        .italic()
                        .foregroundColor(ink.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.white.opacity(0.62))
                        .cornerRadius(8)
                } else {
                    ForEach(recentItems) { item in
                        recentItemRow(item)
                    }
                }
            }
            .padding()
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var binsMenu: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                header
                binsHeader
                if filteredStorageBins.isEmpty {
                    Text(normalizedSearchText.isEmpty ? "No storage bins yet." : "No bins match this search.")
                        .font(.system(size: 13))
                        .italic()
                        .foregroundColor(ink.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.white.opacity(0.62))
                        .cornerRadius(8)
                } else {
                    ForEach(filteredStorageBins) { bin in
                        storageBinCard(bin)
                    }
                }
            }
            .padding()
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var inventoryMenu: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 18) {
                    header
                    searchSection
                    inventoryToolbar
                    categoriesSection
                    addCategorySection
                }
                .padding()
            }
            .scrollIndicators(.visible)
            .background(kraft.ignoresSafeArea())
            .onAppear {
                initializeCollapsedInventoryIfNeeded()
                scrollToTargetIfNeeded(proxy)
            }
            .onChange(of: scrollRequestID) { _, _ in
                scrollToTargetIfNeeded(proxy)
            }
        }
    }

    private var iPadInventoryWorkspace: some View {
        Group {
            if scrollTarget == nil {
                iPadInventoryScrollContent
                    .onAppear {
                        initializeCollapsedInventoryIfNeeded()
                    }
            } else {
                ScrollViewReader { proxy in
                    iPadInventoryScrollContent
                        .onAppear {
                            initializeCollapsedInventoryIfNeeded()
                            scrollToTargetIfNeeded(proxy)
                        }
                        .onChange(of: scrollRequestID) { _, _ in
                            scrollToTargetIfNeeded(proxy)
                        }
                }
            }
        }
        .background(kraft.ignoresSafeArea())
    }

    private var iPadInventoryScrollContent: some View {
        ScrollView {
            VStack(spacing: 18) {
                iPadPaneHeader(title: "Inventory", subtitle: isPackingMode ? "Packing mode" : "\(store.items.count) saved items")
                inventoryToolbar
                categoriesSection
                addCategorySection
            }
            .padding(22)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
            .transaction { transaction in
                transaction.animation = nil
            }
        }
        .scrollIndicators(.visible)
    }

    private var iPadBinsMenu: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                iPadPaneHeader(title: "Storage Bins", subtitle: "\(store.storageBins.count) bins")
                Button {
                    binEditorPresentation = BinEditorPresentation(bin: nil)
                } label: {
                    Label("New Bin", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(marker)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)

                if filteredStorageBins.isEmpty {
                    Text(normalizedSearchText.isEmpty ? "No storage bins yet." : "No bins match this search.")
                        .font(.system(size: 13))
                        .italic()
                        .foregroundColor(ink.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.white.opacity(0.62))
                        .cornerRadius(8)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16)], spacing: 16) {
                        ForEach(filteredStorageBins) { bin in
                            storageBinCard(bin)
                        }
                    }
                }
            }
            .padding(22)
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var iPadContentsMenu: some View {
        ScrollView {
            VStack(spacing: 18) {
                iPadPaneHeader(title: "Contents", subtitle: "\(visibleMainCategories.count) main categories")
                contentsList
            }
            .padding(22)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var iPadAskMenu: some View {
        ScrollView {
            VStack(spacing: 18) {
                iPadPaneHeader(title: "Ask Packed", subtitle: "Local inventory assistant")
                askPanel
            }
            .padding(22)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var iPadRecentMenu: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                iPadPaneHeader(title: "Recent", subtitle: "\(recentItems.count) newest items")
                recentHeader
                if recentItems.isEmpty {
                    Text("No items yet.")
                        .font(.system(size: 13))
                        .italic()
                        .foregroundColor(ink.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color.white.opacity(0.62))
                        .cornerRadius(8)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14)], spacing: 14) {
                        ForEach(recentItems) { item in
                            recentItemRow(item)
                        }
                    }
                }
            }
            .padding(22)
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private var iPadMicMenu: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                iPadPaneHeader(title: "Voice Entry", subtitle: micStatus)
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 18) {
                        micSection
                    }
                    .frame(maxWidth: 420)

                    voiceCommandCard
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(22)
        }
        .background(kraft.ignoresSafeArea())
        .scrollIndicators(.visible)
    }

    private func iPadPaneHeader(title: String, subtitle: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.56))
                Text(title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(marker)
            }
            Spacer()
            Text(subtitle)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var recentItems: [InventoryItem] {
        store.recentItems(limit: 30)
    }

    private var filteredStorageBins: [StorageBin] {
        let bins = store.storageBinsByRecency()
        guard !normalizedSearchText.isEmpty else { return bins }
        return bins.filter { bin in
            matchesSearch(bin.name) ||
                matchesSearch(bin.location) ||
                bin.categories.contains(where: matchesSearch)
        }
    }

    private var binsHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("STORAGE BINS")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("\(store.storageBins.count) bins")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.58))
                }
                Spacer()
                Button {
                    binEditorPresentation = BinEditorPresentation(bin: nil)
                } label: {
                    Label("New Bin", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)
            }
            searchSection
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private func openAllPhotos(for bin: StorageBin) {
        let items = allPhotoItems(for: bin)
        guard !items.isEmpty else { return }
        binAllPhotosPresentation = BinAllPhotosPresentation(binID: bin.id, binName: bin.name, items: items)
    }

    private func updateBinPhoto(
        binID: UUID,
        item: BinPhotoPresentationItem,
        imageData: Data,
        label: String,
        baseImageData: Data?
    ) {
        guard let bin = store.storageBins.first(where: { $0.id == binID }) else { return }
        var categoryPhotos = bin.categoryPhotos
        guard let photoIndex = categoryPhotos[item.category]?.firstIndex(where: { $0.id == item.photo.id }) else { return }
        categoryPhotos[item.category]?[photoIndex].imageData = imageData
        categoryPhotos[item.category]?[photoIndex].label = label
        categoryPhotos[item.category]?[photoIndex].baseImageData = baseImageData
        store.updateStorageBin(
            bin,
            name: bin.name,
            location: bin.location,
            imageData: bin.imageData,
            categories: bin.categories,
            categoryPhotos: categoryPhotos
        )

        if let currentPresentation = binAllPhotosPresentation, currentPresentation.binID == binID,
           let updatedBin = store.storageBins.first(where: { $0.id == binID }) {
            binAllPhotosPresentation = BinAllPhotosPresentation(
                binID: updatedBin.id,
                binName: updatedBin.name,
                items: allPhotoItems(for: updatedBin)
            )
        }
    }

    private func allPhotoItems(for bin: StorageBin) -> [BinPhotoPresentationItem] {
        let categoryOrder = Dictionary(uniqueKeysWithValues: bin.categories.enumerated().map { ($0.element, $0.offset) })
        let items = bin.categoryPhotos.flatMap { category, photos in
            photos.map { photo in
                BinPhotoPresentationItem(category: category, photo: photo)
            }
        }

        return items.sorted { first, second in
            let firstLabel = first.photo.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let secondLabel = second.photo.label.trimmingCharacters(in: .whitespacesAndNewlines)
            if firstLabel != secondLabel {
                if firstLabel.isEmpty { return false }
                if secondLabel.isEmpty { return true }
                if let firstNumber = Double(firstLabel), let secondNumber = Double(secondLabel) {
                    return firstNumber < secondNumber
                }
                return firstLabel.localizedStandardCompare(secondLabel) == .orderedAscending
            }

            let firstCategoryIndex = categoryOrder[first.category] ?? Int.max
            let secondCategoryIndex = categoryOrder[second.category] ?? Int.max
            if firstCategoryIndex != secondCategoryIndex {
                return firstCategoryIndex < secondCategoryIndex
            }
            return first.category.localizedCaseInsensitiveCompare(second.category) == .orderedAscending
        }
    }

    private func storageBinCard(_ bin: StorageBin) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let uiImage = ImageCache.shared.image(for: bin.id, data: bin.imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                    .onLongPressGesture {
                        openAllPhotos(for: bin)
                    }
            }

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bin.name)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(marker)
                    if !bin.location.isEmpty {
                        Text(bin.location)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(ink.opacity(0.55))
                    }
                }
                .contentShape(Rectangle())
                .onLongPressGesture {
                    openAllPhotos(for: bin)
                }
                Spacer()
                Text("\(bin.categories.count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.62))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(kraft.opacity(0.72))
                    .cornerRadius(8)
                Button {
                    binEditorPresentation = BinEditorPresentation(bin: bin)
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(marker.opacity(0.82))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
            }

            if bin.categories.isEmpty {
                Text("No subcategories linked.")
                    .font(.system(size: 13))
                    .italic()
                    .foregroundColor(ink.opacity(0.52))
            } else {
                FlowLayout(spacing: 8, rowSpacing: 8) {
                    ForEach(bin.categories, id: \.self) { category in
                        Text(category)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ink.opacity(0.72))
                            .lineLimit(2)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(kraft.opacity(0.72))
                            .cornerRadius(8)
                            .contentShape(Rectangle())
                            .simultaneousGesture(TapGesture().onEnded {
                                openInventory(at: category, expandCategory: true)
                            })
                            .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                                let photos = bin.categoryPhotos[category] ?? []
                                if !photos.isEmpty {
                                    binCategoryPhotosPresentation = BinCategoryPhotosPresentation(
                                        binName: bin.name,
                                        category: category,
                                        photos: photos
                                    )
                                }
                            })
                    }
                }
            }
        }
        .padding()
        .background(Color.white.opacity(0.72))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var recentHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("RECENTLY ADDED")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text(isSelectingRecentItems ? "\(selectedRecentItemIDs.count) selected" : "Newest items first. Tap an item to open its subcategory in Inventory.")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.58))
                }
                Spacer()
                Button(isSelectingRecentItems ? "Done" : "Select") {
                    toggleRecentSelectionMode()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(marker)
            }

            if isSelectingRecentItems {
                HStack(spacing: 8) {
                    bulkActionButton(title: "Move", systemImage: "folder.fill.badge.gearshape", disabled: selectedRecentItemIDs.isEmpty) {
                        beginBulkMove(selectedRecentItemIDs)
                    }
                    bulkActionButton(title: "Edit", systemImage: "photo.badge.plus", disabled: selectedRecentItemIDs.isEmpty) {
                        beginBulkEdit(selectedRecentItemIDs)
                    }
                    bulkActionButton(title: "Delete", systemImage: "trash.fill", disabled: selectedRecentItemIDs.isEmpty) {
                        pendingBulkDeleteItemIDs = selectedRecentItemIDs
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private func recentItemRow(_ item: InventoryItem) -> some View {
        let display = itemDisplayParts(item)
        let isSelected = selectedRecentItemIDs.contains(item.id)
        return HStack(spacing: 12) {
            if isSelectingRecentItems {
                selectionButton(isSelected: isSelected) {
                    toggleSelection(item.id, in: &selectedRecentItemIDs)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(display.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(ink)
                Text(item.category)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(marker.opacity(0.78))
                if let detail = display.detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundColor(ink.opacity(0.58))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if isSelectingRecentItems {
                    toggleSelection(item.id, in: &selectedRecentItemIDs)
                } else {
                    openInventory(at: item)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                quantityPill(for: item)
                if adjustingQuantityID == item.id {
                    quantityControl(for: item)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(ink.opacity(0.35))
                .contentShape(Rectangle())
                .onTapGesture {
                    openInventory(at: item)
                }
        }
        .padding()
        .background(Color.white.opacity(0.82))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? marker.opacity(0.65) : tape.opacity(0.25), lineWidth: isSelected ? 2 : 1)
        )
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onLongPressGesture {
            if isSelectingRecentItems {
                toggleSelection(item.id, in: &selectedRecentItemIDs)
            } else {
                beginItemEdit(item)
            }
        }
    }

    private var header: some View {
        ZStack(alignment: .topLeading) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                    showManageDrawer = true
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(ink)
                    .frame(width: 44, height: 44)
                    .background(Color.white.opacity(0.58))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open manage menu")

            VStack(spacing: 8) {
                Text("PACKED.")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundColor(marker)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(marker, lineWidth: 3))
                    .rotationEffect(.degrees(-1.5))

                Text("SPEAK IT. IT SORTS ITSELF.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(ink.opacity(0.6))
                    .tracking(1.2)

                Text("\(headerStats.quantity) ITEMS ACROSS \(headerStats.subcategoryCount) SUBCATEGORIES")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(ink.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.top, 10)
    }

    private var searchSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(ink.opacity(0.55))
            TextField("Search categories or items", text: $searchText)
                .foregroundColor(ink)
                .tint(marker)
                .textInputAutocapitalization(.never)
            if shouldShowSearchAddButton {
                Button(action: addSearchTextAsItem) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(marker)
                }
                .accessibilityLabel("Add searched item")
            }
            if !searchText.isEmpty {
                Button(action: { searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(ink.opacity(0.45))
                }
            }
        }
        .padding(12)
        .background(Color.white)
        .cornerRadius(8)
    }

    private var contentsAskSwitcher: some View {
        HStack(spacing: 0) {
            Button {
                contentsShowsAsk = false
            } label: {
                Text("Contents")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(contentsShowsAsk ? ink.opacity(0.62) : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(contentsShowsAsk ? Color.clear : marker)
            }
            .buttonStyle(.plain)

            Button {
                contentsShowsAsk = true
            } label: {
                Text("Ask")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(contentsShowsAsk ? .white : ink.opacity(0.62))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(contentsShowsAsk ? marker : Color.clear)
            }
            .buttonStyle(.plain)
        }
        .background(Color.white.opacity(0.78))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.3), lineWidth: 1)
        )
    }

    private var askPanel: some View {
        let results = askPackedResults()
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("ASK PACKED")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.62))
                Text("Ask where something is, what is in a bin, or what still needs checking.")
                    .font(.system(size: 13))
                    .foregroundColor(ink.opacity(0.58))
            }

            HStack(spacing: 10) {
                Image(systemName: "questionmark.bubble.fill")
                    .foregroundColor(marker.opacity(0.82))
                TextField("Where are my gloves?", text: $askQuestion, axis: .vertical)
                    .lineLimit(1...3)
                    .foregroundColor(ink)
                    .tint(marker)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                if !askQuestion.isEmpty {
                    Button {
                        askQuestion = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(ink.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color.white)
            .cornerRadius(8)

            if askQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                askSuggestions
            } else if results.isEmpty {
                Text("No matches found. Try a bin name, subcategory, or item name.")
                    .font(.system(size: 13))
                    .italic()
                    .foregroundColor(ink.opacity(0.55))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.white.opacity(0.62))
                    .cornerRadius(8)
            } else {
                VStack(spacing: 10) {
                    ForEach(results) { result in
                        askResultRow(result)
                    }
                }
            }
        }
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var askSuggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Try asking")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.55))
            FlowLayout(spacing: 8, rowSpacing: 8) {
                ForEach([
                    "Where are my shoes?",
                    "What is in the grey bin?",
                    "Baby clothes bins",
                    "What still needs packing?"
                ], id: \.self) { suggestion in
                    Button {
                        askQuestion = suggestion
                    } label: {
                        Text(suggestion)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ink.opacity(0.72))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(kraft.opacity(0.72))
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func askResultRow(_ result: AskPackedResult) -> some View {
        Button {
            openAskResult(result)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: result.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(marker)
                    .frame(width: 28, height: 28)
                    .background(kraft.opacity(0.7))
                    .cornerRadius(8)
                VStack(alignment: .leading, spacing: 4) {
                    Text(result.title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(result.detail)
                        .font(.system(size: 12.5))
                        .foregroundColor(ink.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(ink.opacity(0.35))
            }
            .padding()
            .background(Color.white.opacity(0.82))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(tape.opacity(0.25), lineWidth: 1)
            )
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private var micSection: some View {
        VStack(spacing: 12) {
            Button(action: toggleListening) {
                ZStack {
                    Circle()
                        .fill(marker)
                        .frame(width: 96, height: 96)
                        .overlay(Circle().stroke(Color.white, lineWidth: 4))
                        .shadow(color: .black.opacity(0.2), radius: 6, y: 4)
                    Image(systemName: speech.isListening ? "waveform" : "mic.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.white)
                }
            }
            .scaleEffect(speech.isListening ? 1.05 : 1.0)
            .animation(
                speech.isListening ?
                    .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default,
                value: speech.isListening
            )

            Text(speech.isListening ? "Listening..." : micStatus)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(ink.opacity(0.7))

            if speech.isListening, !visibleVoiceTranscript.isEmpty {
                Text(visibleVoiceTranscript)
                    .foregroundColor(ink)
                    .padding(12)
                    .frame(maxWidth: 320)
                    .background(Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(tape, style: StrokeStyle(lineWidth: 2, dash: [5]))
                    )
            }

            if let error = speech.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(marker)
            }
        }
    }

    private var voiceCommandCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("VOICE COMMANDS")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.62))
            Text("Tap the mic to begin listening. Say “done” to stop or “next” to start another command.")
                .font(.system(size: 14))
                .foregroundColor(ink.opacity(0.72))

            VStack(alignment: .leading, spacing: 10) {
                voiceCommandRule(
                    rule: "add item to subcategory",
                    description: "Adds one item. If the subcategory name is not exact, Packed uses the closest existing match.",
                    example: "add hammock to camping"
                )
                voiceCommandRule(
                    rule: "add number of item to subcategory",
                    description: "Adds an item with a starting quantity. The word “of” is not saved.",
                    example: "add 3 of lip balm to sunscreen and deodorant"
                )
                voiceCommandRule(
                    rule: "add item to new subcategory name",
                    description: "Creates a new subcategory only when you say “new subcategory” in the add command.",
                    example: "add hammock to new subcategory porch gear"
                )
                voiceCommandRule(
                    rule: "update subcategory add item & item & item",
                    description: "Adds several items to the same subcategory without repeating the subcategory name.",
                    example: "update tennis add 12 of overgrips & dampeners"
                )
                voiceCommandRule(
                    rule: "set item quantity to number",
                    description: "Replaces the current quantity for an existing item.",
                    example: "set tennis racket overgrips quantity to 12"
                )
                voiceCommandRule(
                    rule: "move item to subcategory",
                    description: "Moves an existing item into another subcategory.",
                    example: "move swimming goggles to misc sports"
                )
                voiceCommandRule(
                    rule: "move subcategory to category",
                    description: "Moves a subcategory under a different main category.",
                    example: "move subcategory socks to clothing"
                )
                voiceCommandRule(
                    rule: "create subcategory subcategory and add it to category",
                    description: "Creates a new subcategory inside a main category.",
                    example: "create subcategory travel adapters and add it to tech and media"
                )
                voiceCommandRule(
                    rule: "add expiration date mm/yy to item",
                    description: "Adds or replaces an expiration date for an item.",
                    example: "add expiration date 07/26 to cerave sunscreen stick"
                )
                voiceCommandRule(
                    rule: "restart",
                    description: "Clears the current spoken command and keeps listening for a new one.",
                    example: "add charcoal stick to drums restart add charcoal stick to stationery"
                )
                voiceCommandRule(
                    rule: "next",
                    description: "Commits the current command and keeps listening for the next one.",
                    example: "add lip balm to sunscreen next add charger to cables"
                )
                voiceCommandRule(
                    rule: "done",
                    description: "Stops listening and commits the spoken command.",
                    example: "stops listening and saves the command"
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private func voiceCommandRule(rule: String, description: String, example: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(rule)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(ink)
            Text(description)
                .font(.system(size: 12.5))
                .foregroundColor(ink.opacity(0.68))
            Text("ie. \(example)")
                .font(.system(size: 12.5))
                .foregroundColor(ink.opacity(0.58))
        }
    }

    private var manageDrawerOverlay: some View {
        GeometryReader { geometry in
            if showManageDrawer {
                ZStack(alignment: .leading) {
                    Color.black.opacity(0.22)
                        .ignoresSafeArea()
                        .onTapGesture {
                            closeManageDrawer()
                        }

                    HStack(spacing: 0) {
                        manageDrawer(width: min(360, geometry.size.width * 0.88), topInset: geometry.safeAreaInsets.top)
                            .transition(.move(edge: .leading))
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.9), value: showManageDrawer)
    }

    private func manageDrawer(width: CGFloat, topInset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("MANAGE")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("Backups & Settings")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(marker)
                }
                Spacer()
                Button(action: closeManageDrawer) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(ink)
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.72))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close manage menu")
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                manageSectionButton(title: "Backups", systemImage: "externaldrive.fill", section: .backups)
                manageSectionButton(title: "Settings", systemImage: "gearshape.fill", section: .settings)
                manageSectionButton(title: "Cleanup", systemImage: "sparkles", section: .cleanup)
                manageSectionButton(title: "Sorting", systemImage: "arrow.up.arrow.down", section: .sorting)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch selectedManageSection {
                    case .backups:
                        manageBackupsSection
                    case .settings:
                        manageSettingsSection
                    case .cleanup:
                        manageCleanupSection
                    case .sorting:
                        manageSortingSection
                    }
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.visible)
        }
        .padding(.top, max(18, topInset + 14))
        .padding(.horizontal, 16)
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(.ultraThinMaterial)
        .overlay(
            Rectangle()
                .stroke(tape.opacity(0.22), lineWidth: 1)
        )
        .ignoresSafeArea(edges: .bottom)
    }

    private func manageSectionButton(title: String, systemImage: String, section: ManageSection) -> some View {
        let isSelected = selectedManageSection == section
        return Button {
            selectedManageSection = section
        } label: {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(isSelected ? .white : marker)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isSelected ? marker : Color.white.opacity(0.72))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private var manageBackupsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            manageCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("BACKUPS")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("Automatic snapshots are saved on launch and before deletes or imports. Manual export gives you a JSON file you can keep anywhere.")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.68))
                }
            }
            backupTransferSection
                .padding(.top, 0)
        }
    }

    private var manageSettingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            manageCard {
                VStack(spacing: 14) {
                    Toggle(isOn: $showSubcategoryChecklist) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Checklist Mode")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(ink)
                            Text("Shows checkmarks for subcategories and items.")
                                .font(.system(size: 12.5))
                                .foregroundColor(ink.opacity(0.62))
                        }
                    }
                    .tint(marker)

                    Divider().opacity(0.5)

                    Toggle(isOn: $isPackingMode) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Packing Mode")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(ink)
                            Text("Shows only unchecked or partially checked inventory items.")
                                .font(.system(size: 12.5))
                                .foregroundColor(ink.opacity(0.62))
                        }
                    }
                    .tint(marker)
                    .onChange(of: isPackingMode) { _, isEnabled in
                        if isEnabled {
                            showSubcategoryChecklist = true
                        }
                    }
                }
            }

            voiceAliasEditor(
                title: "Add Command",
                defaults: ["add"],
                storage: $addCommandAliasesStorage,
                draft: $newAddCommandAlias,
                placeholder: "pack"
            )
            voiceAliasEditor(
                title: "Done Command",
                defaults: ["done"],
                storage: $doneCommandAliasesStorage,
                draft: $newDoneCommandAlias,
                placeholder: "finish"
            )
            voiceAliasEditor(
                title: "Cancel Command",
                defaults: ["restart"],
                storage: $cancelCommandAliasesStorage,
                draft: $newCancelCommandAlias,
                placeholder: "scratch"
            )
        }
    }

    private var manageCleanupSection: some View {
        let emptyCategories = store.emptyCategories()
        let miscItems = store.miscItems()
        let duplicateGroups = store.likelyDuplicateGroups()

        return VStack(alignment: .leading, spacing: 12) {
            manageCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("INVENTORY CLEANUP")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("Find messy areas before changing anything. Duplicate groups are review-only for now.")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.68))
                    if !cleanupStatus.isEmpty {
                        Text(cleanupStatus)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(marker)
                    }
                }
            }

            manageCard {
                VStack(alignment: .leading, spacing: 10) {
                    cleanupHeader(title: "Empty Subcategories", count: emptyCategories.count)
                    if emptyCategories.isEmpty {
                        cleanupEmptyText("No empty subcategories found.")
                    } else {
                        emptyCategoryDeleteList(emptyCategories, limit: 12)
                        Button("Delete empty subcategories") {
                            let deletedCount = store.deleteEmptyCategories()
                            cleanupStatus = deletedCount == 0 ? "No empty subcategories to delete." : "Deleted \(deletedCount) empty subcategories."
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(marker)
                        .cornerRadius(8)
                    }
                }
            }

            manageCard {
                VStack(alignment: .leading, spacing: 10) {
                    cleanupHeader(title: "Misc Items", count: miscItems.count)
                    if miscItems.isEmpty {
                        cleanupEmptyText("No Misc items found.")
                    } else {
                        cleanupPreviewList(miscItems.map(\.text), limit: 8)
                        Button("Open Misc") {
                            selectedTab = .inventory
                            searchText = ""
                            openInventory(at: "Misc", expandCategory: true)
                            closeManageDrawer()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(marker)
                    }
                }
            }

            manageCard {
                VStack(alignment: .leading, spacing: 10) {
                    cleanupHeader(title: "Likely Duplicates", count: duplicateGroups.count)
                    if duplicateGroups.isEmpty {
                        cleanupEmptyText("No likely duplicate groups found.")
                    } else {
                        ForEach(Array(duplicateGroups.prefix(5).enumerated()), id: \.offset) { _, group in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.map(\.text).joined(separator: " / "))
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(ink)
                                    .lineLimit(3)
                                Text(group.map(\.category).joined(separator: " / "))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(ink.opacity(0.52))
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 4)
                        }
                        if duplicateGroups.count > 5 {
                            Text("+ \(duplicateGroups.count - 5) more groups")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(ink.opacity(0.55))
                        }
                    }
                }
            }
        }
    }

    private var manageSortingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            manageCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("SORTING")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("Change category order without changing item names or deleting inventory.")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.68))
                    if !sortingStatus.isEmpty {
                        Text(sortingStatus)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(marker)
                    }
                }
            }

            manageCard {
                VStack(alignment: .leading, spacing: 12) {
                    sortingActionButton(
                        title: "Sort Categories A-Z",
                        description: "Orders every subcategory alphabetically.",
                        systemImage: "textformat.abc"
                    ) {
                        sortingStatus = store.sortCategoriesAlphabetically() ? "Sorted categories A-Z." : "Categories were already A-Z."
                    }
                    Divider().opacity(0.5)
                    sortingActionButton(
                        title: "Use Smart Category Order",
                        description: "Keeps similar main categories together, then sorts subcategories A-Z inside each group.",
                        systemImage: "square.grid.2x2"
                    ) {
                        sortingStatus = store.sortCategoriesBySmartOrder() ? "Applied smart category order." : "Smart order was already applied."
                    }
                }
            }

            manageCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CLOTHING PHOTO GALLERY")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("Swipe through clothing item photos. Cutout images display cleanly when their saved photo already has a transparent or removed background.")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.68))
                    Button {
                        clothingGalleryPresentation = ClothingGalleryPresentation(category: nil, itemID: nil)
                    } label: {
                        Label("Open Gallery", systemImage: "photo.on.rectangle.angled")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(marker)
                    }
                    .buttonStyle(.plain)
                    .disabled(clothingGalleryItems.isEmpty)
                }
            }

            manageCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("BUILT-IN ITEM SORTING")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("Books already sort by author. Shoes and socks already sort by brand when the subcategory name matches those groups.")
                        .font(.system(size: 13))
                        .foregroundColor(ink.opacity(0.68))
                }
            }
        }
    }

    private func cleanupHeader(title: String, count: Int) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.62))
            Spacer()
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.62))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(kraft.opacity(0.65))
                .cornerRadius(9)
        }
    }

    private func cleanupEmptyText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12.5))
            .foregroundColor(ink.opacity(0.58))
    }

    private func cleanupPreviewList(_ values: [String], limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(values.prefix(limit)), id: \.self) { value in
                Text(value)
                    .font(.system(size: 12.5))
                    .foregroundColor(ink)
                    .lineLimit(1)
            }
            if values.count > limit {
                Text("+ \(values.count - limit) more")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(ink.opacity(0.55))
            }
        }
    }

    private func emptyCategoryDeleteList(_ categories: [String], limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(categories.prefix(limit)), id: \.self) { category in
                HStack(spacing: 8) {
                    Text(category)
                        .font(.system(size: 12.5))
                        .foregroundColor(ink)
                        .lineLimit(1)
                    Spacer()
                    Button(role: .destructive) {
                        store.deleteCategory(category)
                        cleanupStatus = "Deleted \(category)."
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(marker)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.72))
                .cornerRadius(8)
            }
            if categories.count > limit {
                Text("+ \(categories.count - limit) more")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(ink.opacity(0.55))
            }
        }
    }

    private func sortingActionButton(title: String, description: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(marker)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(ink)
                    Text(description)
                        .font(.system(size: 12))
                        .foregroundColor(ink.opacity(0.62))
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }

    private func manageCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color.white.opacity(0.72))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(tape.opacity(0.28), lineWidth: 1)
            )
            .cornerRadius(8)
    }

    private func voiceAliasEditor(
        title: String,
        defaults: [String],
        storage: Binding<String>,
        draft: Binding<String>,
        placeholder: String
    ) -> some View {
        let customAliases = commandAliases(from: storage.wrappedValue)
            .filter { alias in !defaults.contains(where: { $0.caseInsensitiveCompare(alias) == .orderedSame }) }
        return manageCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.62))

                VStack(alignment: .leading, spacing: 7) {
                    Text("Built in")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.5))
                    aliasChipRow(defaults, removable: false, storage: storage)
                }

                if !customAliases.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("Custom")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(ink.opacity(0.5))
                        aliasChipRow(customAliases, removable: true, storage: storage)
                    }
                }

                HStack(spacing: 8) {
                    TextField(placeholder, text: draft)
                        .font(.system(size: 13))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(Color.white.opacity(0.9))
                        .cornerRadius(8)
                    Button {
                        addCommandAlias(from: draft, to: storage, defaults: defaults)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .background(marker)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
                }
            }
        }
    }

    private func aliasChipRow(_ aliases: [String], removable: Bool, storage: Binding<String>) -> some View {
        FlowLayout(spacing: 6, rowSpacing: 6) {
            ForEach(aliases, id: \.self) { alias in
                HStack(spacing: 5) {
                    Text(alias)
                        .font(.system(size: 12, weight: .semibold))
                    if removable {
                        Button {
                            removeCommandAlias(alias, from: storage)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .foregroundColor(removable ? marker : ink.opacity(0.65))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.85))
                .cornerRadius(12)
            }
        }
    }

    private var contentsHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("TABLE OF CONTENTS")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.62))
                Text("\(visibleMainCategories.count) main categories")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(ink.opacity(0.5))
            }
            Spacer()
            Menu {
                Toggle("Checklist", isOn: $showSubcategoryChecklist)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(ink.opacity(0.5))
                    .frame(width: 34, height: 28)
            }
            .buttonStyle(.plain)
        }
    }

    private var contentsList: some View {
        VStack(spacing: 12) {
            ForEach(visibleMainCategories, id: \.self) { mainCategory in
                contentsMainCategoryCard(mainCategory)
            }
        }
    }

    private func contentsMainCategoryCard(_ mainCategory: String) -> some View {
        let subcategories = store.categories(in: mainCategory, from: visibleCategories)
        let progress = quantityProgress(for: subcategories)

        return VStack(alignment: .leading, spacing: 12) {
            Button {
                openInventory(at: mainCategory)
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(mainCategory.uppercased())
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(marker)
                        Text("\(subcategories.count) subcategories")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(ink.opacity(0.55))
                    }
                    Spacer()
                    Text(checklistQuantityText(checkedQuantity: progress.checked, totalQuantity: progress.total))
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(kraft.opacity(0.7))
                        .foregroundColor(ink.opacity(0.65))
                        .cornerRadius(10)
                }
            }
            .buttonStyle(.plain)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], spacing: 8) {
                ForEach(subcategories, id: \.self) { subcategory in
                    contentsSubcategoryTile(subcategory)
                }
            }
        }
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var backupTransferSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("EXPORT / DOWNLOAD")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.62))
            Text("Export saves this device's full list. Download imports a Packed backup onto this device.")
                .font(.system(size: 13))
                .foregroundColor(ink.opacity(0.62))

            HStack(spacing: 10) {
                backupActionButton(title: "Export", systemImage: "square.and.arrow.up") {
                    prepareBackupShare()
                }
                backupActionButton(title: "Download", systemImage: "square.and.arrow.down") {
                    isImportingBackup = true
                }
            }

            backupActionButton(title: "Export PDF", systemImage: "doc.richtext") {
                prepareInventoryPDFExport()
            }

            if let backupStatus {
                Text(backupStatus)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(ink.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
        .padding(.top, 4)
    }

    private func backupActionButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(marker)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.9))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(tape.opacity(0.35), lineWidth: 1)
                )
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private func bulkActionButton(title: String, systemImage: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(disabled ? ink.opacity(0.32) : marker)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.white.opacity(disabled ? 0.45 : 0.9))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func selectionButton(isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(isSelected ? marker : ink.opacity(0.35))
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
    }

    private func contentsSubcategoryTile(_ subcategory: String) -> some View {
        let isChecked = store.isCategoryChecked(subcategory)
        let progress = quantityProgress(for: [subcategory])

        return HStack(spacing: 8) {
            if showSubcategoryChecklist {
                Button {
                    updateChecklistWithoutAnimation {
                        store.setCategoryChecked(subcategory, isChecked: !isChecked)
                    }
                } label: {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(isChecked ? marker : ink.opacity(0.35))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            Text(subcategory)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            Button {
                beginAddItem(to: subcategory)
            } label: {
                Text(checklistQuantityText(checkedQuantity: progress.checked, totalQuantity: progress.total))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(ink.opacity(0.6))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(kraft.opacity(0.62))
                    .cornerRadius(9)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.9))
        .foregroundColor(ink.opacity(0.72))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onTapGesture {
            openInventory(at: subcategory, expandCategory: true)
        }
        .onLongPressGesture {
            beginCategoryEdit(subcategory)
        }
    }

    private var inventoryToolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isSelectingInventoryItems ? "\(selectedInventoryItemIDs.count) SELECTED" : "INVENTORY")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.62))
                Spacer()
                Button(isSelectingInventoryItems ? "Done" : "Select") {
                    toggleInventorySelectionMode()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(marker)
                Button {
                    showBulkIntake = true
                } label: {
                    Text("Bulk Intake")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)
                Button {
                    selectedTab = .contents
                    contentsShowsAsk = false
                } label: {
                    Text("Contents")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)
                inventoryOptionsMenu
            }

            if isSelectingInventoryItems {
                HStack(spacing: 8) {
                    bulkActionButton(title: "Move", systemImage: "folder.fill.badge.gearshape", disabled: selectedInventoryItemIDs.isEmpty) {
                        beginBulkMove(selectedInventoryItemIDs)
                    }
                    bulkActionButton(title: "Edit", systemImage: "photo.badge.plus", disabled: selectedInventoryItemIDs.isEmpty) {
                        beginBulkEdit(selectedInventoryItemIDs)
                    }
                    bulkActionButton(title: "Delete", systemImage: "trash.fill", disabled: selectedInventoryItemIDs.isEmpty) {
                        pendingBulkDeleteItemIDs = selectedInventoryItemIDs
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.62))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.35), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private var categoriesSection: some View {
        let snapshot = inventoryViewSnapshot()
        return VStack(spacing: 12) {
            ForEach(snapshot.mainCategories, id: \.self) { mainCategory in
                mainCategoryCard(mainCategory, snapshot: snapshot)
                    .id(mainCategory)
            }
        }
    }

    private var inventoryOptionsMenu: some View {
        Menu {
            Button("Show all") {
                withAnimation(.easeInOut) {
                    collapsedMainCategories.removeAll()
                    collapsedCategories.removeAll()
                }
            }
            Button("Hide all") {
                withAnimation(.easeInOut) {
                    collapsedMainCategories = Set(store.mainCategories(for: store.categories))
                    collapsedCategories = Set(store.categories)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(ink.opacity(0.5))
                .frame(width: 34, height: 28)
        }
        .buttonStyle(.plain)
    }

    private func mainCategoryCard(_ mainCategory: String, snapshot: InventoryViewSnapshot) -> some View {
        let subcategories = snapshot.subcategoriesByMainCategory[mainCategory] ?? []
        let progress = snapshot.progressByMainCategory[mainCategory] ?? (0, 0)
        let isCollapsed = collapsedMainCategories.contains(mainCategory)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(mainCategory.uppercased())
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(marker)
                        .contentShape(Rectangle())
                        .onLongPressGesture {
                            beginMainCategoryEdit(mainCategory)
                        }
                    Text("\(subcategories.count) subcategories")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(ink.opacity(0.55))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    toggleMainCategoryCollapse(mainCategory, subcategories: subcategories)
                }

                Spacer()
                Text(checklistQuantityText(checkedQuantity: progress.checked, totalQuantity: progress.total))
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(kraft.opacity(0.7))
                    .foregroundColor(ink.opacity(0.65))
                    .cornerRadius(10)
            }
            .padding()

            if !isCollapsed {
                VStack(spacing: 12) {
                    ForEach(subcategories, id: \.self) { category in
                        categoryCard(category, snapshot: snapshot)
                            .id(category)
                    }
                    addSubcategoryTile(for: mainCategory)
                }
                .padding([.horizontal, .bottom], 10)
            }
        }
        .background(Color.white.opacity(0.56))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tape.opacity(0.28), lineWidth: 1)
        )
        .cornerRadius(8)
    }

    private func addSubcategoryTile(for mainCategory: String) -> some View {
        Button {
            beginAddSubcategory(to: mainCategory)
        } label: {
            HStack {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                Text("Add subcategory")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(ink.opacity(0.58))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(ink.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
            )
        }
        .buttonStyle(.plain)
    }

    private func categoryCard(_ category: String, snapshot: InventoryViewSnapshot) -> some View {
        let categoryItems = snapshot.displayedItemsByCategory[category] ?? []
        let progress = snapshot.progressByCategory[category] ?? (0, 0)
        let isCollapsed = collapsedCategories.contains(category)

        return VStack(alignment: .leading, spacing: 0) {
            categoryHeader(category, items: categoryItems, checkedQuantityTotal: progress.checked, quantityTotal: progress.total, isCollapsed: isCollapsed)

            if isCollapsed {
                EmptyView()
            } else if categoryItems.isEmpty {
                Text("Nothing packed here yet.")
                    .font(.system(size: 13))
                    .italic()
                    .foregroundColor(ink.opacity(0.5))
                    .padding([.horizontal, .bottom])
            } else {
                categoryItemsList(categoryItems)
                .padding(.bottom, 8)
            }
        }
        .background(Color.white.opacity(0.92))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(tape.opacity(0.18), lineWidth: 1)
        )
        .cornerRadius(6)
        .shadow(color: marker.opacity(0.08), radius: 5, y: 2)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                pendingDeleteCategory = category
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func categoryItemsList(_ items: [InventoryItem]) -> some View {
        if shouldUseIPadLayout {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    itemRow(item)
                        .id(itemScrollID(item))
                    Divider().padding(.leading)
                }
            }
        } else {
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    itemRow(item)
                        .id(itemScrollID(item))
                    Divider().padding(.leading)
                }
            }
        }
    }

    private func categoryHeader(_ category: String, items: [InventoryItem], checkedQuantityTotal: Int, quantityTotal: Int, isCollapsed: Bool) -> some View {
        let itemIDs = Set(items.map(\.id))
        let allVisibleItemsSelected = !itemIDs.isEmpty && itemIDs.isSubset(of: selectedInventoryItemIDs)

        return HStack {
            if isSelectingInventoryItems {
                selectionButton(isSelected: allVisibleItemsSelected) {
                    toggleSubcategorySelection(itemIDs)
                }
            }

            if showSubcategoryChecklist {
                Button {
                    updateChecklistWithoutAnimation {
                        store.setCategoryChecked(category, isChecked: !store.isCategoryChecked(category))
                    }
                } label: {
                    Image(systemName: store.isCategoryChecked(category) ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(store.isCategoryChecked(category) ? marker : ink.opacity(0.35))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }

            Text(category.uppercased())
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(marker.opacity(0.88))
                .contentShape(Rectangle())
                .gesture(
                    TapGesture(count: 2)
                        .onEnded { openClothingGallery(for: category) }
                        .exclusively(before: TapGesture().onEnded { toggleCategoryCollapse(category) })
                )
            Spacer()
            let containingBins = store.storageBins(containing: category)
            if !containingBins.isEmpty {
                Button {
                    categoryBinsPresentation = CategoryBinsPresentation(category: category)
                } label: {
                    inventoryBinPhotoBadge(for: containingBins)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show bins containing \(category)")
            }
            Button {
                beginAddItem(to: category)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(marker)
                    .frame(width: 30, height: 28)
            }
            .buttonStyle(.plain)
            Button {
                beginAddItem(to: category)
            } label: {
                Text(checklistQuantityText(checkedQuantity: checkedQuantityTotal, totalQuantity: quantityTotal))
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(kraft.opacity(0.7))
                    .foregroundColor(ink.opacity(0.65))
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
        }
        .padding()
        .contentShape(Rectangle())
        .onLongPressGesture {
            beginCategoryEdit(category)
        }
    }

    private func inventoryBinPhotoBadge(for bins: [StorageBin]) -> some View {
        HStack(spacing: 5) {
            ForEach(bins.prefix(4)) { bin in
                if let uiImage = ImageCache.shared.image(for: bin.id, data: bin.imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "archivebox")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(marker.opacity(0.82))
                        .frame(width: 34, height: 34)
                        .background(kraft.opacity(0.72))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .frame(height: 36)
    }

    private func itemRow(_ item: InventoryItem) -> some View {
        let display = itemDisplayParts(item)
        let isSelected = selectedInventoryItemIDs.contains(item.id)
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                if isSelectingInventoryItems {
                    selectionButton(isSelected: isSelected) {
                        toggleSelection(item.id, in: &selectedInventoryItemIDs)
                    }
                }

                if showSubcategoryChecklist {
                    let checkedQuantity = store.checkedQuantity(for: item)
                    Button {
                        updateChecklistWithoutAnimation {
                            store.setItemChecked(item, isChecked: !store.isItemChecked(item))
                        }
                    } label: {
                        Image(systemName: checklistIconName(checkedQuantity: checkedQuantity, totalQuantity: item.quantity))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(checkedQuantity > 0 ? marker : ink.opacity(0.35))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(display.name)
                        .font(.system(size: 14.5))
                        .foregroundColor(ink)
                    if let detail = display.detail {
                        Text(detail)
                            .font(.system(size: 12.5))
                            .foregroundColor(ink.opacity(0.62))
                    }
                }
                Spacer()
                quantityPill(for: item)
            }

            if adjustingQuantityID == item.id {
                quantityControl(for: item)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? marker.opacity(0.12) : (highlightedItemID == item.id ? Color.gray.opacity(0.22) : Color.clear))
        )
        .animation(.easeInOut(duration: 0.45), value: highlightedItemID)
        .contentShape(Rectangle())
        .simultaneousGesture(
            TapGesture(count: 2)
                .onEnded { openClothingGallery(at: item) }
        )
        .simultaneousGesture(
            TapGesture()
                .onEnded {
                    if isSelectingInventoryItems {
                        toggleSelection(item.id, in: &selectedInventoryItemIDs)
                    }
                }
        )
        .onLongPressGesture {
            if isSelectingInventoryItems {
                toggleSelection(item.id, in: &selectedInventoryItemIDs)
            } else {
                beginItemEdit(item)
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                pendingDeleteItem = item
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func checklistIconName(checkedQuantity: Int, totalQuantity: Int) -> String {
        if checkedQuantity <= 0 {
            return "circle"
        }
        if checkedQuantity >= totalQuantity {
            return "checkmark.circle.fill"
        }
        return "minus.circle.fill"
    }

    private func checklistQuantityText(checkedQuantity: Int, totalQuantity: Int) -> String {
        checkedQuantity >= totalQuantity ? "\(totalQuantity)" : "\(checkedQuantity)/\(totalQuantity)"
    }

    private func updateChecklistWithoutAnimation(_ update: () -> Void) {
        scrollTarget = nil
        scrollTargetAnchor = .top
        scrollAttempt = 0
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            update()
        }
    }

    private func quantityPill(for item: InventoryItem) -> some View {
        let checkedQuantity = store.checkedQuantity(for: item)
        return Button {
            withAnimation(.easeInOut) {
                adjustingQuantityID = adjustingQuantityID == item.id ? nil : item.id
            }
        } label: {
            Text(showSubcategoryChecklist ? checklistQuantityText(checkedQuantity: checkedQuantity, totalQuantity: item.quantity) : "\(item.quantity)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(kraft)
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }

    private func quantityControl(for item: InventoryItem) -> some View {
        let checkedQuantity = store.checkedQuantity(for: item)
        return VStack(alignment: .trailing, spacing: 6) {
            if showSubcategoryChecklist {
                quantityStepper(
                    label: "Checked",
                    valueText: "\(checkedQuantity)/\(item.quantity)",
                    canDecrease: checkedQuantity > 0,
                    canIncrease: checkedQuantity < item.quantity,
                    decrease: {
                        updateChecklistWithoutAnimation {
                            store.setCheckedQuantity(for: item, quantity: checkedQuantity - 1)
                        }
                    },
                    increase: {
                        updateChecklistWithoutAnimation {
                            store.setCheckedQuantity(for: item, quantity: checkedQuantity + 1)
                        }
                    }
                )
                quantityStepper(
                    label: "Total",
                    valueText: "\(item.quantity)",
                    canDecrease: item.quantity > 1,
                    canIncrease: true,
                    decrease: { store.updateItemQuantity(item, quantity: item.quantity - 1) },
                    increase: { store.updateItemQuantity(item, quantity: item.quantity + 1) }
                )
            } else {
                quantityStepper(
                    label: nil,
                    valueText: "\(item.quantity)",
                    canDecrease: item.quantity > 1,
                    canIncrease: true,
                    decrease: { store.updateItemQuantity(item, quantity: item.quantity - 1) },
                    increase: { store.updateItemQuantity(item, quantity: item.quantity + 1) }
                )
            }

            Button("Done") {
                withAnimation(.easeInOut) {
                    adjustingQuantityID = nil
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
        }
        .foregroundColor(ink)
        .padding(4)
        .background(kraft.opacity(0.85))
        .cornerRadius(8)
        .buttonStyle(.plain)
    }

    private func quantityStepper(
        label: String?,
        valueText: String,
        canDecrease: Bool,
        canIncrease: Bool,
        decrease: @escaping () -> Void,
        increase: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 8) {
            if let label {
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ink.opacity(0.62))
                    .frame(width: 54, alignment: .leading)
            }

            Button(action: decrease) {
                Image(systemName: "minus")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 32)
                    .background(Color.white.opacity(0.75))
                    .cornerRadius(8)
            }
            .disabled(!canDecrease)

            Text(valueText)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(minWidth: 44)

            Button(action: increase) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 32)
                    .background(Color.white.opacity(0.75))
                    .cornerRadius(8)
            }
            .disabled(!canIncrease)
        }
    }

    private var addCategorySection: some View {
        Group {
            if showAddCategory {
                HStack {
                    TextField("e.g. Attic, Fragile, Storage Unit", text: $newCategoryText)
                        .foregroundColor(ink)
                        .tint(marker)
                        .padding(12)
                        .background(Color.white)
                        .cornerRadius(8)
                        .onSubmit(confirmAddCategory)
                    Button("Add", action: confirmAddCategory)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(tape)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }
            } else {
                Button("+ Add a box / category") { showAddCategory = true }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(ink.opacity(0.7))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(style: StrokeStyle(lineWidth: 2, dash: [6]))
                            .foregroundColor(ink.opacity(0.3))
                    )
            }
        }
    }

    // MARK: - Actions

    private func displayedItems(for category: String) -> [InventoryItem] {
        let categoryItems = store.items(for: category)
        let searchedItems: [InventoryItem]
        if normalizedSearchText.isEmpty || matchesSearch(category) {
            searchedItems = categoryItems
        } else {
            searchedItems = categoryItems.filter { matchesSearch($0.text) }
        }

        guard isPackingMode else { return searchedItems }
        return searchedItems.filter(isUnpacked)
    }

    private func isUnpacked(_ item: InventoryItem) -> Bool {
        store.checkedQuantity(for: item) < item.quantity
    }

    private func quantityProgress(for categories: [String]) -> (checked: Int, total: Int) {
        let categorySet = Set(categories)
        var checkedTotal = 0
        var total = 0

        for item in store.items where categorySet.contains(item.category) {
            if !normalizedSearchText.isEmpty, !matchesSearch(item.category), !matchesSearch(item.text) {
                continue
            }
            if isPackingMode, !isUnpacked(item) {
                continue
            }
            checkedTotal += store.checkedQuantity(for: item)
            total += item.quantity
        }

        return (checkedTotal, total)
    }

    private func toggleRecentSelectionMode() {
        isSelectingRecentItems.toggle()
        if !isSelectingRecentItems {
            selectedRecentItemIDs.removeAll()
        }
    }

    private func toggleInventorySelectionMode() {
        isSelectingInventoryItems.toggle()
        if !isSelectingInventoryItems {
            selectedInventoryItemIDs.removeAll()
        }
    }

    private func toggleSelection(_ itemID: UUID, in selection: inout Set<UUID>) {
        if selection.contains(itemID) {
            selection.remove(itemID)
        } else {
            selection.insert(itemID)
        }
    }

    private func toggleSubcategorySelection(_ itemIDs: Set<UUID>) {
        guard !itemIDs.isEmpty else { return }
        if itemIDs.isSubset(of: selectedInventoryItemIDs) {
            selectedInventoryItemIDs.subtract(itemIDs)
        } else {
            selectedInventoryItemIDs.formUnion(itemIDs)
        }
    }

    private func beginBulkMove(_ itemIDs: Set<UUID>) {
        guard !itemIDs.isEmpty else { return }
        bulkMoveItemIDs = itemIDs
        if bulkMoveCategory.isEmpty {
            bulkMoveCategory = store.categories.first ?? ""
        }
    }

    private func cancelBulkMove() {
        bulkMoveItemIDs.removeAll()
        bulkMoveCategory = ""
    }

    private func beginBulkEdit(_ itemIDs: Set<UUID>) {
        guard !itemIDs.isEmpty else { return }
        bulkEditItemIDs = itemIDs
    }

    private func cancelBulkEdit() {
        bulkEditItemIDs.removeAll()
    }

    private func commitBulkMove() {
        guard store.moveItems(withIDs: bulkMoveItemIDs, to: bulkMoveCategory) else { return }
        selectedRecentItemIDs.subtract(bulkMoveItemIDs)
        selectedInventoryItemIDs.subtract(bulkMoveItemIDs)
        cancelBulkMove()
    }

    private func deleteSelectedItems() {
        let deletedIDs = pendingBulkDeleteItemIDs
        store.deleteItems(withIDs: deletedIDs)
        selectedRecentItemIDs.subtract(deletedIDs)
        selectedInventoryItemIDs.subtract(deletedIDs)
        pendingBulkDeleteItemIDs.removeAll()
    }

    private func askPackedResults() -> [AskPackedResult] {
        AskPackedEngine.results(
            store: store,
            question: askQuestion,
            includesChecklist: showSubcategoryChecklist
        )
    }

    private func openAskResult(_ result: AskPackedResult) {
        switch result.target {
        case .item(let itemID):
            guard let item = store.items.first(where: { $0.id == itemID }) else { return }
            openInventory(at: item)
        case .category(let category):
            openInventory(at: category, expandCategory: true)
        case .bin(let binID):
            guard let bin = store.storageBins.first(where: { $0.id == binID }) else { return }
            selectedTab = .bins
            binEditorPresentation = BinEditorPresentation(bin: bin)
        }
    }

    private func matchesSearch(_ text: String) -> Bool {
        guard !searchTokens.isEmpty else { return true }
        let searchable = text.lowercased()
        return searchTokens.allSatisfy { searchable.contains($0) }
    }

    private func itemDisplayParts(_ item: InventoryItem) -> (name: String, detail: String?) {
        if InventoryStore.isBookCategory(item.category),
           let authorLine = InventoryStore.bookAuthorLine(from: item.text) {
            return (InventoryStore.bookTitle(from: item.text), authorLine)
        }

        let text = item.text
        guard let range = text.range(of: #" ?[-–—]? ?(?:expires|exp\.) .*$"#, options: [.regularExpression, .caseInsensitive]) else {
            return (text, nil)
        }

        let name = text[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        let expiration = text[range]
            .replacingOccurrences(of: #"^ ?[-–—]? ?"#, with: "", options: [.regularExpression])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (name, "exp. \(InventoryStore.abbreviatedExpirationDate(from: expiration))")
    }

    private func openInventory(at target: String, expandCategory: Bool = false) {
        if store.categories.contains(target) {
            let mainCategory = store.mainCategory(for: target)
            collapsedMainCategories.remove(mainCategory)
            if expandCategory {
                collapsedCategories.remove(target)
            } else {
                collapsedCategories.insert(target)
            }
        } else {
            collapsedMainCategories.remove(target)
            for category in store.categories(in: target) {
                collapsedCategories.insert(category)
            }
        }

        selectedTab = .inventory
        DispatchQueue.main.async {
            requestScroll(to: target, anchor: .top)
        }
    }

    private func openInventory(at item: InventoryItem) {
        collapseAllInventory()
        let mainCategory = store.mainCategory(for: item.category)
        collapsedMainCategories.remove(mainCategory)
        collapsedCategories.remove(item.category)
        highlightedItemID = item.id

        selectedTab = .inventory
        DispatchQueue.main.async {
            requestScroll(to: item.category, anchor: .top)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
            requestScroll(to: itemScrollID(item), anchor: .center)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if highlightedItemID == item.id {
                highlightedItemID = nil
            }
        }
    }

    private func itemScrollID(_ item: InventoryItem) -> String {
        "item-\(item.id.uuidString)"
    }

    private func requestScroll(to target: String, anchor: UnitPoint) {
        scrollTarget = target
        scrollTargetAnchor = anchor
        scrollAttempt = 0
        scrollRequestID += 1
    }

    private func scrollToTargetIfNeeded(_ proxy: ScrollViewProxy) {
        guard let target = scrollTarget else {
            return
        }

        let requestID = scrollRequestID
        let anchor = scrollTargetAnchor

        DispatchQueue.main.async {
            guard scrollRequestID == requestID, scrollTarget == target else {
                return
            }

            proxy.scrollTo(target, anchor: anchor)
            if scrollAttempt == 0 {
                scrollAttempt = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    guard scrollRequestID == requestID, scrollTarget == target else { return }
                    proxy.scrollTo(target, anchor: anchor)
                    clearScrollRequest(requestID: requestID, target: target)
                }
            } else {
                clearScrollRequest(requestID: requestID, target: target)
            }
        }
    }

    private func clearScrollRequest(requestID: Int, target: String) {
        guard scrollRequestID == requestID, scrollTarget == target else { return }
        scrollTarget = nil
        scrollTargetAnchor = .top
        scrollAttempt = 0
    }

    private func initializeCollapsedInventoryIfNeeded() {
        guard !didInitializeCollapsedInventory else { return }
        guard scrollTarget == nil, highlightedItemID == nil else {
            didInitializeCollapsedInventory = true
            return
        }
        collapseAllInventory()
        didInitializeCollapsedInventory = true
    }

    private func collapseAllInventory() {
        collapsedMainCategories = Set(store.mainCategories(for: store.categories))
        collapsedCategories = Set(store.categories)
    }

    private func toggleCategoryCollapse(_ category: String) {
        withAnimation(.easeInOut) {
            if collapsedCategories.contains(category) {
                collapsedCategories.remove(category)
            } else {
                collapsedCategories.insert(category)
            }
        }
    }

    private func toggleMainCategoryCollapse(_ mainCategory: String, subcategories: [String]? = nil) {
        withAnimation(.easeInOut) {
            if collapsedMainCategories.contains(mainCategory) {
                collapsedMainCategories.remove(mainCategory)
            } else {
                collapsedMainCategories.insert(mainCategory)
                for category in subcategories ?? store.categories(in: mainCategory) {
                    collapsedCategories.insert(category)
                }
            }
        }
    }

    private func beginCategoryEdit(_ category: String) {
        editingCategoryName = category
        editingCategoryText = category
        editingCategoryMainCategory = store.mainCategory(for: category)
    }

    private func commitCategoryEdit(originalName: String) {
        let newName = editingCategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard store.updateCategory(originalName, name: newName, mainCategory: editingCategoryMainCategory) else {
            duplicateWarningText = "Could not rename \(originalName). The name may already exist."
            showDuplicateWarning = true
            return
        }
        if collapsedCategories.remove(originalName) != nil {
            collapsedCategories.insert(newName)
        }
        pendingDeleteCategory = pendingDeleteCategory == originalName ? newName : pendingDeleteCategory
        pendingDeleteContentsCategory = pendingDeleteContentsCategory == originalName ? newName : pendingDeleteContentsCategory
        cancelCategoryEdit()
    }

    private func cancelCategoryEdit() {
        editingCategoryName = nil
        editingCategoryText = ""
        editingCategoryMainCategory = ""
    }

    private func beginMainCategoryEdit(_ mainCategory: String) {
        editingMainCategoryName = mainCategory
        editingMainCategoryText = mainCategory
    }

    private func commitMainCategoryEdit() {
        guard let originalName = editingMainCategoryName else { return }
        let newName = editingMainCategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard store.renameMainCategory(originalName, to: newName) else {
            duplicateWarningText = "Could not rename \(originalName)."
            showDuplicateWarning = true
            return
        }
        if collapsedMainCategories.remove(originalName) != nil {
            collapsedMainCategories.insert(newName)
        }
        cancelMainCategoryEdit()
    }

    private func cancelMainCategoryEdit() {
        editingMainCategoryName = nil
        editingMainCategoryText = ""
    }

    private func beginItemEdit(_ item: InventoryItem) {
        editingItemText = item.text
        editingItemCategory = item.category
        editingItem = item
    }

    private func commitItemEdit(_ item: InventoryItem) {
        if store.updateItem(item, text: editingItemText, category: editingItemCategory) {
            cancelItemEdit()
        } else {
            duplicateWarningText = "\(editingItemText) already exists in \(editingItemCategory)."
            showDuplicateWarning = true
        }
    }

    private func cancelItemEdit() {
        editingItem = nil
        editingItemText = ""
        editingItemCategory = ""
    }

    private func beginAddItem(to category: String) {
        addItemCategory = category
        addItemText = ""
        addItemDetails = []
    }

    private func openClothingGallery(for category: String) {
        guard isClothingGalleryCategory(category), !clothingGalleryItems(in: category).isEmpty else { return }
        clothingGalleryPresentation = ClothingGalleryPresentation(category: category, itemID: nil)
    }

    private func openClothingGallery(at item: InventoryItem) {
        guard !isSelectingInventoryItems,
              item.imageData != nil,
              isClothingGalleryCategory(item.category) else { return }
        clothingGalleryPresentation = ClothingGalleryPresentation(category: item.category, itemID: item.id)
    }

    private func addSearchTextAsItem() {
        let itemText = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !itemText.isEmpty else { return }

        let category = store.categorize(itemText)
        guard store.addItem(from: itemText, category: category, mergeDuplicate: true) else {
            duplicateWarningText = "\(itemText) already exists in \(category)."
            showDuplicateWarning = true
            return
        }

        searchText = ""
        collapsedMainCategories.remove(store.mainCategory(for: category))
        collapsedCategories.remove(category)
        selectedTab = .inventory
        DispatchQueue.main.async {
            requestScroll(to: category, anchor: .top)
        }
    }

    private func commitAddItem(to category: String) {
        let details = addItemDetails.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !details.isEmpty else { return }

        let duplicateTexts = details.map(\.text).filter { store.item(matching: $0, category: category) != nil }
        guard duplicateTexts.isEmpty else {
            duplicateWarningText = "\(duplicateTexts.joined(separator: ", ")) already exists in \(category)."
            showDuplicateWarning = true
            return
        }

        var didSaveMetadata = false
        for detail in details {
            guard store.addItem(from: detail.text, category: category, imageData: detail.imageData) else {
                duplicateWarningText = "\(detail.text) already exists in \(category)."
                showDuplicateWarning = true
                return
            }

            if let addedItem = store.item(matching: detail.text, category: category), detail.metadata.hasValues {
                clothingMetadata[addedItem.id] = detail.metadata
                didSaveMetadata = true
            }
        }

        if didSaveMetadata {
            ClothingGalleryMetadataStore.save(clothingMetadata)
        }
        cancelAddItem()
    }

    private func cancelAddItem() {
        addItemCategory = nil
        addItemText = ""
        addItemDetails = []
    }

    private func beginAddSubcategory(to mainCategory: String) {
        addSubcategoryMainCategory = mainCategory
        newSubcategoryText = ""
    }

    private func confirmAddSubcategory() {
        guard let mainCategory = addSubcategoryMainCategory else { return }
        let subcategory = newSubcategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !subcategory.isEmpty else { return }

        guard store.addCategory(subcategory, mainCategory: mainCategory) else {
            duplicateWarningText = "\(subcategory) already exists."
            showDuplicateWarning = true
            return
        }

        collapsedMainCategories.remove(mainCategory)
        collapsedCategories.insert(subcategory)
        selectedTab = .inventory
        scrollTarget = subcategory
        cancelAddSubcategory()
    }

    private func cancelAddSubcategory() {
        addSubcategoryMainCategory = nil
        newSubcategoryText = ""
    }

    private func closeManageDrawer() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
            showManageDrawer = false
        }
    }

    private func commandWords(defaults: [String], storage: String) -> [String] {
        var words = defaults
        for alias in commandAliases(from: storage) where !words.contains(where: { $0.caseInsensitiveCompare(alias) == .orderedSame }) {
            words.append(alias)
        }
        return words
    }

    private func commandAliases(from storage: String) -> [String] {
        storage
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }

    private func addCommandAlias(from draft: Binding<String>, to storage: Binding<String>, defaults: [String]) {
        let alias = draft.wrappedValue
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            .lowercased()
        guard !alias.isEmpty else { return }
        let protectedWords = defaults.map { $0.lowercased() }
        guard !protectedWords.contains(alias) else {
            draft.wrappedValue = ""
            return
        }

        var aliases = commandAliases(from: storage.wrappedValue)
        guard !aliases.contains(alias) else {
            draft.wrappedValue = ""
            return
        }
        aliases.append(alias)
        storage.wrappedValue = aliases.joined(separator: "|")
        draft.wrappedValue = ""
    }

    private func removeCommandAlias(_ alias: String, from storage: Binding<String>) {
        let aliases = commandAliases(from: storage.wrappedValue)
            .filter { $0.caseInsensitiveCompare(alias) != .orderedSame }
        storage.wrappedValue = aliases.joined(separator: "|")
    }

    private func toggleListening() {
        if speech.isListening {
            speech.stopListening()
        } else {
            startListeningFromMicTab()
        }
    }

    private func consumeMicShortcutIfNeeded() {
        guard shouldStartMicFromShortcut else { return }
        shouldStartMicFromShortcut = false
        selectedTab = .mic
        startListeningFromMicTab()
    }

    private func startListeningFromMicTab() {
        guard !speech.isListening else { return }
        visibleVoiceTranscript = ""
        processedTranscriptCharacterCount = 0
        speech.requestAuthorization { granted in
            if granted {
                speech.startListening()
            } else {
                authDenied = true
            }
        }
    }

    private func handleLiveTranscript(_ transcript: String) {
        if transcript.count < processedTranscriptCharacterCount {
            processedTranscriptCharacterCount = 0
        }

        var startIndex = transcript.index(
            transcript.startIndex,
            offsetBy: min(processedTranscriptCharacterCount, transcript.count)
        )
        var remaining = String(transcript[startIndex...])
        if let restartRange = commandWordRanges(in: remaining, words: cancelCommandWords).last {
            let resetCount = remaining.distance(from: remaining.startIndex, to: restartRange.upperBound)
            processedTranscriptCharacterCount += resetCount
            startIndex = transcript.index(
                transcript.startIndex,
                offsetBy: min(processedTranscriptCharacterCount, transcript.count)
            )
            remaining = String(transcript[startIndex...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            visibleVoiceTranscript = remaining
            micStatus = "Cleared. Listening..."
            guard !remaining.isEmpty else { return }
        }
        if let nextRange = commandWordRanges(in: remaining, words: ["next"]).first {
            let completedText = String(remaining[..<nextRange.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !completedText.isEmpty {
                _ = applySpokenCommand(completedText, showDuplicateAlert: false)
            }
            let processedCount = remaining.distance(from: remaining.startIndex, to: nextRange.upperBound)
            processedTranscriptCharacterCount += processedCount
            startIndex = transcript.index(
                transcript.startIndex,
                offsetBy: min(processedTranscriptCharacterCount, transcript.count)
            )
            remaining = String(transcript[startIndex...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            visibleVoiceTranscript = remaining
            micStatus = "Added. Listening..."
            guard !remaining.isEmpty else { return }
        }
        if !commandWordRanges(in: remaining, words: doneCommandWords).isEmpty {
            stoppedByDoneCommand = true
            speech.stopListening()
            return
        }
        let addRanges = commandWordRanges(in: remaining, words: addCommandWords)

        guard addRanges.count >= 2, let lastAddRange = addRanges.last else {
            visibleVoiceTranscript = remaining.trimmingCharacters(in: .whitespacesAndNewlines)
            return
        }

        let completedText = String(remaining[..<lastAddRange.lowerBound])
        for segment in addCommandSegments(in: completedText) {
            _ = applySpokenCommand(segment, showDuplicateAlert: false)
        }

        let processedRemainderCount = remaining.distance(from: remaining.startIndex, to: lastAddRange.lowerBound)
        processedTranscriptCharacterCount += processedRemainderCount
        visibleVoiceTranscript = String(remaining[lastAddRange.lowerBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func commitTranscriptIfNeeded() {
        var text = unprocessedTranscriptText()
        if stoppedByDoneCommand {
            text = removingCommandWords(doneCommandWords, from: text)
            stoppedByDoneCommand = false
        }

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            micStatus = "Tap the mic and say: add item to category"
            speech.transcript = ""
            visibleVoiceTranscript = ""
            processedTranscriptCharacterCount = 0
            return
        }

        _ = applySpokenCommand(text, showDuplicateAlert: true)
        speech.transcript = ""
        visibleVoiceTranscript = ""
        processedTranscriptCharacterCount = 0
    }

    private func unprocessedTranscriptText() -> String {
        let transcript = speech.transcript
        guard processedTranscriptCharacterCount > 0, transcript.count >= processedTranscriptCharacterCount else {
            return transcript
        }

        let startIndex = transcript.index(transcript.startIndex, offsetBy: processedTranscriptCharacterCount)
        return String(transcript[startIndex...])
    }

    @discardableResult
    private func applySpokenCommand(_ text: String, showDuplicateAlert: Bool) -> Bool {
        let trimmed = normalizedVoiceCommandText(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        if applyCreateSubcategoryCommand(trimmed) {
            micStatus = "Created subcategory"
            return true
        }

        if applyQuantityCommand(trimmed) {
            micStatus = "Updated quantity"
            return true
        }

        if applyMoveSubcategoryCommand(trimmed) {
            micStatus = "Moved subcategory"
            return true
        }

        if applyMoveItemCommand(trimmed) {
            micStatus = "Moved item"
            return true
        }

        if applyExpirationCommand(trimmed) {
            micStatus = "Updated expiration date"
            return true
        }

        if applyClothingMetadataCommand(trimmed) {
            micStatus = "Updated clothing details"
            return true
        }

        if let count = applyAddItemsWithClothingMetadataCommand(trimmed) {
            if count == 0 {
                if showDuplicateAlert {
                    duplicateWarningText = "That item already exists in the selected category."
                    showDuplicateWarning = true
                }
                micStatus = "Duplicate skipped"
                return false
            }
            micStatus = count == 1 ? "Added 1 item with details" : "Added \(count) items with details"
            return true
        }

        let count = store.addItems(fromVoiceCommand: trimmed, fallbackCategory: nil)
        if count == 0 {
            if showDuplicateAlert {
                duplicateWarningText = "That item already exists in the selected category."
                showDuplicateWarning = true
            }
            micStatus = "Duplicate skipped"
            return false
        }

        micStatus = count == 1 ? "Added 1 item" : "Added \(count) items"
        return true
    }

    private func addCommandSegments(in text: String) -> [String] {
        let ranges = commandWordRanges(in: text, words: addCommandWords)
        guard !ranges.isEmpty else { return [] }

        var segments: [String] = []
        for index in ranges.indices {
            let start = ranges[index].lowerBound
            let end = index + 1 < ranges.count ? ranges[index + 1].lowerBound : text.endIndex
            let segment = String(text[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !segment.isEmpty {
                segments.append(segment)
            }
        }
        return segments
    }

    private func commandWordRanges(in text: String, word: String) -> [Range<String.Index>] {
        let escapedWord = NSRegularExpression.escapedPattern(for: word)
        guard let regex = try? NSRegularExpression(pattern: #"(?i)\b\#(escapedWord)\b"#) else {
            return []
        }
        let nsRange = NSRange(location: 0, length: (text as NSString).length)
        return regex.matches(in: text, range: nsRange).compactMap { Range($0.range, in: text) }
    }

    private func commandWordRanges(in text: String, words: [String]) -> [Range<String.Index>] {
        words
            .flatMap { commandWordRanges(in: text, word: $0) }
            .sorted { $0.lowerBound < $1.lowerBound }
    }

    private func normalizedVoiceCommandText(_ text: String) -> String {
        addCommandWords.dropFirst().reduce(text) { result, alias in
            replacingCommandWord(alias, in: result, with: "add")
        }
    }

    private func removingCommandWords(_ words: [String], from text: String) -> String {
        words.reduce(text) { result, word in
            replacingCommandWord(word, in: result, with: "")
        }
    }

    private func replacingCommandWord(_ word: String, in text: String, with replacement: String) -> String {
        let escapedWord = NSRegularExpression.escapedPattern(for: word)
        let pattern = #"(?i)\b\#(escapedWord)\b"#
        return text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }

    private func applyCreateSubcategoryCommand(_ text: String) -> Bool {
        let patterns = [
            #"create subcategory ["“]?(.+?)["”]?\s+and add it to ["“]?(.+?)["”]?$"#,
            #"create subcategory ["“]?(.+?)["”]?\s+in ["“]?(.+?)["”]?$"#
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }

            let nsText = text as NSString
            let range = NSRange(location: 0, length: nsText.length)
            guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 else {
                continue
            }

            let subcategory = cleanSpokenValue(nsText.substring(with: match.range(at: 1)))
            let mainCategory = resolvedMainCategory(cleanSpokenValue(nsText.substring(with: match.range(at: 2))))
            return store.addCategory(subcategory, mainCategory: mainCategory)
        }

        return false
    }

    private func applyMoveItemCommand(_ text: String) -> Bool {
        let pattern = #"move ["“]?(.+?)["”]?\s+to ["“]?(.+?)["”]?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return false
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 else {
            return false
        }

        let itemName = cleanSpokenValue(nsText.substring(with: match.range(at: 1)))
        let category = cleanSpokenValue(nsText.substring(with: match.range(at: 2)))
        return store.moveItem(named: itemName, to: category)
    }

    private func applyMoveSubcategoryCommand(_ text: String) -> Bool {
        let pattern = #"move subcategory ["“]?(.+?)["”]?\s+to ["“]?(.+?)["”]?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return false
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 else {
            return false
        }

        let subcategory = cleanSpokenValue(nsText.substring(with: match.range(at: 1)))
        let mainCategory = resolvedMainCategory(cleanSpokenValue(nsText.substring(with: match.range(at: 2))))
        return store.moveCategory(subcategory, toMainCategory: mainCategory)
    }

    private func applyQuantityCommand(_ text: String) -> Bool {
        if let command = setQuantityCommand(from: text) {
            return store.setQuantity(for: command.item, quantity: command.quantity)
        }

        return false
    }

    private func setQuantityCommand(from text: String) -> (item: String, quantity: Int)? {
        let patterns = [
            #"set (.+?) quantity to (.+)$"#,
            #"set quantity of (.+?) to (.+)$"#,
            #"set (.+?) to (.+)$"#,
            #"(.+?) quantity (.+)$"#
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let nsText = text as NSString
            let range = NSRange(location: 0, length: nsText.length)
            guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 else {
                continue
            }
            let item = nsText.substring(with: match.range(at: 1))
            let quantityText = cleanSpokenValue(nsText.substring(with: match.range(at: 2)))
            let quantity = Int(quantityText) ?? spokenQuantityValue(quantityText) ?? 1
            return (item, quantity)
        }

        return nil
    }

    private func spokenQuantityValue(_ text: String) -> Int? {
        let words = text.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return nil }
        let small = [
            "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
            "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
            "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
            "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19
        ]
        let tens = [
            "twenty": 20, "thirty": 30, "forty": 40, "fourty": 40,
            "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90
        ]
        var total = 0
        for word in words where word != "and" {
            if let value = small[word] ?? tens[word] {
                total += value
            } else {
                return nil
            }
        }
        return total > 0 ? total : nil
    }

    private func applyExpirationCommand(_ text: String) -> Bool {
        let pattern = #"add expiration date (.+?) to (.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return false
        }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 else {
            return false
        }

        let expirationDate = nsText.substring(with: match.range(at: 1))
        let itemName = nsText.substring(with: match.range(at: 2))
        return store.updateExpirationDate(for: itemName, expirationDate: expirationDate)
    }

    private func applyAddItemsWithClothingMetadataCommand(_ text: String) -> Int? {
        let commands = addCommandsWithClothingMetadata(from: text)
        guard !commands.isEmpty else { return nil }

        var addedCount = 0
        var didSaveMetadata = false
        for command in commands {
            let resolvedCategory = store.voiceResolvedCategory(command.category, item: command.item)
            guard store.addItem(from: command.item, category: resolvedCategory, quantity: command.quantity, mergeDuplicate: true) else {
                continue
            }
            addedCount += 1

            guard command.metadata.hasValues,
                  let addedItem = store.item(matching: command.item, category: resolvedCategory) else {
                continue
            }
            clothingMetadata[addedItem.id] = command.metadata
            didSaveMetadata = true
        }

        if didSaveMetadata {
            ClothingGalleryMetadataStore.save(clothingMetadata)
        }
        return addedCount
    }

    private func addCommandsWithClothingMetadata(from text: String) -> [(item: String, category: String, quantity: Int?, metadata: ClothingGalleryMetadata)] {
        if let batch = updateCategoryAddCommandWithMetadata(from: text) {
            return batch
        }
        if let single = addToCategoryCommandWithMetadata(from: text) {
            return [single]
        }
        return []
    }

    private func updateCategoryAddCommandWithMetadata(from text: String) -> [(item: String, category: String, quantity: Int?, metadata: ClothingGalleryMetadata)]? {
        let pattern = #"\bupdate\s+(.+?)\s+add\s+(.+)$"#
        guard let match = firstRegexMatch(pattern: pattern, in: text) else { return nil }
        let nsText = text as NSString
        let category = cleanSpokenValue(nsText.substring(with: match.range(at: 1)))
        let itemsText = nsText.substring(with: match.range(at: 2))
        let commands = splitVoiceListItems(from: itemsText).compactMap { itemSegment -> (item: String, category: String, quantity: Int?, metadata: ClothingGalleryMetadata)? in
            let detail = itemSegmentWithClothingMetadata(from: itemSegment)
            let parsed = spokenItemAndQuantity(from: detail.item)
            guard !parsed.item.isEmpty, !category.isEmpty else { return nil }
            return (parsed.item, category, parsed.quantity, detail.metadata)
        }
        guard commands.contains(where: { $0.metadata.hasValues }) else { return nil }
        return commands
    }

    private func addToCategoryCommandWithMetadata(from text: String) -> (item: String, category: String, quantity: Int?, metadata: ClothingGalleryMetadata)? {
        let patterns = [
            #"\badd\s+(.+?)\s+to\s+(.+?)\s+with\s+(.+)$"#,
            #"\badd\s+(.+?)\s+with\s+(.+?)\s+to\s+(.+)$"#,
            #"\badd\s+(.+?)\s+to\s+(.+)$"#
        ]

        for pattern in patterns {
            guard let match = firstRegexMatch(pattern: pattern, in: text) else { continue }
            let nsText = text as NSString
            let rawItem = cleanSpokenValue(nsText.substring(with: match.range(at: 1)))
            let rawCategory: String
            let rawDetails: String?
            if match.numberOfRanges == 4, pattern.contains(#"\s+to\s+(.+?)\s+with"#) {
                rawCategory = cleanSpokenValue(nsText.substring(with: match.range(at: 2)))
                rawDetails = cleanSpokenValue(nsText.substring(with: match.range(at: 3)))
            } else if match.numberOfRanges == 4 {
                rawDetails = cleanSpokenValue(nsText.substring(with: match.range(at: 2)))
                rawCategory = cleanSpokenValue(nsText.substring(with: match.range(at: 3)))
            } else {
                rawDetails = nil
                rawCategory = cleanSpokenValue(nsText.substring(with: match.range(at: 2)))
            }

            let detail = rawDetails.map { detailsText in
                var metadata = ClothingGalleryMetadata()
                metadata.size = clothingSizeValue(from: detailsText) ?? ""
                let fits = clothingFitsValue(in: detailsText)
                metadata.fits = fits.didSet ? fits.value : nil
                return (item: rawItem, metadata: metadata)
            } ?? itemSegmentWithClothingMetadata(from: rawItem)
            guard detail.metadata.hasValues else { continue }
            let parsed = spokenItemAndQuantity(from: detail.item)
            return (parsed.item, rawCategory, parsed.quantity, detail.metadata)
        }

        return nil
    }

    private func itemSegmentWithClothingMetadata(from text: String) -> (item: String, metadata: ClothingGalleryMetadata) {
        var item = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        var metadata = ClothingGalleryMetadata()

        if let sizeMatch = firstRegexMatch(pattern: #"\s+(?:with\s+)?size\s+(.+?)(?=\s+fits\s+(?:yes|no|unknown)\b|$)"#, in: item) {
            let nsItem = item as NSString
            metadata.size = normalizedClothingSize(nsItem.substring(with: sizeMatch.range(at: 1)))
            item = nsItem.replacingCharacters(in: sizeMatch.range(at: 0), with: "")
        }

        let fits = clothingFitsValue(in: item)
        if fits.didSet {
            metadata.fits = fits.value
            item = item.replacingOccurrences(of: #"\s+fits\s+(?:yes|no|unknown)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
        }

        return (cleanSpokenValue(item), metadata)
    }

    private func clothingSizeValue(from text: String) -> String? {
        guard let match = firstRegexMatch(pattern: #"(?:^|\s)size\s+(.+?)(?=\s+fits\s+(?:yes|no|unknown)\b|$)"#, in: text) else {
            return nil
        }
        return normalizedClothingSize((text as NSString).substring(with: match.range(at: 1)))
    }

    private func clothingFitsValue(in text: String) -> (value: Bool?, didSet: Bool) {
        guard let match = firstRegexMatch(pattern: #"(?:^|\s)fits\s+(yes|no|unknown)\b"#, in: text) else {
            return (nil, false)
        }
        let value = cleanSpokenValue((text as NSString).substring(with: match.range(at: 1)))
        return (fitsValue(from: value), true)
    }

    private func normalizedClothingSize(_ text: String) -> String {
        let value = cleanSpokenValue(text).lowercased()
        let sizes = [
            "extra small": "XS", "x small": "XS", "xs": "XS",
            "small": "S", "s": "S",
            "medium": "M", "m": "M",
            "large": "L", "l": "L",
            "extra large": "XL", "x large": "XL", "xl": "XL",
            "extra extra large": "XXL", "xxl": "XXL"
        ]
        return sizes[value] ?? cleanSpokenValue(text)
    }

    private func splitVoiceListItems(from text: String) -> [String] {
        text
            .replacingOccurrences(of: #"\s+(?:and|&)\s+"#, with: "|", options: [.regularExpression, .caseInsensitive])
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)) }
            .filter { !$0.isEmpty }
    }

    private func spokenItemAndQuantity(from text: String) -> (item: String, quantity: Int?) {
        let trimmed = cleanSpokenValue(text)
        if let match = firstRegexMatch(pattern: #"^(\d+)\s+(?:of\s+)?(.+)$"#, in: trimmed) {
            let nsText = trimmed as NSString
            return (cleanSpokenValue(nsText.substring(with: match.range(at: 2))), Int(nsText.substring(with: match.range(at: 1))))
        }

        let words = trimmed.split(separator: " ").map(String.init)
        if let ofIndex = words.firstIndex(where: { $0.caseInsensitiveCompare("of") == .orderedSame }),
           ofIndex > 0,
           ofIndex < words.index(before: words.endIndex),
           let quantity = spokenQuantityValue(words[0..<ofIndex].joined(separator: " ")) {
            return (words[words.index(after: ofIndex)...].joined(separator: " "), quantity)
        }

        for endIndex in stride(from: min(4, words.count - 1), through: 1, by: -1) {
            let quantityWords = words[0..<endIndex].joined(separator: " ")
            guard let quantity = spokenQuantityValue(quantityWords) else { continue }
            return (words[endIndex...].joined(separator: " "), quantity)
        }

        return (trimmed, nil)
    }

    private func firstRegexMatch(pattern: String, in text: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    private func applyClothingMetadataCommand(_ text: String) -> Bool {
        let commands = clothingMetadataCommands(from: text)
        for command in commands {
            guard let item = store.item(matching: command.itemName) else { continue }
            var itemMetadata = clothingMetadata[item.id] ?? ClothingGalleryMetadata()
            if let size = command.size {
                itemMetadata.size = size
            }
            if command.didSetFits {
                itemMetadata.fits = command.fits
            }
            clothingMetadata[item.id] = itemMetadata
            ClothingGalleryMetadataStore.save(clothingMetadata)
            return true
        }
        return false
    }

    private func clothingMetadataCommands(from text: String) -> [(itemName: String, size: String?, fits: Bool?, didSetFits: Bool)] {
        let patterns: [(String, (NSString, NSTextCheckingResult) -> (String, String?, Bool?, Bool))] = [
            (#"set size (.+?) for (.+)$"#, { nsText, match in
                (cleanSpokenValue(nsText.substring(with: match.range(at: 2))), cleanSpokenValue(nsText.substring(with: match.range(at: 1))), nil, false)
            }),
            (#"set (.+?) size to (.+)$"#, { nsText, match in
                (cleanSpokenValue(nsText.substring(with: match.range(at: 1))), cleanSpokenValue(nsText.substring(with: match.range(at: 2))), nil, false)
            }),
            (#"set fits (yes|no|unknown) for (.+)$"#, { nsText, match in
                let value = cleanSpokenValue(nsText.substring(with: match.range(at: 1)))
                return (cleanSpokenValue(nsText.substring(with: match.range(at: 2))), nil, fitsValue(from: value), true)
            }),
            (#"set (.+?) fits (yes|no|unknown)$"#, { nsText, match in
                let value = cleanSpokenValue(nsText.substring(with: match.range(at: 2)))
                return (cleanSpokenValue(nsText.substring(with: match.range(at: 1))), nil, fitsValue(from: value), true)
            })
        ]

        var commands: [(itemName: String, size: String?, fits: Bool?, didSetFits: Bool)] = []
        for (pattern, transform) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let nsText = text as NSString
            let range = NSRange(location: 0, length: nsText.length)
            if let match = regex.firstMatch(in: text, range: range), match.numberOfRanges == 3 {
                commands.append(transform(nsText, match))
            }
        }
        return commands
    }

    private func fitsValue(from text: String) -> Bool? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value == "yes" { return true }
        if value == "no" { return false }
        return nil
    }

    private func resolvedMainCategory(_ spokenCategory: String) -> String {
        let trimmed = spokenCategory.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        if let exact = store.mainCategoryOptions.first(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }

        let spokenTokens = Set(trimmed.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if let tokenMatch = store.mainCategoryOptions.first(where: { mainCategory in
            let categoryTokens = Set(mainCategory.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
            return !spokenTokens.isEmpty && spokenTokens.isSubset(of: categoryTokens)
        }) {
            return tokenMatch
        }

        return trimmed
    }

    private func cleanSpokenValue(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }

    private func confirmAddCategory() {
        let category = newCategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !category.isEmpty else { return }
        guard store.addCategory(category, mainCategory: "Other") else {
            duplicateWarningText = "\(category) already exists."
            showDuplicateWarning = true
            return
        }

        collapsedMainCategories.remove("Other")
        collapsedCategories.insert(category)
        showAddCategory = false
        newCategoryText = ""
        DispatchQueue.main.async {
            requestScroll(to: category, anchor: .top)
        }
    }

    private func prepareBackupExport() {
        do {
            backupDocument = InventoryBackupDocument(data: try store.backupData(clothingMetadata: clothingMetadata))
            isExportingBackup = true
        } catch {
            backupStatus = "Backup export failed: \(error.localizedDescription)"
        }
    }

    private func prepareBackupShare() {
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(backupFileName())
            try? FileManager.default.removeItem(at: url)
            try store.backupData(clothingMetadata: clothingMetadata).write(to: url, options: [.atomic])
            backupShareFile = ShareFile(url: url)
            backupStatus = "Backup ready to export"
        } catch {
            backupStatus = "Backup export failed: \(error.localizedDescription)"
        }
    }

    private func backupFileName() -> String {
        "Packed Backup.json"
    }

    private func prepareInventoryPDFExport() {
        inventoryPDFDocument = InventoryPDFDocument(data: InventoryPDFRenderer.render(store: store))
        isExportingInventoryPDF = true
    }

    private func importBackup(from result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let backup = try decoder.decode(InventoryBackup.self, from: data)
            try store.importBackupData(data)
            let importedItemIDs = Set(store.items.map(\.id))
            clothingMetadata = (backup.clothingMetadata ?? [:]).filter { importedItemIDs.contains($0.key) && $0.value.hasValues }
            ClothingGalleryMetadataStore.save(clothingMetadata)
            collapseAllInventory()
            backupStatus = "Backup imported"
        } catch {
            backupStatus = "Backup import failed"
        }
    }

}

private struct BulkMoveItemsView: View {
    let itemCount: Int
    let categories: [String]
    @Binding var selectedCategory: String
    let onCancel: () -> Void
    let onMove: () -> Void

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)
    private let tape = Color(red: 0.77, green: 0.57, blue: 0.18)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MOVE ITEMS")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.62))
                    Text("\(itemCount) selected")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(marker)
                }
                Spacer()
                Button("Cancel", action: onCancel)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ink.opacity(0.62))
            }

            Menu {
                ForEach(categories, id: \.self) { category in
                    Button(category) {
                        selectedCategory = category
                    }
                }
            } label: {
                HStack {
                    Text(selectedCategory.isEmpty ? "Choose subcategory" : selectedCategory)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(ink)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(marker)
                }
                .padding()
                .background(Color.white.opacity(0.86))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(tape.opacity(0.32), lineWidth: 1)
                )
                .cornerRadius(8)
            }

            Button(action: onMove) {
                Label("Move selected items", systemImage: "folder.fill.badge.gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(marker)
                    .cornerRadius(8)
            }
            .disabled(selectedCategory.isEmpty)
            .opacity(selectedCategory.isEmpty ? 0.45 : 1)
        }
        .padding(20)
        .background(.ultraThinMaterial)
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let proposedWidth = rowWidth == 0 ? size.width : rowWidth + spacing + size.width
            if proposedWidth > maxWidth, rowWidth > 0 {
                totalWidth = max(totalWidth, rowWidth)
                totalHeight += rowHeight + rowSpacing
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = proposedWidth
                rowHeight = max(rowHeight, size.height)
            }
        }

        totalWidth = max(totalWidth, rowWidth)
        totalHeight += rowHeight
        return CGSize(width: min(totalWidth, maxWidth), height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + rowSpacing
                rowHeight = 0
            }

            subview.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

private struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct InventoryBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .data] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct InventoryPDFDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private enum InventoryPDFRenderer {
    static func render(store: InventoryStore) -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        let margin: CGFloat = 42
        let bodyFont = UIFont.monospacedSystemFont(ofSize: 10, weight: .regular)
        let titleFont = UIFont.systemFont(ofSize: 22, weight: .bold)
        let headingFont = UIFont.systemFont(ofSize: 14, weight: .bold)
        return renderer.pdfData { context in
            var y = margin

            func drawText(_ text: String, font: UIFont, color: UIColor = .black, spacing: CGFloat = 6) {
                let width = pageBounds.width - margin * 2
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let rect = NSString(string: text).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes,
                    context: nil
                )
                if y + rect.height > pageBounds.height - margin {
                    context.beginPage()
                    y = margin
                }
                NSString(string: text).draw(
                    with: CGRect(x: margin, y: y, width: width, height: rect.height),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attributes,
                    context: nil
                )
                y += rect.height + spacing
            }

            context.beginPage()
            drawText("PACKED Inventory", font: titleFont, color: UIColor(red: 0.70, green: 0.23, blue: 0.18, alpha: 1), spacing: 12)
            drawText("\(store.totalQuantity) items across \(store.categories.count) subcategories", font: bodyFont, color: .darkGray, spacing: 18)

            for mainCategory in store.mainCategories(for: store.categories) {
                let subcategories = store.categories(in: mainCategory)
                drawText(mainCategory.uppercased(), font: headingFont, color: UIColor(red: 0.70, green: 0.23, blue: 0.18, alpha: 1), spacing: 8)
                for category in subcategories {
                    let items = store.items(for: category)
                    guard !items.isEmpty else { continue }
                    drawText("  \(category) (\(items.reduce(0) { $0 + $1.quantity }))", font: bodyFont, color: .black, spacing: 4)
                    for item in items {
                        let quantity = item.quantity > 1 ? " x\(item.quantity)" : ""
                        drawText("    - \(item.text)\(quantity)", font: bodyFont, color: .darkGray, spacing: 2)
                    }
                    y += 4
                }
                y += 8
            }
        }
    }
}

private struct ClothingGalleryView: View {
    let items: [InventoryItem]
    let initialCategory: String?
    let initialItemID: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var selectedItemID: UUID?
    @State private var selectedCategory = ""
    @State private var metadata: [UUID: ClothingGalleryMetadata] = ClothingGalleryMetadataStore.load()
    @State private var isEditingMetadata = false
    @GestureState private var carouselDragOffset: CGFloat = 0

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)
    private let kraft = Color(red: 0.91, green: 0.86, blue: 0.78)

    private var categories: [String] {
        Array(Set(items.map(\.category))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var filteredItems: [InventoryItem] {
        guard !selectedCategory.isEmpty else { return items }
        return items.filter { $0.category == selectedCategory }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let cardWidth = min(geometry.size.width * 0.62, 330)
                let cardHeight = max(340, geometry.size.height * 0.52)

                VStack(spacing: 14) {
                    categoryPicker
                        .padding(.horizontal)
                    carouselStage(width: cardWidth, height: cardHeight)

                    selectedItemLabel
                        .frame(minHeight: 118)
                        .padding(.horizontal)
                    Spacer(minLength: 16)
                }
                .padding(.top, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.ignoresSafeArea())
            }
            .onAppear(perform: initializeSelection)
            .onChange(of: selectedCategory) { _, _ in
                guard let selectedItemID,
                      filteredItems.contains(where: { $0.id == selectedItemID }) else {
                    selectedItemID = filteredItems.first?.id
                    return
                }
            }
            .sheet(isPresented: $isEditingMetadata) {
                if let selectedItem {
                    ClothingMetadataEditor(
                        item: selectedItem,
                        metadata: Binding(
                            get: { metadata[selectedItem.id] ?? ClothingGalleryMetadata() },
                            set: { newValue in
                                metadata[selectedItem.id] = newValue
                                ClothingGalleryMetadataStore.save(metadata)
                            }
                        )
                    )
                    .presentationDetents([.height(320)])
                    .presentationDragIndicator(.visible)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .foregroundColor(marker)
                }
                ToolbarItem(placement: .principal) {
                    Text("Clothing Gallery")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(ink)
                }
            }
            .toolbarBackground(kraft.opacity(0.92), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    private var categoryPicker: some View {
        ZStack {
            Text(selectedCategory.isEmpty ? "Clothing" : selectedCategory)
                .font(.system(size: 34, weight: .bold))
                .foregroundColor(marker.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 48)

            HStack {
                Spacer()
                Menu {
                    Button("All") { selectedCategory = "" }
                    ForEach(categories, id: \.self) { category in
                        Button(category) { selectedCategory = category }
                    }
                } label: {
                    Image(systemName: "chevron.down.circle")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(ink.opacity(0.65))
                }
            }
        }
    }

    private var selectedItem: InventoryItem? {
        guard let selectedItemID else { return filteredItems.first }
        return filteredItems.first { $0.id == selectedItemID } ?? filteredItems.first
    }

    private var selectedItemLabel: some View {
        let itemMetadata = selectedItem.flatMap { metadata[$0.id] } ?? ClothingGalleryMetadata()
        return VStack(spacing: 7) {
            Text(selectedItem?.text ?? "")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(ink)
                .multilineTextAlignment(.center)
            HStack(spacing: 10) {
                detailChip(title: "Size", value: itemMetadata.size.isEmpty ? "-" : itemMetadata.size)
                detailChip(title: "Fits", value: itemMetadata.fitsText)
            }
            Button("Edit details") {
                isEditingMetadata = selectedItem != nil
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(marker)
        }
    }

    private func detailChip(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.5))
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(ink)
        }
        .frame(minWidth: 82)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(kraft.opacity(0.52))
        .cornerRadius(10)
    }

    private var selectedIndex: Int {
        guard let selectedItemID else { return 0 }
        return filteredItems.firstIndex { $0.id == selectedItemID } ?? 0
    }

    private func carouselStage(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
                let distance = index - selectedIndex
                if abs(distance) <= 2 {
                    carouselItem(item, width: width, height: height)
                        .scaleEffect(distance == 0 ? 1.0 : 0.72)
                        .opacity(distance == 0 ? 1.0 : 0.58)
                        .offset(x: CGFloat(distance) * width * 0.54 + carouselDragOffset)
                        .zIndex(Double(10 - abs(distance)))
                        .allowsHitTesting(abs(distance) <= 1)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(Rectangle())
        .gesture(carouselDragGesture(width: width))
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: selectedItemID)
    }

    private func carouselItem(_ item: InventoryItem, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            if let uiImage = ImageCache.shared.image(for: item.id, data: item.imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 12)
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
                selectedItemID = item.id
            }
        }
    }

    private func carouselDragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 20)
            .updating($carouselDragOffset) { value, state, _ in
                state = value.translation.width
            }
            .onEnded { value in
                let threshold = width * 0.18
                guard !filteredItems.isEmpty else { return }

                if value.translation.width < -threshold {
                    moveCarouselSelection(by: 1)
                } else if value.translation.width > threshold {
                    moveCarouselSelection(by: -1)
                }
            }
    }

    private func moveCarouselSelection(by step: Int) {
        let nextIndex = min(max(selectedIndex + step, 0), filteredItems.count - 1)
        selectedItemID = filteredItems[nextIndex].id
    }

    private func initializeSelection() {
        selectedCategory = initialCategory.flatMap { categories.contains($0) ? $0 : nil } ?? ""
        if let initialItemID, filteredItems.contains(where: { $0.id == initialItemID }) {
            selectedItemID = initialItemID
        } else {
            selectedItemID = filteredItems.first?.id
        }
    }
}

struct ClothingGalleryMetadata: Codable, Equatable {
    var size = ""
    var fits: Bool?

    var hasValues: Bool {
        !size.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || fits != nil
    }

    var fitsText: String {
        guard let fits else { return "-" }
        return fits ? "Yes" : "No"
    }
}

enum ClothingGalleryMetadataStore {
    private static let key = "packed.clothingGalleryMetadata"

    static func load() -> [UUID: ClothingGalleryMetadata] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([UUID: ClothingGalleryMetadata].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func save(_ metadata: [UUID: ClothingGalleryMetadata]) {
        if let data = try? JSONEncoder().encode(metadata) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

private struct ClothingMetadataEditor: View {
    let item: InventoryItem
    @Binding var metadata: ClothingGalleryMetadata
    @Environment(\.dismiss) private var dismiss

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            sheetHeader(title: "Clothing Details", cancel: { dismiss() })
            Text(item.text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(ink.opacity(0.72))
            TextField("Size", text: $metadata.size)
                .textFieldStyle(.roundedBorder)
                .foregroundColor(ink)
                .tint(marker)
            Picker("Fits", selection: Binding(
                get: { metadata.fits.map { $0 ? "yes" : "no" } ?? "unknown" },
                set: { value in
                    metadata.fits = value == "unknown" ? nil : (value == "yes")
                }
            )) {
                Text("Unknown").tag("unknown")
                Text("Yes").tag("yes")
                Text("No").tag("no")
            }
            .pickerStyle(.segmented)
            sheetSaveButton(title: "Done", action: { dismiss() }, disabled: false)
        }
        .padding()
        .background(Color.clear)
    }
}



private struct CategoryEditView: View {
    let category: String
    @Binding var draftName: String
    @Binding var selectedMainCategory: String
    let mainCategoryOptions: [String]
    let onCancel: () -> Void
    let onSave: () -> Void
    let onDelete: () -> Void

    @FocusState private var textFieldFocused: Bool

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: "Edit Subcategory", cancel: onCancel)
                editActionRow(deleteTitle: "Delete", saveTitle: "Save", saveDisabled: saveDisabled, onDelete: onDelete, onSave: saveIfValid)

                VStack(alignment: .leading, spacing: 8) {
                    Text("SUBCATEGORY NAME")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.58))
                    TextField("Subcategory name", text: $draftName)
                        .foregroundColor(ink)
                        .tint(marker)
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(Color.white.opacity(0.9))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(marker.opacity(0.18), lineWidth: 1)
                        )
                        .cornerRadius(8)
                        .focused($textFieldFocused)
                        .submitLabel(.done)
                        .onSubmit(saveIfValid)
                }
                .padding()
                .background(Color.white.opacity(0.72))
                .cornerRadius(8)

                VStack(alignment: .leading, spacing: 8) {
                    Text("MAIN CATEGORY")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.58))
                    Menu {
                        ForEach(mainCategoryOptions, id: \.self) { mainCategory in
                            Button(mainCategory) {
                                selectedMainCategory = mainCategory
                            }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 10) {
                            Text(selectedMainCategory)
                                .font(.system(size: 22, weight: .regular))
                                .foregroundColor(ink)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(marker.opacity(0.82))
                        }
                        .frame(maxWidth: .infinity, minHeight: 96, alignment: .center)
                        .padding(.horizontal, 12)
                    }
                    .background(Color.white.opacity(0.9))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(marker.opacity(0.18), lineWidth: 1)
                    )
                    .cornerRadius(8)
                }
                .padding()
                .background(Color.white.opacity(0.72))
                .cornerRadius(8)
            }
            .padding()
            .padding(.horizontal)
        }
        .background(Color.clear)
        .onAppear {
            if selectedMainCategory.isEmpty {
                selectedMainCategory = mainCategoryOptions.first ?? ""
            }
        }
    }

    private var saveDisabled: Bool {
        draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedMainCategory.isEmpty
    }

    private func saveIfValid() {
        guard !saveDisabled else { return }
        onSave()
    }
}

func sheetHeader(title: String, cancel: @escaping () -> Void) -> some View {
    HStack {
        Text(title)
            .font(.system(size: 18, weight: .semibold))
            .foregroundColor(Color(red: 0.23, green: 0.18, blue: 0.13))
        Spacer()
        Button("Cancel", action: cancel)
            .foregroundColor(Color(red: 0.23, green: 0.18, blue: 0.13).opacity(0.65))
    }
}

func sheetSaveButton(title: String, action: @escaping () -> Void, disabled: Bool) -> some View {
    HStack {
        Spacer()
        Button(title, action: action)
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(disabled ? Color(red: 0.23, green: 0.18, blue: 0.13).opacity(0.25) : Color(red: 0.70, green: 0.23, blue: 0.18))
            .foregroundColor(.white)
            .cornerRadius(8)
            .disabled(disabled)
    }
}

func editActionRow(
    deleteTitle: String,
    saveTitle: String,
    saveDisabled: Bool,
    onDelete: @escaping () -> Void,
    onSave: @escaping () -> Void
) -> some View {
    HStack(spacing: 12) {
        Button(role: .destructive, action: onDelete) {
            Label(deleteTitle, systemImage: "trash")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Color(red: 0.70, green: 0.23, blue: 0.18))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.72))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)

        Spacer()

        Button(action: onSave) {
            Label(saveTitle, systemImage: "checkmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(saveDisabled ? Color.gray.opacity(0.45) : Color(red: 0.70, green: 0.23, blue: 0.18))
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .disabled(saveDisabled)
    }
}

#Preview {
    ContentView()
}
