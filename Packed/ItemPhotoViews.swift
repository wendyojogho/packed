//
//  ItemPhotoViews.swift
//  Packed
//

import SwiftUI
import PhotosUI
import UIKit
import Vision

private struct CameraCaptureView: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImage: (UIImage) -> Void
        let onCancel: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onImage = onImage
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            guard let image = info[.originalImage] as? UIImage else {
                onCancel()
                return
            }
            onImage(image)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}

struct AddItemDraftDetail: Identifiable, Equatable {
    let id: UUID
    var text: String
    var imageData: Data?
    var metadata: ClothingGalleryMetadata

    init(id: UUID = UUID(), text: String, imageData: Data? = nil, metadata: ClothingGalleryMetadata = ClothingGalleryMetadata()) {
        self.id = id
        self.text = text
        self.imageData = imageData
        self.metadata = metadata
    }
}

private struct AddItemPhotoEditorSelection: Identifiable {
    let id = UUID()
    let detailID: UUID
    let image: UIImage
}

struct AddItemView: View {
    let category: String
    @Binding var draftText: String
    @Binding var itemDetails: [AddItemDraftDetail]
    let onCancel: () -> Void
    let onSave: () -> Void

    @FocusState private var textFieldFocused: Bool
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoDetailID: UUID?
    @State private var photoEditorSelection: AddItemPhotoEditorSelection?
    @State private var isShowingCameraCapture = false
    @State private var showCameraSetupAlert = false

    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sheetHeader(title: "Add Item", cancel: onCancel)
                Text(category)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(ink.opacity(0.55))
                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .topLeading) {
                        if draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("Item names")
                                .foregroundColor(ink.opacity(0.32))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 10)
                        }
                        TextEditor(text: $draftText)
                            .foregroundColor(ink)
                            .tint(marker)
                            .frame(minHeight: 96)
                            .scrollContentBackground(.hidden)
                            .background(Color.white.opacity(0.92))
                            .focused($textFieldFocused)
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(marker.opacity(0.16), lineWidth: 1)
                    )
                    .cornerRadius(8)
                }

                addItemDetailsSection
                sheetSaveButton(title: saveButtonTitle, action: saveIfValid, disabled: saveDisabled)
            }
            .padding()
        }
        .background(Color.clear)
        .onAppear(perform: syncItemDetails)
        .onChange(of: draftText) { _, _ in
            syncItemDetails()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            loadSelectedPhoto(newItem)
        }
        .sheet(item: $photoEditorSelection) { selection in
            PhotoAdjustmentView(image: selection.image) { adjustedData, _, _ in
                updateDetail(selection.detailID) { detail in
                    detail.imageData = adjustedData
                }
                photoEditorSelection = nil
                selectedPhotoItem = nil
                selectedPhotoDetailID = nil
            } onCancel: {
                photoEditorSelection = nil
                selectedPhotoItem = nil
                selectedPhotoDetailID = nil
            }
            .presentationDetents([.fraction(0.75), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: $isShowingCameraCapture) {
            CameraCaptureView { image in
                presentCameraImage(image)
            } onCancel: {
                isShowingCameraCapture = false
                selectedPhotoDetailID = nil
            }
            .ignoresSafeArea()
        }
        .alert("Camera setup needed", isPresented: $showCameraSetupAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Add Privacy - Camera Usage Description to the Packed target Info settings before using the camera.")
        }
    }

    private var addItemDetailsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach($itemDetails) { $detail in
                addItemDetailSection(detail: $detail)
            }
        }
    }

    private func addItemDetailSection(detail: Binding<AddItemDraftDetail>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(detail.wrappedValue.text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(ink)
                .lineLimit(2)

            Text("ITEM PHOTO")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.58))

            if let uiImage = ImageCache.shared.image(for: detail.wrappedValue.id, data: detail.wrappedValue.imageData) {
                Button {
                    photoEditorSelection = AddItemPhotoEditorSelection(detailID: detail.wrappedValue.id, image: uiImage)
                } label: {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label(detail.wrappedValue.imageData == nil ? "Add Photo" : "Change Photo", systemImage: "photo")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture().onEnded {
                    selectedPhotoDetailID = detail.wrappedValue.id
                })

                Button {
                    selectedPhotoDetailID = detail.wrappedValue.id
                    presentCameraCapture()
                } label: {
                    Label("Take Pic", systemImage: "camera")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)

                if detail.wrappedValue.imageData != nil {
                    Button("Remove") {
                        detail.wrappedValue.imageData = nil
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(marker)
                }
            }

            clothingDetailsFields(metadata: detail.metadata, ink: ink, marker: marker)
        }
        .padding()
        .background(Color.white.opacity(0.72))
        .cornerRadius(8)
    }

    private var itemNames: [String] {
        draftText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var saveButtonTitle: String {
        itemNames.count > 1 ? "Add \(itemNames.count) Items" : "Add"
    }

    private var saveDisabled: Bool {
        itemDetails.isEmpty
    }

    private func saveIfValid() {
        guard !saveDisabled else { return }
        onSave()
    }

    private func syncItemDetails() {
        itemDetails = itemNames.map { name in
            if var existing = itemDetails.first(where: { $0.text.caseInsensitiveCompare(name) == .orderedSame }) {
                existing.text = name
                return existing
            }
            return AddItemDraftDetail(text: name)
        }
    }

    private func updateDetail(_ id: UUID, update: (inout AddItemDraftDetail) -> Void) {
        guard let index = itemDetails.firstIndex(where: { $0.id == id }) else { return }
        update(&itemDetails[index])
    }

    private func loadSelectedPhoto(_ pickerItem: PhotosPickerItem?) {
        guard let pickerItem, let detailID = selectedPhotoDetailID else { return }
        Task {
            guard let data = try? await pickerItem.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            await MainActor.run {
                photoEditorSelection = AddItemPhotoEditorSelection(detailID: detailID, image: image)
            }
        }
    }

    private func presentCameraCapture() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera),
              Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            showCameraSetupAlert = true
            return
        }
        isShowingCameraCapture = true
    }

    private func presentCameraImage(_ image: UIImage) {
        guard let detailID = selectedPhotoDetailID else {
            isShowingCameraCapture = false
            return
        }
        isShowingCameraCapture = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            photoEditorSelection = AddItemPhotoEditorSelection(detailID: detailID, image: image)
        }
    }
}

