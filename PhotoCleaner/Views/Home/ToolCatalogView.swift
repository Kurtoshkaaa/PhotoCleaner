import SwiftUI

struct ToolCatalogView: View {

    /*
     MARK: - Properties
     */

    let selectAction: (HomeTool) -> Void
    @AppStorage("swipeHaptic") private var haptic = SwipeHaptic.medium
    @AppStorage(HomeTool.pinsKey) private var pins = ""
    @AppStorage(CleanupFocus.key) private var focus: CleanupFocus = .space
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @State private var replacement: HomeTool?
    @State private var isReplacing = false

    private var pinned: [HomeTool] { HomeTool.getPins(pins, focus: focus) }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    Text("Pin up to four shortcuts. Drag to reorder them in Customize Home.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(ToolGroup.allCases, id: \.self) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(group.title)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .accessibilityAddTraits(.isHeader)

                            VStack(spacing: 0) {
                                ForEach(group.tools) { tool in
                                    if tool != group.tools.first { Divider().padding(.leading, 55) }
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
