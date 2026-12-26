import SwiftUI
import Photos

struct PhotoPage<Content: View>: View {

    /*
     MARK: - Properties
     */

    @State private var isScanVisible = false
    let title: LocalizedStringKey
    var isHeaderVisible = true
    var glow: Color?
    var spacing: CGFloat = 16
    var hasBrandMark = false
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.isPhotoGlassEnabled) private var isGlassEnabled
    @Environment(\.accessibilityReduceTransparency) private var isReduced
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @EnvironmentObject private var navigation: RootViewModel
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.openURL) private var openURL

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: spacing) {

            /*
             */

            if isHeaderVisible {
                Header
            }

            /*
             */

            if library.isLoading {
                LibrarySkeleton()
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

            /*
             */

            if
                isHeaderVisible,
                !isGlassEnabled
            {
                SolidDock()
                    .padding(.bottom, 4)
            }
        }
        .sheet(isPresented: $isScanVisible) { LibraryScanView() }
        .toolbarVisibility(isHeaderVisible && isGlassEnabled ? .automatic : .hidden, for: .tabBar)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            PhotoCleanerBackground()
            if
                let glow,
                theme != .pureBlack,
                !isPrivateReview
            {
                if
                    !isReduced,
                    let image = library.photosVisible.first
                {
                    PhotoImage(photo: image, style: .thumbnail)
                        .id(image.id)
                        .blur(radius: 52)
                        .opacity(0.14)
                        .clipped()
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                        .animation(isMotionReduced ? nil : .easeOut(duration: 0.32), value: image.id)
                }
                EllipticalGradient(colors: [glow, .clear], center: .center, endRadiusFraction: 0.85)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var Header: some View {
        HStack(spacing: 9) {
            if
                hasBrandMark,
                !textSize.isAccessibilitySize,
                library.scanProgress == nil,
                !library.isWaitingForEnergy
            {
                Image(.splashLogo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
            }

            Text(title)
                .font(.system(hasBrandMark ? .title : .title2, design: .rounded, weight: .bold))
                .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.72)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if library.scanProgress != nil || library.isWaitingForEnergy {
                Button { isScanVisible = true } label: {
                    ZStack {
                        Circle().stroke(.secondary.opacity(0.2), lineWidth: 3)
                        Circle().trim(from: 0, to: library.scanProgress ?? 0)
                            .stroke(theme.light, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: library.isWaitingForEnergy ? "battery.25percent" : "viewfinder")
                            .font(.caption.bold())
                    }
                    .frame(width: 30, height: 30)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
                }
                .accessibilityLabel("Library scan")
                .accessibilityValue((library.scanProgress ?? 0).formatted(.percent.precision(.fractionLength(0))))
            }
            PrivateReviewButton()
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

            Button {
                navigation.isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .photoGlass(in: .circle, isInteractive: true)
            }
            .accessibilityLabel("Settings")
            .buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(.top, hasBrandMark ? 6 : 2)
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