struct ItemEditView: View {
    @ObservedObject var store: InventoryStore
    let item: InventoryItem
    @Binding var draftText: String
    @Binding var selectedCategory: String
    @Binding var metadata: ClothingGalleryMetadata
    let onCancel: () -> Void
    let onSave: () -> Void
    let onDelete: () -> Void

    @FocusState private var textFieldFocused: Bool
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var photoEditorSelection: PhotoEditorSelection?
    @State private var isShowingCameraCapture = false
    @State private var showCameraSetupAlert = false

    private let kraft = Color(red: 0.91, green: 0.86, blue: 0.78)
    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    private var sortedCategories: [String] {
        store.categories.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var currentItem: InventoryItem {
        store.items.first(where: { $0.id == item.id }) ?? item
    }

    private var subcategoryMenuLabel: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(selectedCategory)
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sheetHeader(title: "Edit Item", cancel: onCancel)
                editActionRow(deleteTitle: "Delete", saveTitle: "Save", saveDisabled: saveDisabled, onDelete: onDelete, onSave: saveIfValid)

                itemNameSection
                itemSubcategorySection
                itemPhotoSection
                clothingDetailsFields(metadata: $metadata, ink: ink, marker: marker)
            }
            .padding()
            .padding(.horizontal)
        }
        .background(Color.clear)
        .onChange(of: selectedPhotoItem) { _, newItem in
            loadSelectedPhoto(newItem)
        }
        .sheet(item: $photoEditorSelection) { selection in
            PhotoAdjustmentView(image: selection.image) { adjustedData, _, _ in
                store.updateItemPhoto(item, imageData: adjustedData)
                photoEditorSelection = nil
                selectedPhotoItem = nil
            } onCancel: {
                photoEditorSelection = nil
                selectedPhotoItem = nil
            }
            .presentationDetents([.fraction(0.75), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.clear)
        }
        .sheet(isPresented: $isShowingCameraCapture) {
            CameraCaptureView { image in
                presentCameraImage(image)
            } onCancel: {
                isShowingCameraCapture = false
            }
            .ignoresSafeArea()
        }
        .alert("Camera setup needed", isPresented: $showCameraSetupAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Add Privacy - Camera Usage Description to the Packed target Info settings before using the camera.")
        }
    }

    private var itemNameSection: some View {
        itemEditSection(title: "ITEM NAME") {
            TextField("Item name", text: $draftText)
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
    }

    private var itemSubcategorySection: some View {
        itemEditSection(title: "SUBCATEGORY") {
            Menu {
                ForEach(sortedCategories, id: \.self) { category in
                    Button(category) {
                        selectedCategory = category
                    }
                }
            } label: {
                subcategoryMenuLabel
            }
            .background(Color.white.opacity(0.9))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(marker.opacity(0.18), lineWidth: 1)
            )
            .cornerRadius(8)
        }
    }

    private func itemEditSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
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

    private var itemPhotoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ITEM PHOTO")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(ink.opacity(0.58))

            if let uiImage = ImageCache.shared.image(for: currentItem.id, data: currentItem.imageData) {
                Button {
                    photoEditorSelection = PhotoEditorSelection(image: uiImage)
                } label: {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "photo")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(marker.opacity(0.82))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)

                Button {
                    presentCameraCapture()
                } label: {
                    Image(systemName: "camera")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(marker.opacity(0.82))
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)

                if currentItem.imageData != nil {
                    Button(role: .destructive) {
                        store.updateItemPhoto(item, imageData: nil)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(marker.opacity(0.82))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding()
        .background(Color.white.opacity(0.72))
        .cornerRadius(8)
    }

    private var saveDisabled: Bool {
        draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedCategory.isEmpty
    }

    private func saveIfValid() {
        guard !saveDisabled else { return }
        onSave()
    }

    private func loadSelectedPhoto(_ pickerItem: PhotosPickerItem?) {
        guard let pickerItem else { return }
        Task {
            guard let data = try? await pickerItem.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            await MainActor.run {
                photoEditorSelection = PhotoEditorSelection(image: image)
            }
        }
    }

    private func presentCameraCapture() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera),
              Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            showCameraSetupAlert = true
            return
        }
        isShowingCameraCapture = true
    }

    private func presentCameraImage(_ image: UIImage) {
        isShowingCameraCapture = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            photoEditorSelection = PhotoEditorSelection(image: image)
        }
    }
}

