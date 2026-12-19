import SwiftUI

struct DuplicateReviewPreview: View {

    /*
     MARK: - Properties
     */

    let photos: [PhotoItem]
    let submitAction: (Set<String>) -> Void
    @State private var idsSelected: Set<String>

    /*
     MARK: - Init
     */

    init(photos: [PhotoItem], submitAction: @escaping (Set<String>) -> Void) {
        self.photos = photos
        self.submitAction = submitAction
        _idsSelected = State(initialValue: Set(photos.map(\.id)))
    }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {
            if photos.isEmpty {
                ContentUnavailableView(
                    "No extra copies", systemImage: "checkmark.circle",
                    description: Text("All copies are already kept, protected or in Review.")
                )
            } else {
                Text("One copy stays in each group. Tap to exclude any others. Nothing is deleted here.")
                    .font(.subheadline)
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
                    .multilineTextAlignment(.center)

                PhotoGrid(photos: photos, isSelecting: true, idsSelected: $idsSelected)

                /*
                 */

                Button("Add \(idsSelected.count) to Review") { submitAction(idsSelected) }
                    .buttonStyle(PhotoActionStyle())
                    .disabled(idsSelected.isEmpty)
            }
        }
        .padding()
        .background { PhotoCleanerBackground() }
        .navigationTitle("Extra copies")
        .navigationBarTitleDisplayMode(.inline)
    }
}
