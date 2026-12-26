import SwiftUI

struct BattleInsights: View {

    /*
     MARK: - Properties
     */

    let pair: BattlePair
    let isLoaded: Bool
    let selection: Int?
    let focusAction: (BattleAnalysis.Match) -> Void
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var analysis: BattleAnalysis?
    @State private var hasFinished = false
    @State private var isShowingReport = false

    /*
     MARK: - Body
     */

    var body: some View {
        HStack(spacing: 10) {
            Button {
                isShowingReport = true
            } label: {
                ViewThatFits(in: .horizontal) {
                    Label("Smart compare", systemImage: "viewfinder")
                        .font(.subheadline.bold()).fixedSize()
                    Image(systemName: "viewfinder")
                }
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 44)
                .photoGlass(in: .capsule, tint: theme.color, isInteractive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Smart compare")
            .accessibilityIdentifier("compare-insights")
            .disabled(!hasFinished)

            if
                let analysis,
                !analysis.matches.isEmpty
            {
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        ForEach(analysis.matches) { match in
                            Button { focusAction(match) } label: {
                                crop(match.first, item: pair.first)
                                    .overlay {
                                        Circle().strokeBorder(
                                            selection == match.id ? theme.light : .white.opacity(0.4),
                                            lineWidth: selection == match.id ? 3 : 1
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Compare face \(match.id + 1)")
                            .accessibilityAddTraits(selection == match.id ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: 44)
            } else if !hasFinished {
                ProgressView().controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .task(id: isLoaded) {
            hasFinished = false
            analysis = nil
            guard
                isLoaded
            else { return }

            let result = await BattleAnalysis.analyze(pair.first, pair.second)
            if !Task.isCancelled {
                analysis = result
                hasFinished = true
            }
        }
        .sheet(isPresented: $isShowingReport) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        if let analysis {
                            report(analysis.first, other: analysis.second, photo: pair.first, letter: "A")
                            report(analysis.second, other: analysis.first, photo: pair.second, letter: "B")

                            if !analysis.matches.isEmpty {
                                Text("Tap a pair to zoom in on both photos. Faces are paired by position. Eye and focus estimates can be wrong.")
                                    .font(.footnote).foregroundStyle(.secondary)
                                ForEach(analysis.matches) { match in
                                    Button {
                                        isShowingReport = false
                                        focusAction(match)
                                    } label: {
                                        matchRow(match)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            ContentUnavailableView {
                                Label("Smart compare", systemImage: "viewfinder")
                            } description: {
                                Text("Local previews are unavailable. Compare the photos manually.")
                            }
                        }
                    }
                    .padding(16)
                }
                .scrollIndicators(.hidden)
                .background { PhotoCleanerBackground() }
                .navigationTitle("Smart compare")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Done") { isShowingReport = false }
                }
            }
        }
    }

    @ViewBuilder
    private func report(
        _ frame: BattleAnalysis.Frame, other: BattleAnalysis.Frame, photo: PhotoItem, letter: String
    ) -> some View {
        let sample = frame.sample
        let closed = frame.faces.filter { $0.eyes == .closed }.count
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                PhotoImage(photo: photo, style: .thumbnail)
                    .frame(width: 54, height: 54)
                    .clipShape(.rect(cornerRadius: 14))
                    .overlay(alignment: .bottomTrailing) {
                        Text(verbatim: letter)
                            .font(.subheadline.bold()).foregroundStyle(.white)
                            .padding(6).background(.black.opacity(0.8), in: .circle)
                    }
                Text(photo.resolutionTitle)
                    .font(.system(.headline, design: .rounded, weight: .heavy))
            }
            Divider()
            if sample.isBlurry {
                Label("Possible blur", systemImage: "camera.aperture")
            } else if sample.sharpness > other.sample.sharpness * 1.1 {
                Label("Sharper", systemImage: "scope")
            } else if other.sample.sharpness > sample.sharpness * 1.1 {
                Label("Softer focus", systemImage: "camera.aperture")
            } else {
                Label("Similar sharpness", systemImage: "scope")
            }

            if (sample.luminance ?? 128) < 65 {
                Label("Low light", systemImage: "moon.fill")
            } else if (sample.luminance ?? 128) > 192 {
                Label("Bright scene", systemImage: "sun.max.fill")
            } else {
                Label("Balanced exposure", systemImage: "sun.min.fill")
            }

            if
                let clipping = sample.clipping,
                let comparison = other.sample.clipping,
                clipping + 0.05 < comparison
            {
                Label("More detail in shadows and highlights", systemImage: "circle.lefthalf.filled")
            }
            if sample.pixels > other.sample.pixels {
                Label("Higher resolution", systemImage: "square.grid.3x3.fill")
            }

            if !frame.faces.isEmpty {
                Label("Faces detected · \(frame.faces.count)", systemImage: "person.2.fill")
                if closed > 0 {
                    Label("Eyes may be closed · \(closed)", systemImage: "eye.slash")
                } else if frame.faces.allSatisfy({ $0.eyes == .open }) {
                    Label("Eyes appear open", systemImage: "eye.fill")
                }
            }
        }
        .font(.subheadline.weight(.medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 24))
    }

    @ViewBuilder
    private func matchRow(_ match: BattleAnalysis.Match) -> some View {
        let layout = textSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            faceStatus(match.first, item: pair.first, letter: "A")
            faceStatus(match.second, item: pair.second, letter: "B")
            Image(systemName: "plus.magnifyingglass").foregroundStyle(theme.light)
        }
        .padding(12)
        .photoGlass(in: .rect(cornerRadius: 20), isInteractive: true)
    }

    @ViewBuilder
    private func faceStatus(_ face: BattleAnalysis.Face, item: PhotoItem, letter: String) -> some View {
        HStack(spacing: 8) {
            crop(face, item: item)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: letter).bold()
                switch face.eyes {
                case .unknown: Text("Eyes unclear")
                case .open: Text("Eyes appear open")
                case .closed: Text("Eyes may be closed")
                }
            }
            .font(.caption).multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func crop(_ face: BattleAnalysis.Face, item: PhotoItem) -> some View {
        Image(decorative: face.image, scale: 1)
            .resizable()
            .scaledToFill()
            .frame(width: 44, height: 44)
            .privateMedia(photo: item)
            .clipShape(.circle)
    }
}
