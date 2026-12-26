import SwiftUI

struct LaterCard: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @State private var isPresented = false

    /*
     MARK: - Body
     */

    var body: some View {
        let later = library.session.later
        let due = later.filter { $0.value <= Date.now }.count
        Button { isPresented = true } label: {
            HStack {
                Label("Later", systemImage: "clock.badge")
                Spacer()
                Text("\(due) due · \(later.count) saved")
                Image(systemName: "chevron.right")
            }
            .font(.subheadline.bold()).padding(16).photoGlass(in: .rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("later-card")
        .sheet(isPresented: $isPresented) {
            DeferredReviewView()
        }
    }
}
