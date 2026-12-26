import SwiftUI

struct TimeMachineView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.dynamicTypeSize) private var textSize
    @Namespace private var transition
    @State private var calendar: ReviewCalendar?
    @State private var scope: ReviewCalendar.Period?

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            Group {
                if let calendar {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            if
                                let oldest = calendar.oldest,
                                let period = calendar.periods[oldest]
                            {
                                resumeButton(period)
                            }

                            grid(calendar.years, minimum: 145)
                        }
                        .padding(18)
                    }
                    .scrollIndicators(.hidden)
                    .overlay {
                        if calendar.years.isEmpty {
                            ContentUnavailableView("No photos yet", systemImage: "calendar")
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PhotoCleanerBackground() }
            .navigationTitle("Time Machine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .navigationDestination(for: String.self) { key in
                if let period = calendar?.periods[key] {
                    if isMotionReduced {
                        detail(period)
                    } else {
                        detail(period).navigationTransition(.zoom(sourceID: key, in: transition))
                    }
                } else {
                    ContentUnavailableView("No photos yet", systemImage: "calendar")
                }
            }
        }
        .task(id: library.sessionRevision) {
            let result = await ReviewCalendar.prepare(catalog: library.catalog, session: library.session,
                                                      shouldProtect: library.isProtectingFavorites)
            if !Task.isCancelled { calendar = result }
        }
        .sheet(item: $scope) { period in
            ReverseSwipeView(scope: Set(period.eligible.map(\.id)))
        }
        .onChange(of: navigation.sectionSelected) { dismiss() }
        .onChange(of: library.status) { dismiss() }
    }

    @ViewBuilder
    private func resumeButton(_ period: ReviewCalendar.Period) -> some View {
        Button { start(period) } label: {
            HStack(spacing: 14) {
                if !textSize.isAccessibilitySize {
                    HomePreviews(items: Array(period.eligible.prefix(3)))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Oldest unfinished month").font(.subheadline.weight(.medium))
                    Text(period.title).font(.system(.title3, design: .rounded, weight: .bold))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "play.circle.fill").font(.title)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(.white)
            .padding(18)
            .background(.linearGradient(colors: [theme.color, theme.color.mix(with: .black, by: 0.4)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("calendar-resume")
    }

    @ViewBuilder
    private func grid(_ ids: [String], minimum: CGFloat) -> some View {
        let column = GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 245 : minimum), spacing: 12)
        LazyVGrid(columns: [column], spacing: 14) {
            ForEach(ids, id: \.self) { key in
                if let period = calendar?.periods[key] {
                    NavigationLink(value: key) {
                        tile(period)
                    }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: key, in: transition)
                    .accessibilityIdentifier("calendar-period")
                }
            }
        }
    }

    @ViewBuilder
    private func tile(_ period: ReviewCalendar.Period) -> some View {
        let tint = period.fraction == 1 ? Color.mint : theme.light.mix(with: .mint, by: period.fraction * 0.8)
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.aspectRatio(1.25, contentMode: .fit)
                .overlay {
                    if let cover = period.items.first {
                        PhotoImage(photo: cover, style: .thumbnail)
                    }
                }
                .clipShape(.rect(cornerRadius: 15))
                .overlay(alignment: .topTrailing) {
                    if period.fraction == 1 {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .green).font(.title2).padding(6)
                    }
                }

            Text(period.shortTitle).font(.system(.headline, design: .rounded, weight: .bold))
            ViewThatFits {
                HStack(spacing: 2) {
                    Text(period.items.count, format: .number).fixedSize()
                    Spacer(minLength: 0)
                    Text(period.fraction, format: .percent.precision(.fractionLength(0))).fixedSize()
                }
                Text(period.fraction, format: .percent.precision(.fractionLength(0)))
            }
            .font(.caption.bold()).foregroundStyle(.secondary)
            ProgressView(value: period.fraction).tint(tint)
        }
        .padding(9)
        .photoGlass(in: .rect(cornerRadius: 22), isInteractive: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(period.title)
        .accessibilityValue("\(period.reviewed) of \(period.items.count) reviewed")
    }

    @ViewBuilder
    private func overview(_ period: ReviewCalendar.Period) -> some View {
        let isYear = period.weekdays.isEmpty
        let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: isYear ? 4 : 7)
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(period.weekdays.indices, id: \.self) { day in
                Text(period.weekdays[day]).font(.caption.bold()).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            ForEach(period.slots) { slot in
                if
                    let key = slot.periodID,
                    let target = calendar?.periods[key]
                {
                    NavigationLink(value: key) {
                        Text(slot.label)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(theme.color.gradient, in: .rect(cornerRadius: 13))
                            .overlay(alignment: .bottom) {
                                if target.fraction > 0 {
                                    Capsule().fill(.mint)
                                        .frame(width: 4 + target.fraction * 15, height: 3)
                                        .padding(.bottom, 4)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(target.title)
                    .accessibilityValue("\(target.reviewed) of \(target.items.count) reviewed")
                } else {
                    Text(slot.label).font(.subheadline).foregroundStyle(.tertiary)
                        .padding(.vertical, 12).accessibilityHidden(true)
                }
            }
        }
        .padding(10)
        .photoGlass(in: .rect(cornerRadius: 22))
    }

    @ViewBuilder
    private func detail(_ period: ReviewCalendar.Period) -> some View {
        VStack(spacing: 12) {
            Text("\(period.reviewed) of \(period.items.count) reviewed").font(.subheadline.bold())
            ProgressView(value: period.fraction).tint(theme.light)
            if period.children.isEmpty {
                PhotoGrid(photos: period.items, isLibrary: true, idsSelected: .constant([]))
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        if
                            textSize <= .xLarge,
                            !period.slots.isEmpty
                        {
                            overview(period)
                        }
                        grid(period.children, minimum: period.children.count == 1 ? 245 : 122)
                    }
                    .padding(.bottom, 14)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.horizontal, 16)
        .safeAreaInset(edge: .bottom) {
            if !period.eligible.isEmpty {
                let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                layout {
                    Button("Swipe", systemImage: "rectangle.stack") { start(period) }
                        .buttonStyle(.borderedProminent)
                        .tint(theme.color)
                    if period.canSelectBest {
                        Button("Keep the best", systemImage: "star.fill") { scope = period }
                            .photoControlStyle()
                    }
                }
                .controlSize(.large)
                .padding(10)
                .photoGlass(in: .rect(cornerRadius: 28))
                .padding(.horizontal, 12)
            }
        }
        .background { PhotoCleanerBackground() }
        .navigationTitle(period.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /*
     MARK: - Actions
     */

    private func start(_ period: ReviewCalendar.Period) {
        library.startCollection(period.title, items: period.eligible)
        dismiss()
        navigation.showSwipe()
    }
}
