import SwiftUI

struct RecentDecisions: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Binding var item: PhotoItem?

    /*
     MARK: - Body
     */

    var body: some View {
        let recent = library.session.idsHistory.suffix(5).compactMap(library.getItem)
        HStack(spacing: 8) {
            ForEach(recent) { photo in
                let isKept = library.session.idsKept.contains(photo.id)
                Button { item = photo } label: {
                    PhotoImage(photo: photo, style: .thumbnail)
                        .frame(width: 38, height: 38)
                        .clipShape(.rect(cornerRadius: 11))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: isKept ? "checkmark.circle.fill" : "trash.circle.fill")
                                .foregroundStyle(.white, isKept ? .teal : .pink)
                        }
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(isKept ? "Kept" : "In trash")
                .accessibilityValue(photo.dateTitle)
                .transition(.scale.combined(with: .opacity))
            }
            if recent.isEmpty {
                Label("Your last five choices appear here", systemImage: "clock.arrow.circlepath")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 44)
        .animation(isMotionReduced ? nil : .snappy, value: recent.map(\.id))
    }
}
