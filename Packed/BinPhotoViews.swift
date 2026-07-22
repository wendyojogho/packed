//
//  BinPhotoViews.swift
//  Packed
//

import SwiftUI
import PhotosUI
import UIKit

struct BinPhotoPresentationItem: Identifiable {
    let category: String
    let photo: BinCategoryPhoto

    var id: String {
        "\(category)-\(photo.id.uuidString)"
    }
}

struct BinPhotoEditPresentation: Identifiable {
    let selectedItemID: String

    var id: String { selectedItemID }
}

struct BinAllPhotosPresentation: Identifiable {
    let binID: UUID
    let binName: String
    let items: [BinPhotoPresentationItem]

    var id: UUID { binID }
}

struct FullBinPhotoPresentation: Identifiable {
    let photo: BinCategoryPhoto

    var id: UUID { photo.id }
}
struct StorageBinPhotoEditorSelection: Identifiable {
    let id = UUID()
    let category: String?
    let photoIndex: Int?
    let label: String
    let image: UIImage
}

struct StorageBinEditView: View {
    @ObservedObject var store: InventoryStore
    let bin: StorageBin?
    let onCancel: () -> Void
    let onSave: (String, String, Data?, [String], [String: [BinCategoryPhoto]]) -> Void
    let onDelete: (StorageBin) -> Void

    @State private var name: String
    @State private var location: String
    @State private var imageData: Data?
    @State private var categoryPhotos: [String: [BinCategoryPhoto]]
    @State private var newCategoryPhotoLabels: [String: String]
    @State private var selectedCategories: Set<String>
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedCategoryPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoCategory: String?
    @State private var photoEditorSelection: StorageBinPhotoEditorSelection?
    @State private var fullPhotoPresentation: FullBinPhotoPresentation?

    private let photoCacheID: UUID
    private let kraft = Color(red: 0.91, green: 0.86, blue: 0.78)
    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    init(
        store: InventoryStore,
        bin: StorageBin?,
        onCancel: @escaping () -> Void,
        onSave: @escaping (String, String, Data?, [String], [String: [BinCategoryPhoto]]) -> Void,
        onDelete: @escaping (StorageBin) -> Void
    ) {
        self.store = store
        self.bin = bin
        self.onCancel = onCancel
        self.onSave = onSave
        self.onDelete = onDelete
        self.photoCacheID = bin?.id ?? UUID()
        _name = State(initialValue: bin?.name ?? "")
        _location = State(initialValue: bin?.location ?? "")
        _imageData = State(initialValue: bin?.imageData)
        _categoryPhotos = State(initialValue: bin?.categoryPhotos ?? [:])
        _newCategoryPhotoLabels = State(initialValue: [:])
        _selectedCategories = State(initialValue: Set(bin?.categories ?? []))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: bin == nil ? "New Bin" : "Edit Bin", cancel: onCancel)
                if let bin {
                    editActionRow(
                        deleteTitle: "Delete",
                        saveTitle: "Save",
                        saveDisabled: saveDisabled,
                        onDelete: { onDelete(bin) },
                        onSave: save
                    )
                }

                fieldSection(title: "BIN NAME") {
                    TextField("Grey 30 gallon storage bin", text: $name)
                        .foregroundColor(ink)
                        .tint(marker)
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(Color.white.opacity(0.9))
                        .cornerRadius(8)
                }

                fieldSection(title: "LOCATION") {
                    TextField("Closet, garage, under bed", text: $location)
                        .foregroundColor(ink)
                        .tint(marker)
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(Color.white.opacity(0.9))
                        .cornerRadius(8)
                }

                photoSection
                subcategorySection

