import SwiftUI
import UniformTypeIdentifiers

struct ScreenshotAssistant: View {

    /*
     MARK: - Properties
     */

    private enum Editor: Identifiable {
        case contact(String)
        case event(Date)
        case studio

        var id: Int {
            switch self {
            case .contact: 0
            case .event: 1
            case .studio: 2
            }
        }
    }

    let item: PhotoItem
    let addToReviewAction: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var result: PhotoTextActions?
    @State private var editor: Editor?
    @State private var link: URL?
    @State private var isUnavailable = false
    @State private var hasFailed = false
    @State private var copyID: UUID?

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if item.isScreenshot {
                        Button("Smart crop & stitch", systemImage: "crop") { editor = .studio }
                            .buttonStyle(PhotoActionStyle())
                    }
                    if let result {
                        if
                            result.text.isEmpty,
                            result.codes.isEmpty
                        {
                            ContentUnavailableView("No text or QR codes found", systemImage: "text.viewfinder")
                        } else {
                            results(result)
                        }
                    } else if isUnavailable {
                        ContentUnavailableView("Unavailable", systemImage: "icloud.slash",
                                               description: Text("Open the original in Photos to download it to this device, then try again."))
                    } else {
                        ProgressView("Reading on device…").frame(maxWidth: .infinity)
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                if
                    result != nil,
                    !library.isProtected(item),
                    !library.session.idsMarked.contains(item.id)
                {
                    Button("Move to Review", systemImage: "trash") {
                        addToReviewAction()
                        dismiss()
                    }
                    .buttonStyle(PhotoActionStyle(isDestructive: true))
                    .padding(.horizontal, 18)
                }
            }
            .overlay(alignment: .top) {
                if let copyID {
                    Label("Copied", systemImage: "checkmark.circle.fill")
                        .padding(12).photoGlass(in: .capsule)
                        .task(id: copyID) {
                            try? await Task.sleep(for: .seconds(1.4))
                            if !Task.isCancelled { self.copyID = nil }
                        }
                        .allowsHitTesting(false)
                }
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle(item.isScreenshot ? "Screenshot assistant" : "Text & codes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .sheet(item: $editor) { editor in
                switch editor {
                case let .contact(number): PhotoContactEditor(phone: number) { self.editor = nil }
                case let .event(date): PhotoEventEditor(date: date) { self.editor = nil }
                case .studio: ScreenshotStudioView(initial: item)
                }
            }
            .alert("Open link?", isPresented: Binding(get: { link != nil }, set: { if !$0 { link = nil } }), presenting: link) { url in
                Button("Open") { open(url) }
                Button("Cancel", role: .cancel) {}
            } message: { url in
                Text(verbatim: url.absoluteString)
            }
            .alert("Could not open this item", isPresented: $hasFailed) {
                Button("OK", role: .cancel) {}
            }
        }
        .task(id: item.id) {
            let actions = await Self.read(item)
            if !Task.isCancelled {
                result = actions
                isUnavailable = actions == nil
            }
        }
    }

    @ViewBuilder
    private func results(_ actions: PhotoTextActions) -> some View {
        Label("Detected on this device. Check the details before using them.", systemImage: "text.viewfinder")
            .font(.footnote).foregroundStyle(.secondary)

        ForEach(actions.codes, id: \.self) { code in
            card("QR code", icon: "qrcode", value: code) { EmptyView() }
        }
        ForEach(actions.orders, id: \.self) { order in
            card("Order number", icon: "shippingbox", value: order) { EmptyView() }
        }
        ForEach(actions.dates, id: \.self) { date in
            card("Date", icon: "calendar", value: date.formatted(date: .long, time: .shortened)) {
                if date < Calendar.current.startOfDay(for: .now) {
                    Label("A past date was detected. Check the booking before deleting.", systemImage: "clock")
                        .font(.footnote).foregroundStyle(.orange)
                } else {
                    Button("Add to calendar", systemImage: "calendar.badge.plus") { editor = .event(date) }
                }
            }
        }
        ForEach(actions.links, id: \.self) { url in
            card("Web link", icon: "link", value: url.absoluteString) {
                Button("Open link", systemImage: "safari") { link = url }
            }
        }
        ForEach(actions.phones, id: \.self) { number in
            card("Phone number", icon: "phone", value: number) {
                if let url = PhotoTextActions.callLink(number) {
                    Button("Call", systemImage: "phone.fill") { open(url) }
                }
                Button("New contact", systemImage: "person.crop.circle.badge.plus") { editor = .contact(number) }
            }
        }
        ForEach(actions.addresses, id: \.self) { address in
            card("Address", icon: "mappin", value: address) {
                if let url = PhotoTextActions.mapLink(address) {
                    Button("Open in Maps", systemImage: "map") { open(url) }
                }
            }
        }
        if !actions.text.isEmpty {
            card("Recognized text", icon: "text.alignleft", value: actions.text) {
                ShareLink(item: actions.text)
            }
        }
    }

    @ViewBuilder
    private func card(_ title: LocalizedStringKey, icon: String, value: String, @ViewBuilder actions: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(theme.light)
            Text(verbatim: value).textSelection(.enabled)
            ViewThatFits(in: .horizontal) {
                HStack {
                    copyButton(value)
                    actions().fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 10) {
                    copyButton(value)
                    actions()
                }
            }
            .photoControlStyle()
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 23))
    }

    @ViewBuilder
    private func copyButton(_ value: String) -> some View {
        Button("Copy", systemImage: "doc.on.doc") {
            UIPasteboard.general.setItems([[UTType.plainText.identifier: value]], options: [.localOnly: true])
            copyID = UUID()
            AccessibilityNotification.Announcement(String(localized: "Copied")).post()
        }
        .labelStyle(.iconOnly)
    }

    /*
     MARK: - Actions
     */

    private func open(_ url: URL) {
        openURL(url) { accepted in
            if !accepted { hasFailed = true }
        }
    }

    @concurrent
    private static func read(_ item: PhotoItem) async -> PhotoTextActions? {
        guard
            let result = await PhotoText.read(item, includeCodes: true),
            !Task.isCancelled
        else { return nil }

        return PhotoTextActions(result.lines, codes: result.codes)
    }
}
