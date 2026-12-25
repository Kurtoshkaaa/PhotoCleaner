import SwiftUI

struct ReviewSafetyView: View {

    /*
     MARK: - Properties
     */

    let safety: ReviewSafety
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("These files may be worth keeping. A file can appear in more than one group.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 6)

                    ForEach(ReviewSafety.Reason.allCases, id: \.self) { reason in
                        if let ids = safety.groups[reason] {
                            NavigationLink {
                                group(ids, reason: reason)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: reason.symbol)
                                        .foregroundStyle(theme.light)
                                        .frame(width: 34, height: 34)
                                        .background(theme.light.opacity(0.12), in: .circle)
                                    Text(LocalizedStringKey(reason.rawValue))
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                    Text(ids.count, format: .number).monospacedDigit()
                                    Image(systemName: "chevron.right").font(.caption.bold())
                                }
                                .font(.subheadline.bold())
                                .padding(14)
                                .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button("Keep flagged items") { keep(safety.idsImportant) }
                        .buttonStyle(PhotoActionStyle())
                        .padding(.top, 6)
                }
                .padding(20)
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Safety check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    @ViewBuilder
    private func group(_ ids: Set<String>, reason: ReviewSafety.Reason) -> some View {
        VStack(spacing: 16) {
            Text(LocalizedStringKey(reason.rawValue)).font(.headline)
            PhotoGrid(photos: library.photosMarked.filter { ids.contains($0.id) }, isReview: true, idsSelected: .constant([]))
        }
        .padding(20)
        .background { PhotoCleanerBackground() }
    }

    /*
     MARK: - Actions
     */

    private func keep(_ ids: Set<String>) {
        guard
            safety.request.revision == library.reviewRevision
        else { return }

        library.review(ids, decision: .keep)
        dismiss()
    }
}