                sheetSaveButton(title: bin == nil ? "Create Bin" : "Save Bin", action: save, disabled: saveDisabled)
            }
            .padding()
            .padding(.horizontal)
        }
        .background(Color.clear)
        .onChange(of: selectedPhotoItem) { _, newItem in
            loadSelectedPhoto(newItem, category: nil)
        }
        .onChange(of: selectedCategoryPhotoItem) { _, newItem in
            loadSelectedPhoto(newItem, category: selectedPhotoCategory)
        }
        .sheet(item: $photoEditorSelection) { selection in
            PhotoAdjustmentView(
                image: selection.image,
                initialLabel: selection.label,
                showsLabelField: selection.category != nil
            ) { adjustedData, label, baseImageData in
                if let category = selection.category {
                    let storedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let photoIndex = selection.photoIndex,
                       categoryPhotos[category]?.indices.contains(photoIndex) == true {
                        categoryPhotos[category]?[photoIndex].imageData = adjustedData
                        categoryPhotos[category]?[photoIndex].baseImageData = baseImageData
                        categoryPhotos[category]?[photoIndex].label = storedLabel
                    } else {
                        categoryPhotos[category, default: []].append(BinCategoryPhoto(imageData: adjustedData, baseImageData: baseImageData, label: storedLabel))
                        newCategoryPhotoLabels[category] = ""
                    }
                } else {
                    imageData = adjustedData
                }
                photoEditorSelection = nil
                selectedPhotoItem = nil
                selectedCategoryPhotoItem = nil
                selectedPhotoCategory = nil
            } onCancel: {
                photoEditorSelection = nil
                selectedPhotoItem = nil
                selectedCategoryPhotoItem = nil
                selectedPhotoCategory = nil
            }
            .presentationDetents([.fraction(0.75), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(item: $fullPhotoPresentation) { presentation in
            FullBinPhotoView(photo: presentation.photo)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.clear)
        }
    }

    private var saveDisabled: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var photoSection: some View {
        fieldSection(title: "BIN PHOTO") {
            VStack(alignment: .leading, spacing: 10) {
                if let uiImage = ImageCache.shared.image(for: photoCacheID, data: imageData) {
                    Button {
                        photoEditorSelection = StorageBinPhotoEditorSelection(category: nil, photoIndex: nil, label: "", image: uiImage)
                    } label: {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label(imageData == nil ? "Add Photo" : "Change Photo", systemImage: "photo")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(marker)
                    }
                    .buttonStyle(.plain)

                    if imageData != nil {
                        Button("Remove") {
                            imageData = nil
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(marker)
                    }
                }
            }
        }
    }

    private var subcategorySection: some View {
        fieldSection(title: "SUBCATEGORIES") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.mainCategoryOptions, id: \.self) { mainCategory in
                    let subcategories = store.categories(in: mainCategory)
                    if !subcategories.isEmpty {
                        Text(mainCategory.uppercased())
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(ink.opacity(0.52))
                            .padding(.top, 4)
                        ForEach(subcategories, id: \.self) { category in
                            subcategoryPhotoRow(category)
                        }
                    }
                }
            }
        }
    }

    private func subcategoryPhotoRow(_ category: String) -> some View {
        let isSelected = selectedCategories.contains(category)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                toggleCategory(category)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(isSelected ? marker : ink.opacity(0.35))
                        .frame(width: 24, height: 24)
                    Text(category)
                        .font(.system(size: 13.5))
                        .foregroundColor(ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 5)
            }
            .buttonStyle(.plain)

            if isSelected {
                VStack(alignment: .leading, spacing: 8) {
                    let photos = categoryPhotos[category] ?? []
                    if !photos.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                                    if let uiImage = ImageCache.shared.image(for: photo.id, data: photo.imageData) {
                                        ZStack(alignment: .topTrailing) {
                                            Button {
                                                fullPhotoPresentation = FullBinPhotoPresentation(photo: photo)
                                            } label: {
                                                BinPhotoThumbnail(photo: photo, size: 72)
                                            }
                                            .buttonStyle(.plain)

                                            HStack(spacing: 4) {
                                                Button {
                                                    photoEditorSelection = StorageBinPhotoEditorSelection(
                                                        category: category,
                                                        photoIndex: index,
                                                        label: photo.label,
                                                        image: UIImage(data: photo.baseImageData ?? photo.imageData) ?? uiImage
                                                    )
                                                } label: {
                                                    Image(systemName: "pencil.circle.fill")
                                                        .font(.system(size: 17, weight: .semibold))
                                                        .foregroundColor(marker)
                                                        .background(Color.white.clipShape(Circle()))
                                                }
                                                .buttonStyle(.plain)

                                                Button {
                                                    removeCategoryPhoto(category, at: index)
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .font(.system(size: 17, weight: .semibold))
                                                        .foregroundColor(marker)
                                                        .background(Color.white.clipShape(Circle()))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .offset(x: 6, y: -6)
                                        }
                                        .padding(.top, 6)
                                        .padding(.trailing, 34)
                                    }
                                }
                            }
                        }
                    }

                    HStack(spacing: 10) {
                        TextField("#", text: Binding(
                            get: { newCategoryPhotoLabels[category] ?? "" },
                            set: { newCategoryPhotoLabels[category] = String($0.prefix(4)) }
                        ))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink)
                        .tint(marker)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 58)
                        .keyboardType(.numbersAndPunctuation)

                        PhotosPicker(selection: $selectedCategoryPhotoItem, matching: .images) {
                            Label("Add Photo", systemImage: "photo")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(marker)
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded {
                            selectedPhotoCategory = category
                        })
                    }
                }
                .padding(.leading, 34)
                .padding(.bottom, 4)
            }
        }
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

    private func toggleCategory(_ category: String) {
        if selectedCategories.contains(category) {
            selectedCategories.remove(category)
            categoryPhotos.removeValue(forKey: category)
        } else {
            selectedCategories.insert(category)
        }
    }

    private func removeCategoryPhoto(_ category: String, at index: Int) {
        guard categoryPhotos[category]?.indices.contains(index) == true else { return }
        categoryPhotos[category]?.remove(at: index)
        if categoryPhotos[category]?.isEmpty == true {
            categoryPhotos.removeValue(forKey: category)
        }
    }

    private func save() {
        let sortedCategories = selectedCategories.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        onSave(
            name,
            location,
            imageData,
            sortedCategories,
            categoryPhotos.filter { sortedCategories.contains($0.key) }
        )
    }

    private func loadSelectedPhoto(_ pickerItem: PhotosPickerItem?, category: String?) {
        guard let pickerItem else { return }
        Task {
            guard let data = try? await pickerItem.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            await MainActor.run {
                let label = category.flatMap { newCategoryPhotoLabels[$0] } ?? ""
                photoEditorSelection = StorageBinPhotoEditorSelection(
                    category: category,
                    photoIndex: nil,
                    label: label.trimmingCharacters(in: .whitespacesAndNewlines),
                    image: image
                )
            }
        }
    }
}

