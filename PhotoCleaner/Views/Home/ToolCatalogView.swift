import SwiftUI

struct ToolCatalogView: View {

    /*
     MARK: - Properties
     */

    let selectAction: (HomeTool) -> Void
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @AppStorage(HomeTool.pinsKey) private var pins = ""
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    @AppStorage(ProductMetrics.keyEnabled) private var isMetricsEnabled = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.isPrivateReview) private var isPrivateReview
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var replacement: HomeTool?
    @State private var isReplacing = false
    @State private var query = ""
    @State private var toolsFrequent: [HomeTool] = []

    private var pinned: [HomeTool] { HomeTool.getPins(pins, focus: focus) }
    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var results: [(group: ToolGroup, tools: [HomeTool])] {
        let query = search
        return ToolGroup.allCases.compactMap { group in
            let tools = group.getTools(matching: query)
            return tools.isEmpty ? nil : (group, tools)
        }
    }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    let sections = results
                    if sections.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else if search.isEmpty {
                        if
                            isMetricsEnabled,
                            !isPrivateReview,
                            !toolsFrequent.isEmpty
                        {
                            FrequentTools
                        } else {
                            Label("Pin up to four tools to Home.", systemImage: "pin")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    /*
                     */

                    ForEach(sections, id: \.group) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(LocalizedStringKey(section.group.rawValue))
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .accessibilityAddTraits(.isHeader)

                            VStack(spacing: 0) {
                                ForEach(section.tools) { tool in
                                    if tool != section.tools.first { Divider().padding(.leading, 55) }
                                    cell(tool)
                                }
                            }
                            .padding(.horizontal, 15)
                            .padding(.vertical, 4)
                            .photoGlass(in: .rect(cornerRadius: 26))
                        }
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search tools")
            .scrollDismissesKeyboard(.immediately)
            .onAppear {
                if
                    isMetricsEnabled,
                    !isPrivateReview
                {
                    toolsFrequent = HomeTool.getFrequentTools()
                }
            }
            .sensoryFeedback(.selection, trigger: pins) { _, _ in haptic != .off }
            .background { PhotoCleanerBackground() }
            .navigationTitle("All tools")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Which shortcut should this replace?", isPresented: $isReplacing,
                                titleVisibility: .visible, presenting: replacement) { newTool in
                ForEach(pinned) { pin in
                    Button(pin.title) { save(pinned.map { $0 == pin ? newTool : $0 }) }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var FrequentTools: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Most used tools")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(toolsFrequent) { tool in
                        Button { selectAction(tool) } label: {
                            Label(tool.title, systemImage: tool.symbol)
                                .font(.subheadline.bold())
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .photoGlass(in: .capsule, isInteractive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("frequent-\(tool.rawValue)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private func cell(_ tool: HomeTool) -> some View {
        let shortcuts = pinned
        let isPinned = shortcuts.contains(tool)
        HStack(spacing: 6) {
            Button { selectAction(tool) } label: {
                HStack(spacing: 12) {
                    ToolIcon(tool: tool)
                    Text(tool.title)
                        .font(.body.weight(.semibold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 11)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tool-\(tool.rawValue)")

            Button { togglePin(tool) } label: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.headline)
                    .foregroundStyle(isPinned ? theme.light : .secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPinned ? "Unpin" : "Pin to Home")
            .accessibilityValue(Text(tool.title))
            .accessibilityIdentifier("pin-\(tool.rawValue)")
            .disabled(isPinned && shortcuts.count == 1)
            .opacity(isPinned && shortcuts.count == 1 ? 0.4 : 1)
        }
    }

    /*
     MARK: - Actions
     */

    private func togglePin(_ tool: HomeTool) {
        if pinned.contains(tool) {
            save(pinned.filter { $0 != tool })
        } else if pinned.count < HomeTool.pinLimit {
            save(pinned + [tool])
        } else {
            replacement = tool
            isReplacing = true
        }
    }

    private func save(_ tools: [HomeTool]) {
        withAnimation(isMotionReduced ? nil : .snappy) {
            pins = tools.map(\.rawValue).joined(separator: "|")
        }
    }
}
