import SwiftUI

enum HomeBlock: String, CaseIterable {
    case today = "Smart Clean"
    case actions = "Quick Clean"
    case groups = "Collections"
    case memories = "On this day"
    case reports = "Activity"

    static let hiddenKey = "homeHiddenBlocks"

    static func ordered(_ value: String) -> [Self] {
        let saved = value.split(separator: "|").compactMap { Self(rawValue: String($0)) }
        return saved + allCases.filter { !saved.contains($0) }
    }

    static func hidden(_ value: String) -> Set<Self> {
        let hidden = Set(value.split(separator: "|").compactMap { Self(rawValue: String($0)) })
        return hidden.count == allCases.count ? [] : hidden
    }
}

struct HomeEditor: View {

    /*
     MARK: - Properties
     */

    @Binding var order: String
    @AppStorage(HomeBlock.hiddenKey) private var blocksHidden = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(HomeBlock.ordered(order), id: \.self) { block in
                        Toggle(isOn: visibility(block)) {
                            Text(LocalizedStringKey(block.rawValue))
                        }
                        .tint(theme.color)
                        .disabled(HomeBlock.hidden(blocksHidden).union([block]).count == HomeBlock.allCases.count)
                    }
                    .onMove { offsets, index in
                        var blocks = HomeBlock.ordered(order)
                        blocks.move(fromOffsets: offsets, toOffset: index)
                        order = blocks.map(\.rawValue).joined(separator: "|")
                    }
                } footer: {
                    Text("Drag to reorder or switch off sections. Keep at least one visible.")
                }
                Button("Reset layout") {
                    order = ""
                    blocksHidden = ""
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Customize Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.fraction(0.74), .large])
    }

    /*
     MARK: - Actions
     */

    private func visibility(_ block: HomeBlock) -> Binding<Bool> {
        Binding {
            !HomeBlock.hidden(blocksHidden).contains(block)
        } set: { isVisible in
            var hidden = HomeBlock.hidden(blocksHidden)
            if isVisible { hidden.remove(block) } else { hidden.insert(block) }
            if hidden.count < HomeBlock.allCases.count {
                blocksHidden = hidden.map(\.rawValue).sorted().joined(separator: "|")
            }
        }
    }
}
