import SwiftUI

struct CompressionLimitPicker: View {

    /*
     MARK: - Properties
     */

    @Binding var megabytes: Int
    let accent: Color
    @State private var entry = ""
    @State private var isEditing = false
    @Environment(\.dynamicTypeSize) private var sizeText
    private let limits = [5, 10, 25, 50]

    private var input: Int? {
        guard
            let number = Int(entry),
            CompressionRecipe.allowedMegabytes.contains(number)
        else { return nil }

        return number
    }

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: sizeText.isAccessibilitySize ? 115 : 64), spacing: 6)], spacing: 8) {
                ForEach(limits, id: \.self) { number in
                    let isSelected = number == megabytes
                    Button {
                        megabytes = number
                    } label: {
                        Text("\(number) MB")
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .foregroundStyle(isSelected ? .white : .primary)
                            .background(isSelected ? accent : Color.primary.opacity(0.08), in: .rect(cornerRadius: 15))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))

            Button {
                entry = String(megabytes)
                isEditing = true
            } label: {
                ViewThatFits(in: .horizontal) {
                    HStack { LimitLabel }
                    VStack { LimitLabel }
                }
                .font(.subheadline.bold())
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            Text("Quality adapts to fit. We check the final size before sharing or saving.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .alert("File size limit", isPresented: $isEditing) {
            TextField("Size in MB", text: $entry)
                .keyboardType(.numberPad)
            Button("Apply") {
                if let input { megabytes = input }
            }
            .disabled(input == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a whole number from 1 to 5000 MB.")
        }
    }

    @ViewBuilder
    private var LimitLabel: some View {
        Label("Custom size", systemImage: "slider.horizontal.3")
        Text("≤ \(megabytes) MB")
            .monospacedDigit()
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(accent.opacity(0.2), in: .capsule)
    }
}
