import SwiftUI
import Photos

struct PhotoPage<Content: View>: View {

    /*
     MARK: - Properties
     */

    let title: LocalizedStringKey
    var isHeaderVisible = true
    var glow: Color?
    @ViewBuilder let content: Content

    @EnvironmentObject private var navigation: RootViewModel
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.openURL) private var openURL

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 16) {

            /*
             */

            if isHeaderVisible {
                Header
            }

            /*
             */

            if library.isLoading {
                ProgressView("Loading photos…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if library.status == .denied || library.status == .restricted {
                ContentUnavailableView {
                    Label("Photo access needed", systemImage: "photo.badge.exclamationmark")
                } description: {
                    Text("Allow access in Settings to choose which photos to keep.")
                } actions: {
                    Button("Open Settings", action: openSettings)
                        .photoControlStyle()
                }
            } else {
                content
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            PhotoCleanerBackground()
            if let glow {
                EllipticalGradient(colors: [glow, .clear], center: .center, endRadiusFraction: 0.85)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var Header: some View {
        HStack(spacing: 9) {
            Image(.splashLogo)
                .resizable()
                .scaledToFit()
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)

            Text(title)
                .font(.system(.title, design: .rounded, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            Button("Settings", systemImage: "gearshape.fill") {
                navigation.isSettingsPresented = true
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.primary)
            .photoControlStyle()
            .buttonBorderShape(.circle)
            .controlSize(.large)
        }
        .padding(.top, 6)
    }

    /*
     MARK: - Actions
     */

    private func openSettings() {
        guard
            let url = URL(string: UIApplication.openSettingsURLString)
        else { return }

        openURL(url)
    }
}