struct CategoryBinsView: View {
    let category: String
    let bins: [StorageBin]
    let onOpenBin: (StorageBin) -> Void
    let onOpenCategory: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)
    private let kraft = Color(red: 0.91, green: 0.86, blue: 0.78)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: "Bins", cancel: { dismiss() })
                Text(category)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(marker)

                ForEach(bins) { bin in
                    Button {
                        onOpenBin(bin)
                    } label: {
                        HStack(spacing: 12) {
                            if let uiImage = ImageCache.shared.image(for: bin.id, data: bin.imageData) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 58, height: 58)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                Image(systemName: "archivebox")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(marker.opacity(0.72))
                                    .frame(width: 58, height: 58)
                                    .background(kraft.opacity(0.72))
                                    .cornerRadius(8)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(bin.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ink)
                                if !bin.location.isEmpty {
                                    Text(bin.location)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(ink.opacity(0.55))
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(ink.opacity(0.35))
                        }
                        .padding()
                        .background(Color.white.opacity(0.72))
                        .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    onOpenCategory(category)
                } label: {
                    Label("Open Subcategory", systemImage: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(marker)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.8))
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
            }
            .padding()
        }
        .background(Color.clear)
    }
}

struct BinAllPhotosView: View {
    let binName: String
    let items: [BinPhotoPresentationItem]
    let onSavePhoto: (BinPhotoPresentationItem, Data, String, Data?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fullPhotoPresentation: FullBinPhotoPresentation?
    @State private var photoEditPresentation: BinPhotoEditPresentation?

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)
    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sheetHeader(title: "Bin Photos", cancel: { dismiss() })
                VStack(alignment: .leading, spacing: 4) {
                    Text(binName)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(marker)
                    Text("\(items.count) photos")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(ink.opacity(0.55))
                }

                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 14) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            BinPhotoDisplay(photo: item.photo, contentMode: .fit)
                                .frame(maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .background(Color.black.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(item.category)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(ink.opacity(0.72))
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .contentShape(Rectangle())
                        .simultaneousGesture(TapGesture().onEnded {
                            fullPhotoPresentation = FullBinPhotoPresentation(photo: item.photo)
                        })
                        .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                            openPhotoEditor(for: item)
                        })
                    }
                }
            }
            .padding()
        }
        .background(Color.clear)
        .sheet(item: $fullPhotoPresentation) { presentation in
            FullBinPhotoView(photo: presentation.photo)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.clear)
        }
        .sheet(item: $photoEditPresentation) { presentation in
            BinPhotoPagedEditView(
                items: items,
                initialItemID: presentation.selectedItemID,
                onSavePhoto: { item, imageData, label, baseImageData in
                    onSavePhoto(item, imageData, label, baseImageData)
                    photoEditPresentation = nil
                },
                onCancel: {
                    photoEditPresentation = nil
                }
            )
            .presentationDetents([.fraction(0.75), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
    }

    private func openPhotoEditor(for item: BinPhotoPresentationItem) {
        photoEditPresentation = BinPhotoEditPresentation(selectedItemID: item.id)
    }
}

private struct BinPhotoPagedEditView: View {
    let items: [BinPhotoPresentationItem]
    let onSavePhoto: (BinPhotoPresentationItem, Data, String, Data?) -> Void
    let onCancel: () -> Void

    @State private var selectedItemID: String

    init(
        items: [BinPhotoPresentationItem],
        initialItemID: String,
        onSavePhoto: @escaping (BinPhotoPresentationItem, Data, String, Data?) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.items = items
        self.onSavePhoto = onSavePhoto
        self.onCancel = onCancel
        _selectedItemID = State(initialValue: initialItemID)
    }

    var body: some View {
        TabView(selection: $selectedItemID) {
            ForEach(items) { item in
                if let image = editImage(for: item) {
                    PhotoAdjustmentView(
                        image: image,
                        initialLabel: item.photo.label,
                        showsLabelField: true
                    ) { imageData, label, baseImageData in
                        onSavePhoto(item, imageData, label, baseImageData)
                    } onCancel: {
                        onCancel()
                    }
                    .tag(item.id)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        sheetHeader(title: "Adjust Photo", cancel: onCancel)
                        Text(item.category)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.secondary)
                        Text("This photo could not be opened.")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .padding()
                    .tag(item.id)
                }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: items.count > 1 ? .automatic : .never))
    }

    private func editImage(for item: BinPhotoPresentationItem) -> UIImage? {
        let editImageData = item.photo.baseImageData ?? item.photo.imageData
        return UIImage(data: editImageData)
    }
}