struct PhotoEditorSelection: Identifiable {
    let id = UUID()
    let image: UIImage
}

func clothingDetailsFields(metadata: Binding<ClothingGalleryMetadata>, ink: Color, marker: Color) -> some View {
    VStack(alignment: .leading, spacing: 10) {
        Text("ITEM CAROUSEL DETAILS")
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundColor(ink.opacity(0.58))
        TextField("Size", text: metadata.size)
            .textFieldStyle(.roundedBorder)
            .foregroundColor(ink)
            .tint(marker)
        Picker("Fits", selection: Binding(
            get: { metadata.wrappedValue.fits.map { $0 ? "yes" : "no" } ?? "unknown" },
            set: { value in
                metadata.wrappedValue.fits = value == "unknown" ? nil : (value == "yes")
            }
        )) {
            Text("Unknown").tag("unknown")
            Text("Yes").tag("yes")
            Text("No").tag("no")
        }
        .pickerStyle(.segmented)
    }
    .padding()
    .background(Color.white.opacity(0.72))
    .cornerRadius(8)
}

struct PhotoAdjustmentView: View {
    let onSave: (Data, String, Data?) -> Void
    let onCancel: () -> Void
    let showsLabelField: Bool

    @State private var workingImage: UIImage
    @State private var photoLabel: String
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var isRemovingBackground = false
    @State private var backgroundRemovalMessage: String?

    private let previewSize = CGSize(width: 300, height: 240)
    private let ink = Color(red: 0.23, green: 0.18, blue: 0.13)
    private let marker = Color(red: 0.70, green: 0.23, blue: 0.18)

