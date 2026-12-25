import SwiftUI
import UserNotifications

struct NewMediaView: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var library: PhotosLibraryViewModel
    @EnvironmentObject private var navigation: RootViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.cleanerTheme) private var theme
    @AppStorage(NewMediaBatch.key) private var threshold = 0
    @State private var isUpdating = false
    @State private var isPermissionRequired = false
    private var report: NewMediaBatch { library.additions }

    /*
     MARK: - Body
     */

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Summary
                    Reminder
                    Text("Added since tracking began, including older imports. Reviewed, protected and postponed items are skipped.")
                        .font(.footnote)
                        .foregroundStyle(PhotoCleanerStyle.secondaryText)
                }
                .padding(20)
            }
            .background { PhotoCleanerBackground() }
            .navigationTitle("Only new")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .alert("Notifications are off", isPresented: $isPermissionRequired) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    @ViewBuilder
    private var Summary: some View {
        VStack(spacing: 14) {
            if report.items.isEmpty {
                Image(systemName: "checkmark.seal.fill")
                    .font(.largeTitle)
                    .foregroundStyle(theme.light)
                Text("All caught up!").font(.title2.bold())
                Text("New additions will appear here.")
                    .foregroundStyle(PhotoCleanerStyle.secondaryText)
                    .multilineTextAlignment(.center)
            } else {
                HStack(spacing: 6) {
                    ForEach(report.items.prefix(4)) { item in
                        PhotoImage(photo: item, style: .thumbnail)
                            .aspectRatio(0.78, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 15))
                            .accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: 300)
                Text(report.volume.title)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.light)
                LabeledContent("New photos", value: report.photos, format: .number)
                LabeledContent("Screenshots", value: report.screenshots, format: .number)
                LabeledContent("New videos", value: report.videos, format: .number)
                if library.scan != nil {
                    LabeledContent("Duplicate groups", value: report.duplicates, format: .number)
                }
                Button("Review new items", systemImage: "rectangle.stack") {
                    let items = report.items.compactMap { library.getItem($0.id) }.filter {
                        !library.session.isReviewed($0.id) && library.session.later[$0.id] == nil && !library.isProtected($0)
                    }
                    guard
                        !items.isEmpty
                    else { return }

                    library.startCollection(String(localized: "Only new"), items: items, titleKey: "Only new")
                    navigation.showSwipe()
                    dismiss()
                }
                .buttonStyle(PhotoActionStyle())
                .accessibilityIdentifier("review-new")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .photoGlass(in: .rect(cornerRadius: 26))
    }

    @ViewBuilder
    private var Reminder: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent {
                Picker("Remind me after", selection: Binding(get: { threshold }, set: setThreshold)) {
                    Text("Off").tag(0)
                    ForEach([10, 25, 50, 100], id: \.self) { count in
                        Text("\(count) items").tag(count)
                    }
                }
                .labelsHidden()
                .disabled(isUpdating)
            } label: {
                Label("Remind me after", systemImage: "bell.badge")
            }
            Text("One reminder an hour after the app finds enough new items. Reviewing them cancels it.")
                .font(.footnote)
                .foregroundStyle(PhotoCleanerStyle.secondaryText)
        }
        .padding(16)
        .photoGlass(in: .rect(cornerRadius: 20))
    }

    /*
     MARK: - Actions
     */

    private func setThreshold(_ count: Int) {
        guard
            count > 0
        else {
            threshold = 0
            NewMediaBatch.cancelReminder()
            return
        }

        isUpdating = true
        Task {
            defer { isUpdating = false }
            let center = UNUserNotificationCenter.current()
            guard
                (try? await center.requestAuthorization(options: [.alert, .sound])) == true
            else {
                threshold = 0
                NewMediaBatch.cancelReminder()
                isPermissionRequired = true
                return
            }

            threshold = count
            await report.updateReminder()
        }
    }
}
