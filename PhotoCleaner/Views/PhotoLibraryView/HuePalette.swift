import SwiftUI

struct HuePalette: View {

    /*
     MARK: - Properties
     */

    @Binding var selection: PhotoHue?
    @EnvironmentObject private var library: PhotosLibraryViewModel

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 3) {
                    ForEach(PhotoHue.allCases, id: \.self) { hue in
                        Button {
                            selection = selection == hue ? nil : hue
                        } label: {
                            Circle()
                                .fill(getColor(hue).gradient)
                                .overlay {
                                    if hue == .neutral {
                                        Circle().trim(from: 0.25, to: 0.75).fill(.white)
                                    }
                                }
                                .frame(width: 30, height: 30)
                                .overlay { Circle().strokeBorder(.gray.opacity(0.5)) }
                                .padding(4)
                                .overlay { if selection == hue { Circle().stroke(.primary, lineWidth: 2) } }
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(LocalizedStringKey(hue.rawValue))
                        .accessibilityAddTraits(selection == hue ? .isSelected : [])
                        .accessibilityIdentifier("hue-" + hue.rawValue)
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            if let selection {
                HStack {
                    Text(LocalizedStringKey(selection.rawValue)).fontWeight(.bold)
                    Spacer()
                    if library.scan == nil || library.scan?.isPartial == true {
                        if let progress = library.scanProgress {
                            ProgressView(value: progress)
                        } else {
                            Button("Scan on device", action: library.startScan)
                        }
                    }
                }
                .font(.subheadline)
            }
        }
    }

    /*
     MARK: - Helpers
     */

    private func getColor(_ hue: PhotoHue) -> Color {
        switch hue {
        case .red: .red
        case .yellow: .yellow
        case .orange: .orange
        case .green: .green
        case .cyan: .cyan
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .neutral: .black
        case .dark: Color(white: 0.16)
        }
    }
}