    init(
        image: UIImage,
        initialLabel: String = "",
        showsLabelField: Bool = false,
        onSave: @escaping (Data, String, Data?) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.onSave = onSave
        self.onCancel = onCancel
        self.showsLabelField = showsLabelField
        _workingImage = State(initialValue: image)
        _photoLabel = State(initialValue: String(initialLabel.prefix(4)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            sheetHeader(title: "Adjust Photo", cancel: onCancel)

            ZStack {
                Color.clear
                Image(uiImage: workingImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: previewSize.width, height: previewSize.height)
                    .scaleEffect(scale)
                    .offset(offset)
                    .overlay(alignment: .bottomTrailing) {
                        if showsLabelField, !trimmedPhotoLabel.isEmpty {
                            Text(trimmedPhotoLabel)
                                .font(.custom("MarkerFelt-Wide", size: 54))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.72), radius: 2, x: 0, y: 1)
                                .padding(.trailing, 2)
                                .padding(.bottom, -2)
                        }
                    }
            }
            .frame(width: previewSize.width, height: previewSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(marker.opacity(0.22), lineWidth: 1)
            )
            .frame(maxWidth: .infinity)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        offset = CGSize(
                            width: lastOffset.width + value.translation.width,
                            height: lastOffset.height + value.translation.height
                        )
                    }
                    .onEnded { _ in
                        lastOffset = offset
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(max(lastScale * value, 0.25), 5)
                    }
                    .onEnded { _ in
                        lastScale = scale
                    }
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("ZOOM")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink.opacity(0.58))
                Slider(value: $scale, in: 0.25...5) {
                    Text("Zoom")
                }
                .tint(marker)
                .onChange(of: scale) { _, newValue in
                    lastScale = newValue
                }
            }

            if showsLabelField {
                VStack(alignment: .leading, spacing: 8) {
                    Text("PHOTO NUMBER")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(ink.opacity(0.58))
                    TextField("#", text: Binding(
                        get: { photoLabel },
                        set: { photoLabel = String($0.prefix(4)) }
                    ))
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundColor(ink)
                    .tint(marker)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numbersAndPunctuation)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Button {
                    removeBackground()
                } label: {
                    Label(isRemovingBackground ? "Removing Background" : "Remove Background", systemImage: "wand.and.sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(marker)
                }
                .buttonStyle(.plain)
                .disabled(isRemovingBackground)

                if let backgroundRemovalMessage {
                    Text(backgroundRemovalMessage)
                        .font(.system(size: 11.5))
                        .foregroundColor(ink.opacity(0.58))
                }
            }

            HStack {
                Button("Reset") {
                    scale = 1
                    lastScale = 1
                    offset = .zero
                    lastOffset = .zero
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(ink.opacity(0.7))

                Spacer()
                sheetSaveButton(title: "Use Photo", action: saveAdjustedPhoto, disabled: false)
            }
        }
        .padding()
        .background(Color.clear)
    }

    private var trimmedPhotoLabel: String {
        photoLabel.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func saveAdjustedPhoto() {
        guard let cleanData = adjustedImageData() else { return }
        let displayData: Data
        if showsLabelField,
           !trimmedPhotoLabel.isEmpty,
           let cleanImage = UIImage(data: cleanData),
           let labeledData = cleanImage.renderedWithBottomRightLabel(trimmedPhotoLabel) {
            displayData = labeledData
        } else {
            displayData = cleanData
        }
        onSave(displayData, trimmedPhotoLabel, showsLabelField ? cleanData : nil)
    }

    private func removeBackground() {
        isRemovingBackground = true
        backgroundRemovalMessage = nil
        let image = workingImage
        Task.detached(priority: .userInitiated) {
            let cutout = Self.backgroundRemovedImage(from: image)
            await MainActor.run {
                isRemovingBackground = false
                guard let cutout else {
                    backgroundRemovalMessage = "Could not detect a clear foreground. Try a photo with more contrast."
                    return
                }
                workingImage = cutout
                scale = 1
                lastScale = 1
                offset = .zero
                lastOffset = .zero
                backgroundRemovalMessage = "Background removed."
            }
        }
    }

    nonisolated private static func backgroundRemovedImage(from image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: image.cgImageOrientation, options: [:])

        do {
            try handler.perform([request])
            guard let observation = request.results?.first else { return nil }
            let maskedBuffer = try observation.generateMaskedImage(
                ofInstances: observation.allInstances,
                from: handler,
                croppedToInstancesExtent: false
            )
            let ciImage = CIImage(cvPixelBuffer: maskedBuffer)
            guard let outputCGImage = CIContext().createCGImage(ciImage, from: ciImage.extent) else { return nil }
            return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: .up)
        } catch {
            return nil
        }
    }

    private func adjustedImageData() -> Data? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 4
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: previewSize, format: format)
        let renderedImage = renderer.image { _ in
            let baseScale = max(previewSize.width / workingImage.size.width, previewSize.height / workingImage.size.height)
            let drawSize = CGSize(
                width: workingImage.size.width * baseScale * scale,
                height: workingImage.size.height * baseScale * scale
            )
            let drawOrigin = CGPoint(
                x: (previewSize.width - drawSize.width) / 2 + offset.width,
                y: (previewSize.height - drawSize.height) / 2 + offset.height
            )
            workingImage.draw(in: CGRect(origin: drawOrigin, size: drawSize))
        }

        return renderedImage.pngData()
    }
}

private extension UIImage {
    nonisolated var cgImageOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
