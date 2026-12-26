import Photos
import SwiftUI

struct ScreenshotStudioView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isProtectionLocked) private var isProtectionLocked
    @State private var selection: [PhotoItem] = []
    @State private var isEditing = false

    /*
     MARK: - Init
     */

    init(initial: PhotoItem? = nil) {
        _selection = State(initialValue: initial.map { [$0] } ?? [])
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            let screenshots = library.catalog.collections[.screenshots, default: []]
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Header
                    if screenshots.isEmpty {
                        ContentUnavailableView("No screenshots", systemImage: "viewfinder")
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 95), spacing: 8)], spacing: 8) {
                            ForEach(screenshots) { item in
                                tile(item)
                            }
                        }
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
            .navigationTitle("Screenshot studio")
            .navigationBarTitleDisplayMode(.inline)
            .background { PhotoCleanerBackground() }
            .toolbar { Button("Close", systemImage: "xmark") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                if !selection.isEmpty {
                    Button {
                        isEditing = true
                    } label: {
                        if selection.count == 1 {
                            Label("Smart crop", systemImage: "crop")
                        } else {
                            Label("Stitch screenshots · \(selection.count)", systemImage: "rectangle.stack.badge.plus")
                        }
                    }
                    .buttonStyle(PhotoActionStyle())
                    .padding(.horizontal, 18)
                    .disabled(isProtectionLocked && selection.contains(where: library.isProtected))
                }
            }
            .sheet(isPresented: $isEditing) {
                ScreenshotComposer(items: selection) { dismiss() }
            }
        }
    }

    @ViewBuilder
    private var Header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Smart crop & stitch", systemImage: "crop")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(theme.light)
            Text("Pick one screenshot to crop or up to six to join. Tap in reading order or sort by capture time.")
                .font(.subheadline)
            if selection.count > 1 {
                Button("Oldest first", systemImage: "arrow.up.arrow.down") {
                    selection.sort { ($0.asset.creationDate ?? .distantPast) < ($1.asset.creationDate ?? .distantPast) }
                }
                .photoControlStyle()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .photoGlass(in: .rect(cornerRadius: 24), tint: theme.color.opacity(0.14))
    }

    @ViewBuilder
    private func tile(_ item: PhotoItem) -> some View {
        let index = selection.firstIndex { $0.id == item.id }
        Button {
            if let index {
                selection.remove(at: index)
            } else if selection.count < 6 {
                selection.append(item)
            }
        } label: {
            Color.clear
                .aspectRatio(0.67, contentMode: .fit)
                .overlay { PhotoImage(photo: item, style: .thumbnail) }
                .clipShape(.rect(cornerRadius: 16))
                .overlay(alignment: .topTrailing) {
                    if let index {
                        Text((index + 1).formatted())
                            .font(.headline.bold()).foregroundStyle(.white)
                            .padding(10)
                            .background(theme.color, in: .circle)
                            .padding(5)
                    }
                }
                .overlay {
                    if index != nil {
                        RoundedRectangle(cornerRadius: 16).strokeBorder(theme.color, lineWidth: 3)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(index == nil && selection.count >= 6)
        .accessibilityLabel(item.asset.creationDate?.formatted() ?? item.dateTitle)
        .accessibilityValue(index.map { ($0 + 1).formatted() } ?? "")
        .accessibilityAddTraits(index == nil ? [] : .isSelected)
    }
}
