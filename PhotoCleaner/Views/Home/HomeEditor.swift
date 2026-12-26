import SwiftUI

enum HomeBlock: String, CaseIterable {
    case today = "Smart Clean"
    case actions = "Quick Clean"
    case groups = "Collections"
    case memories = "On this day"
    case reports = "Activity"

    static let hiddenKey = "homeHiddenBlocks"

    static func ordered(_ value: String, focus: CleanupFocus) -> [Self] {
        let saved = value.split(separator: "|").compactMap { Self(rawValue: String($0)) }
        if saved.isEmpty {
            return focus == .organize
                ? [.today, .actions, .groups, .memories, .reports]
                : [.today, .actions, .groups, .reports, .memories]
        }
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
    @AppStorage(HomeTool.pinsKey) private var pins = ""
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Menu {
                        Picker("Your goal", selection: $focus) {
                            ForEach(CleanupFocus.allCases) { priority in
                                Label(priority.title, systemImage: priority.symbol).tag(priority)
                            }
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Your goal")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Text(focus.title)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.footnote.bold())
                                .foregroundStyle(theme.light)
                        }
                    }
                    .accessibilityIdentifier("home-goal")
                }
                Section {
                    ForEach(HomeBlock.ordered(order, focus: focus), id: \.self) { block in
                        Toggle(isOn: visibility(block)) {
                            Text(LocalizedStringKey(block.rawValue))
                        }
                        .tint(theme.color)
                        .disabled(HomeBlock.hidden(blocksHidden).union([block]).count == HomeBlock.allCases.count)
                    }
                    .onMove { offsets, index in
                        var blocks = HomeBlock.ordered(order, focus: focus)
                        blocks.move(fromOffsets: offsets, toOffset: index)
                        order = blocks.map(\.rawValue).joined(separator: "|")
                    }
                } footer: {
                    Text("Drag to reorder or switch off sections. Keep at least one visible.")
                }
                Section {
                    ForEach(HomeTool.getPins(pins, focus: focus)) { tool in
                        Label(tool.title, systemImage: tool.symbol)
                    }
                    .onMove { offsets, index in
                        var tools = HomeTool.getPins(pins, focus: focus)
                        tools.move(fromOffsets: offsets, toOffset: index)
                        pins = tools.map(\.rawValue).joined(separator: "|")
                    }
                } header: {
                    Text("Quick actions")
                } footer: {
                    Text("Open All tools to change pinned shortcuts.")
                }

                Button("Reset layout") {
                    pins = ""
                    order = ""
                    blocksHidden = ""
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollIndicators(.hidden)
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
