import SwiftUI

struct LaterCard: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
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
            let items = later.sorted { $0.value < $1.value }.compactMap { library.getItem($0.key) }
            NavigationStack {
                VStack {
                    PhotoGrid(photos: items, idsSelected: .constant([]))
                    if due > 0 {
                        Button("Review due items") {
                            open(items.filter { (later[$0.id] ?? .distantFuture) <= Date.now })
                        }
                        .buttonStyle(PhotoActionStyle())
                    }
                    Button("Review all") { open(items) }.photoControlStyle()
                }
                .padding()
                .background { PhotoCleanerBackground() }
                .navigationTitle("Later")
                .toolbar { Button("Done") { isPresented = false } }
            }
        }
    }

    /*
     MARK: - Actions
     */

    private func open(_ items: [PhotoItem]) {
        library.revisit(items)
        navigation.showSwipe()
        isPresented = false
    }
}