struct BinCategoryPhotosView: View {
    let binName: String
    let category: String
    let photos: [BinCategoryPhoto]
    @Environment(\.dismiss) private var dismiss
    @State private var fullPhotoPresentation: FullBinPhotoPresentation?

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: "Photos", cancel: { dismiss() })
                VStack(alignment: .leading, spacing: 4) {
                    Text(category)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(marker)
                    Text(binName)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(ink.opacity(0.55))
                }

                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(photos) { photo in
                            Button {
                                fullPhotoPresentation = FullBinPhotoPresentation(photo: photo)
                            } label: {
                                BinPhotoThumbnail(photo: photo, size: 180, contentMode: .fit)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding()
        }
        .background(Color.clear)
        .sheet(item: $fullPhotoPresentation) { presentation in
            FullBinPhotoView(photo: presentation.photo)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.clear)
        }
    }
}

private struct FullBinPhotoView: View {
    let photo: BinCategoryPhoto
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            sheetHeader(title: "Photo", cancel: { dismiss() })
            Spacer(minLength: 0)
            BinPhotoDisplay(photo: photo, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Spacer(minLength: 0)
        }
        .padding()
        .background(Color.clear)
    }
}

private struct BinPhotoThumbnail: View {
    let photo: BinCategoryPhoto
    let size: CGFloat
    var contentMode: ContentMode = .fill

    var body: some View {
        BinPhotoDisplay(photo: photo, contentMode: contentMode)
            .frame(width: size, height: size)
            .background(Color.black.opacity(contentMode == .fit ? 0.08 : 0))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct BinPhotoDisplay: View {
    let photo: BinCategoryPhoto
    var contentMode: ContentMode = .fit

    private var uiImage: UIImage? {
        ImageCache.shared.image(for: photo.id, data: photo.imageData)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .overlay(alignment: .bottomTrailing) {
                        if photo.baseImageData == nil,
                           !photo.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(photo.label)
                                .font(.custom("MarkerFelt-Wide", size: 54))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.72), radius: 2, x: 0, y: 1)
                                .padding(.trailing, 2)
                                .padding(.bottom, -2)
                        }
                    }
            }
        }
    }
}

extension UIImage {
    func renderedWithBottomRightLabel(_ label: String) -> Data? {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLabel.isEmpty else {
            return jpegData(compressionQuality: 0.9) ?? pngData()
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let renderedImage = renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))

            let shortestSide = min(size.width, size.height)
            let fontSize = max(48, shortestSide * 0.26)
            let font = UIFont(name: "MarkerFelt-Wide", size: fontSize) ?? UIFont.systemFont(ofSize: fontSize, weight: .heavy)
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.72)
            shadow.shadowBlurRadius = max(2, fontSize * 0.035)
            shadow.shadowOffset = CGSize(width: 0, height: 1)

            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor.white,
                .strokeColor: UIColor.black.withAlphaComponent(0.22),
                .strokeWidth: -2.4,
                .shadow: shadow
            ]
            let attributedLabel = NSString(string: trimmedLabel)
            let labelSize = attributedLabel.size(withAttributes: attributes)
            let padding = max(2, shortestSide * 0.008)
            let labelRect = CGRect(
                x: size.width - labelSize.width - padding,
                y: size.height - labelSize.height - padding * 0.5,
                width: labelSize.width,
                height: labelSize.height
            )
            attributedLabel.draw(in: labelRect, withAttributes: attributes)
        }

        return renderedImage.jpegData(compressionQuality: 0.9) ?? renderedImage.pngData()
    }
}
