import ActivityKit
import SwiftUI
import WidgetKit

struct CleanupLiveWidget: Widget {

    /*
     MARK: - Body
     */

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CleaningAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                header(context)
                progress(context)
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.11, green: 0.07, blue: 0.21))
            .foregroundStyle(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    header(context)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    progress(context)
                }
            } compactLeading: {
                Image(systemName: symbol(context)).foregroundStyle(.purple)
            } compactTrailing: {
                Text(context.state.fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit()
            } minimal: {
                ProgressView(value: context.state.fraction).progressViewStyle(.circular).tint(.purple)
            }
            .keylineTint(.purple)
        }
    }

    /*
     MARK: - Helpers
     */

    private func symbol(_ context: ActivityViewContext<CleaningAttributes>) -> String {
        context.state.isPaused || context.isStale ? "pause.fill" : context.attributes.isCompression ? "arrow.down.right.and.arrow.up.left" : "viewfinder"
    }

    @ViewBuilder
    private func header(_ context: ActivityViewContext<CleaningAttributes>) -> some View {
        HStack {
            Label(context.attributes.isCompression ? "Batch compression" : "Scanning library", systemImage: symbol(context))
            Spacer()
            Text("\(context.state.processed)/\(context.attributes.total)").monospacedDigit()
        }
        .font(.headline)
    }

    @ViewBuilder
    private func progress(_ context: ActivityViewContext<CleaningAttributes>) -> some View {
        ProgressView(value: context.state.fraction).tint(.mint)
        HStack {
            if context.state.isPaused {
                Text("Paused")
            } else if context.isStale {
                Text("Open PhotoCleaner")
            } else if let seconds = context.state.seconds {
                Text(Duration.seconds(seconds).formatted(.units(width: .abbreviated)))
            }
            Spacer()
            if context.state.bytes > 0 {
                Text(context.attributes.isCompression ? "Potential savings" : "To review")
                Text(context.state.bytes, format: .byteCount(style: .file))
            }
        }
        .font(.caption.bold())
    }
}
