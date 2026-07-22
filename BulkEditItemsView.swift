import SwiftUI
import PhotosUI
import UIKit

private struct BulkEditPhotoEditorSelection: Identifiable {
    let id = UUID()
    let itemID: UUID
    let image: UIImage
}

struct BulkEditItemsView: View {
    @ObservedObject var store: InventoryStore
    let itemIDs: Set<UUID>
    @Binding var metadata: [UUID: ClothingGalleryMetadata]
    let onDone: () -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoItemID: UUID?
    @State private var photoEditorSelection: BulkEditPhotoEditorSelection?
    @State private var draftNames: [UUID: String] = [:]
    @State private var statusText = ""

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    private var selectedItems: [InventoryItem] {
        store.items
            .filter { itemIDs.contains($0.id) }
            .sorted { $0.text.localizedStandardCompare($1.text) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: "Mass Edit", cancel: onDone)
                if !statusText.isEmpty {
                    Text(statusText)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(marker)
                }
                ForEach(selectedItems) { item in
                    itemEditor(item)
                }
                sheetSaveButton(title: "Done", action: commitAndClose, disabled: false)
            }
            .padding()
            .padding(.horizontal)
        }
        .background(Color.clear)
        .onAppear(perform: syncDraftNames)
        .onChange(of: selectedItems.map(\.id)) { _, _ in
            syncDraftNames()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            loadSelectedPhoto(newItem)
        }
        .sheet(item: $photoEditorSelection) { selection in
            PhotoAdjustmentView(image: selection.image) { adjustedData, _, _ in
                if let item = store.items.first(where: { $0.id == selection.itemID }) {
                    store.updateItemPhoto(item, imageData: adjustedData)
                }
                photoEditorSelection = nil
                selectedPhotoItem = nil
                selectedPhotoItemID = nil
            } onCancel: {
                photoEditorSelection = nil
                selectedPhotoItem = nil
                selectedPhotoItemID = nil
            }
            .presentationDetents([.fraction(0.75), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
    }

    private func itemEditor(_ item: InventoryItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Item name", text: draftNameBinding(for: item))
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(ink)
                .tint(marker)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
                .onSubmit {
                    commitNameChange(for: item)
                }

            Text(item.category)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.52))

            if let imageData = item.imageData, let uiImage = UIImage(data: imageData) {
                Button {
                    photoEditorSelection = BulkEditPhotoEditorSelection(itemID: item.id, image: uiImage)
                } label: {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label(item.imageData == nil ? "Add Photo" : "Change Photo", systemImage: "photo")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture().onEnded {
                    selectedPhotoItemID = item.id
                })

                if item.imageData != nil {
                    Button("Remove") {
                        store.updateItemPhoto(item, imageData: nil)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(marker)
                }
            }

            clothingDetailsFields(metadata: metadataBinding(for: item.id), ink: ink, marker: marker)
        }
        .padding()
        .background(Color.white.opacity(0.72))
        .cornerRadius(8)
    }

    private func draftNameBinding(for item: InventoryItem) -> Binding<String> {
        Binding(
            get: { draftNames[item.id] ?? item.text },
            set: { draftNames[item.id] = $0 }
        )
    }

    private func syncDraftNames() {
        for item in selectedItems where draftNames[item.id] == nil {
            draftNames[item.id] = item.text
        }
        draftNames = draftNames.filter { itemIDs.contains($0.key) }
    }

    @discardableResult
    private func commitNameChange(for item: InventoryItem) -> Bool {
        let draftName = (draftNames[item.id] ?? item.text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draftName.isEmpty else {
            statusText = "Item names cannot be blank."
            return false
        }
        guard draftName != item.text else { return true }
        guard store.updateItem(item, text: draftName, category: item.category) else {
            statusText = "\(draftName) already exists in \(item.category)."
            return false
        }
        draftNames[item.id] = draftName
        statusText = "Saved name changes."
        return true
    }

    private func commitAndClose() {
        for item in selectedItems {
            guard commitNameChange(for: item) else { return }
        }
        onDone()
    }

    private func metadataBinding(for itemID: UUID) -> Binding<ClothingGalleryMetadata> {
        Binding(
            get: { metadata[itemID] ?? ClothingGalleryMetadata() },
            set: { newValue in
                metadata[itemID] = newValue
                ClothingGalleryMetadataStore.save(metadata)
            }
        )
    }

    private func loadSelectedPhoto(_ pickerItem: PhotosPickerItem?) {
        guard let pickerItem, let itemID = selectedPhotoItemID else { return }
        Task {
            guard let data = try? await pickerItem.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            await MainActor.run {
                photoEditorSelection = BulkEditPhotoEditorSelection(itemID: itemID, image: image)
            }
        }
    }
}
