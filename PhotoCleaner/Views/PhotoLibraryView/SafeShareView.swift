import Photos
import SwiftUI
import UniformTypeIdentifiers

extension SafeShareImage.Copy: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.jpeg }
            .suggestedFileName("PhotoCleaner.jpg")
    }
}

struct SafeShareView: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var source: SafeShareImage?
    @State private var copy: SafeShareImage.Copy?
    @State private var kinds: Set<SafeShareMask.Kind> = [.face, .number, .contact, .code]
    @State private var manual: [SafeShareMask] = []
    @State private var isDrawing = false
    @State private var isUnavailable = false
    @State private var isExporting = false
    @State private var hasFailed = false

    private var masks: [SafeShareMask] {
        (source?.regions.filter { kinds.contains($0.kind) } ?? []) + manual
    }

    /*
     MARK: - Body
     */

    var body: some View {
        if
            isProtectionLocked,
            library.isProtected(library.getItem(photo.id) ?? photo)
        {
            NavigationStack {
                ProtectedMediaGate()
                    .toolbar { Button("Close") { dismiss() } }
                    .background { PhotoCleanerBackground() }
            }
        } else {
            Editor
        }
    }

    @ViewBuilder
    private var Editor: some View {
        NavigationStack {
            Group {
                if let source {
                    editor(source)
                } else if isUnavailable {
                    ContentUnavailableView("Unavailable", systemImage: "icloud.slash",
                                           description: Text("Open the original in Photos to download it to this device, then try again."))
                } else {
                    ProgressView("Reading on device…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Safe Share")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .toolbar {
                Button("Close", systemImage: "xmark") { dismiss() }
            }
            .task(id: photo.id) { await loadPhoto() }
            .task(id: isExporting) {
                if isExporting { await renderCopy() }
            }
            .alert("Couldn’t create the private copy", isPresented: $hasFailed) {
                Button("OK", role: .cancel) {}
            }
            .sheet(item: $copy) { result in
                review(result)
            }
        }
    }

    @ViewBuilder
    private func editor(_ source: SafeShareImage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SafeShareCanvas(image: source.image, masks: masks)
                    .privateMedia(photo: photo)
                    .frame(maxWidth: .infinity)
                    .containerRelativeFrame(.vertical) { length, _ in max(200, length * 0.46) }
                    .background(.black.opacity(0.2), in: .rect(cornerRadius: 22))
                    .accessibilityLabel("Mask preview")

                Button("Cover an area", systemImage: "rectangle.dashed") { isDrawing = true }
                    .frame(maxWidth: .infinity)
                    .photoControlStyle()
                if !source.isComplete {
                    Label("Some checks were unavailable. Cover missed details by hand.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline)
                }
                VStack(spacing: 12) {
                    Label("Location and personal metadata removed", systemImage: "lock.shield.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(theme.light)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    ForEach(SafeShareMask.Kind.allCases, id: \.self) { kind in
                        let count = source.regions.lazy.filter { $0.kind == kind }.count
                        if count > 0 {
                            Divider()
                            Toggle(isOn: selection(kind)) {
                                HStack {
                                    Label(LocalizedStringKey(kind.rawValue), systemImage: kind.symbol)
                                    Text(count, format: .number).foregroundStyle(.secondary)
                                }
                            }
                            .tint(theme.color)
                        }
                    }
                    if !manual.isEmpty {
                        Divider()
                        LabeledContent("Manual masks", value: manual.count.formatted())
                    }
                }
                .padding(16)
                .photoGlass(in: .rect(cornerRadius: 22))

                Text("Detection can miss details. Check faces, plates, text and codes. Only one JPEG frame is shared.")
                    .foregroundStyle(.secondary)
                    .font(.footnote)
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            Button {
                isExporting = true
            } label: {
                if isExporting {
                    ProgressView()
                } else {
                    Label("Review private copy", systemImage: "eye")
                }
            }
            .buttonStyle(PhotoActionStyle())
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .disabled(isExporting)
        .fullScreenCover(isPresented: $isDrawing) {
            SafeShareEditor(photo: photo, image: source.image, masks: source.regions.filter { kinds.contains($0.kind) }, manual: $manual)
        }
    }

    @ViewBuilder
    private func review(_ result: SafeShareImage.Copy) -> some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Image(decorative: result.preview, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .privateMedia(photo: photo)
                        .accessibilityLabel("Private copy")

                    Label("Check the entire image before sharing. The original stays unchanged.", systemImage: "eye.fill")
                        .font(.subheadline)
                        .padding(16)
                        .photoGlass(in: .rect(cornerRadius: 20))
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) {
                ShareLink(item: result, preview: SharePreview("Private copy", image: Image(decorative: result.preview, scale: 1))) {
                    Label("Share copy", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PhotoActionStyle())
                .padding(18)
            }
            .navigationTitle("Private copy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Edit") { copy = nil } }
            .background { PhotoCleanerBackground() }
        }
    }

    /*
     MARK: - Actions
     */

    private func selection(_ kind: SafeShareMask.Kind) -> Binding<Bool> {
        Binding {
            kinds.contains(kind)
        } set: { isEnabled in
            if isEnabled { kinds.insert(kind) }
            else { kinds.remove(kind) }
        }
    }

    private func loadPhoto() async {
        guard
            source == nil
        else { return }

        let input = await MediaImageRequest<(Data, CGImagePropertyOrientation)>().load { finishAction in
            let options = PHImageRequestOptions()
            options.version = .current
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .highQualityFormat
            return PHImageManager.default().requestImageDataAndOrientation(for: photo.asset, options: options) { data, _, orientation, _ in
                finishAction(data.map { ($0, orientation) })
            }
        }
        guard
            !Task.isCancelled,
            let (data, orientation) = input
        else {
            if !Task.isCancelled { isUnavailable = true }
            return
        }

        let image = try? await SafeShareImage.prepare(data: data, orientation: orientation)
        if !Task.isCancelled {
            source = image
            isUnavailable = image == nil
        }
    }

    private func renderCopy() async {
        defer { isExporting = false }
        do {
            let output = try await source?.export(masks: masks)
            try Task.checkCancellation()
            copy = output
        } catch {
            if !Task.isCancelled { hasFailed = true }
        }
    }
}
