import SwiftUI
import UserNotifications

struct SettingsReminder: View {

    /*
     MARK: - Properties
     */

    @EnvironmentObject private var viewModel: SettingsViewModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("reviewReminderMinutes") private var minutes = 1_140
    @State private var isEnabled = false
    @State private var isUpdating = false
    @State private var isPermissionRequired = false
    @State private var isSchedulingFailed = false

    private let identifier = "photoCleaner.dailyReview"
    private let center = UNUserNotificationCenter.current()

    private var time: Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
    }

    /*
     MARK: - Body
     */

    var body: some View {
        SettingsToggle(symbol: "bell.fill", color: .orange, title: "Daily reminder",
                       isOn: Binding(get: { isEnabled }, set: setEnabled))
            .disabled(isUpdating)
            .task(id: scenePhase) {
                guard
                    scenePhase == .active,
                    !isUpdating
                else { return }

                let settings = await center.notificationSettings()
                let requests = await center.pendingNotificationRequests()
                guard
                    !Task.isCancelled,
                    !isUpdating
                else { return }

                isEnabled = settings.authorizationStatus != .denied && requests.contains { $0.identifier == identifier }
            }
            .alert("Notifications are off", isPresented: $isPermissionRequired) {
                Button("Open Settings", action: viewModel.openApplicationSettings)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow notifications in Settings to receive your daily reminder.")
            }
            .alert("Couldn’t schedule reminder", isPresented: $isSchedulingFailed) {
                Button("OK", role: .cancel) {}
            }

        if isEnabled {
            DatePicker("Remind me at", selection: Binding(get: { time }, set: changeTime), displayedComponents: .hourAndMinute)
                .padding(.bottom, 12)
                .disabled(isUpdating)
        }
    }

    /*
     MARK: - Actions
     */

    private func setEnabled(_ value: Bool) {
        if value {
            schedule(at: minutes)
        } else {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            isEnabled = false
        }
    }

    private func changeTime(_ date: Date) {
        let calendar = Calendar.current
        schedule(at: calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date))
    }

    private func schedule(at value: Int) {
        guard
            !isUpdating
        else { return }

        isUpdating = true
        Task {
            defer { isUpdating = false }
            do {
                guard
                    try await center.requestAuthorization(options: [.alert, .sound])
                else {
                    isPermissionRequired = true
                    isEnabled = false
                    return
                }

                let content = UNMutableNotificationContent()
                content.title = NSString.localizedUserNotificationString(forKey: "Ready for a quick clean?", arguments: nil)
                content.body = NSString.localizedUserNotificationString(
                    forKey: "Take a moment to sort your photos and reach today’s goal.", arguments: nil
                )
                content.sound = .default
                let components = DateComponents(hour: value / 60, minute: value % 60)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
                minutes = value
                isEnabled = true
            } catch {
                isSchedulingFailed = true
            }
        }
    }
}
