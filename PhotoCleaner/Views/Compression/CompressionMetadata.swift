import Photos
import SwiftUI

struct CompressionMetadata: View {

    /*
     MARK: - Properties
     */

    @Binding var shouldKeepLocation: Bool

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $shouldKeepLocation) {
                Label("Keep location in Photos", systemImage: "mappin.and.ellipse")
            }
            .font(.subheadline.bold())
            Text("Copies keep the capture date, favorite status and editable personal albums. Favorite originals always stay in Photos.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
                Label("Limited access hides some albums. Both versions will stay in Photos.", systemImage: "lock.fill")
                    .font(.footnote.bold())
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 22))
    }
}
