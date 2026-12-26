import SwiftUI

struct DeferredReviewView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @State private var isDueOnly = false
    @State private var isChoosingDelay = false
    @State private var isDenied = false
    @AppStorage(ReviewReminder.key) private var isReminderEnabled = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { clock in
                let all = library.session.later
                let entries = all.filter { !isDueOnly || $0.value <= clock.date }.sorted { $0.value < $1.value }
                let items = entries.compactMap { library.getItem($0.key) }
                VStack(spacing: 14) {
                    Reminder
                    Picker("Review later", selection: $isDueOnly) {
                        Text("All").tag(false)
                        Text("Due now").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if items.isEmpty {
                        ContentUnavailableView {
                            Label("Nothing due", systemImage: "clock.badge.checkmark")
                        } description: {
                            Text("Use the clock in Review to set items aside for a second look.")
                        }
                    } else {
                        if let next = entries.first?.value {
                            HStack {
                                Label(next.formatted(date: .abbreviated, time: .shortened), systemImage: "calendar")
                                Spacer()
                                Text(items.count, format: .number)
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(theme.light)
                        }
                        PhotoGrid(photos: items, idsSelected: .constant([]))
                        Button(isDueOnly ? "Review due items" : "Review all") {
                            library.revisit(items)
                            navigation.showSwipe()
                            dismiss()
                        }
                        .buttonStyle(PhotoActionStyle())
                        Button("Reschedule", systemImage: "clock.arrow.circlepath") { isChoosingDelay = true }
                            .photoControlStyle()
                            .sheet(isPresented: $isChoosingDelay) {
                                ReviewDelayPicker(ids: Set(items.map(\.id)))
                            }
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 8)
            }
            .navigationTitle("Review later")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .background { PhotoCleanerBackground() }
        }
    }

    @ViewBuilder
    private var Reminder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $isReminderEnabled) {
                Label("Remind me", systemImage: "bell.badge").font(.headline)
            }
            .tint(theme.color)
            .onChange(of: isReminderEnabled) {
                Task {
                    if isReminderEnabled {
                        isDenied = await !ReviewReminder.enable()
                        if isDenied { isReminderEnabled = false }
                    }
                    ReviewReminder.sync(library.session.later)
                }
            }
            Text(isDenied ? "Allow notifications in Settings for reminders." : "Items stay in Photos until you decide. No automatic deletion.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 22))
    }
}

struct ReviewDelayPicker: View {

    /*
     MARK: - Properties
     */

    let ids: Set<String>
    @EnvironmentObject private var library: PhotosLibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @AppStorage(ReviewReminder.key) private var isReminderEnabled = false
    @State private var isDenied = false
    @State private var isRequesting = false

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Label("\(ids.count) items", systemImage: "clock.badge")
                        .font(.title2.bold()).foregroundStyle(theme.light)
                    Text("Items stay in Photos until you decide. No automatic deletion.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    ForEach([3, 7, 30], id: \.self) { days in
                        let date = Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now
                        Button {
                            library.deferReview(ids, until: date)
                            ReviewReminder.sync(library.session.later)
                            library.showNotice(String(localized: "Saved for later"))
                            dismiss()
                        } label: {
                            HStack {
                                Text(days == 3 ? "In 3 days" : days == 7 ? "In a week" : "In 30 days")
                                    .font(.headline)
                                Spacer()
                                Text(date, style: .date).foregroundStyle(.secondary)
                                Image(systemName: "chevron.right")
                            }
                            .padding(16)
                            .photoGlass(in: .rect(cornerRadius: 20), isInteractive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("later-\(days)")
                    }
                    if !isReminderEnabled {
                        Button("Enable reminders", systemImage: "bell.badge") {
                            isRequesting = true
                            Task {
                                isReminderEnabled = await ReviewReminder.enable()
                                isDenied = !isReminderEnabled
                                ReviewReminder.sync(library.session.later)
                                isRequesting = false
                            }
                        }
                        .photoControlStyle()
                    } else {
                        Label("Reminders enabled", systemImage: "bell.fill").foregroundStyle(theme.light)
                    }
                    if isDenied { Text("Allow notifications in Settings for reminders.").font(.footnote) }
                }
                .disabled(isRequesting || library.isDeleting || library.isFavoriting)
                .padding(20)
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Review later")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
        .presentationDetents([.fraction(0.68), .large])
    }
}
