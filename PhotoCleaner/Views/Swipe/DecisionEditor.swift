import SwiftUI

struct DecisionEditor: View {

    /*
     MARK: - Properties
     */

    let photo: PhotoItem
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss

    /*
     MARK: - Body
     */

    var body: some View {
        let isKept = library.session.idsKept.contains(photo.id)
        VStack(spacing: 16) {
            Text(photo.dateTitle).font(.headline)
            PhotoImage(photo: photo, style: .card).clipShape(.rect(cornerRadius: 28))
            Button(isKept ? "Trash" : "Keep", systemImage: isKept ? "trash" : "checkmark") {
                library.review([photo.id], decision: isKept ? .trash : .keep)
                dismiss()
            }
            .buttonStyle(PhotoActionStyle(isDestructive: isKept))
            .disabled(isKept && library.isProtected(photo))
            Button("Cancel") { dismiss() }.photoControlStyle()
        }
        .padding(22)
        .background { PhotoCleanerBackground() }
    }
}
