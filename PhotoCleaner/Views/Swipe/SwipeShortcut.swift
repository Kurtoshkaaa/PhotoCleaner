import SwiftUI

enum SwipeShortcut: String, CaseIterable {
    case favorite = "Favorite and keep"
    case album = "Keep in album"
    case tomorrow = "Tomorrow"
    case week = "In a week"
    case move = "Move to end"
    case zoom = "View full photo"
    case off = "Off"

    var symbol: String {
        switch self {
        case .favorite: "heart.fill"
        case .album: "rectangle.stack.fill"
        case .tomorrow: "clock.badge"
        case .week: "calendar"
        case .move: "arrow.down.to.line"
        case .zoom: "arrow.up.left.and.arrow.down.right"
        case .off: "minus.circle"
        }
    }
}

enum SwipeReach: String, CaseIterable {
    case left = "Left hand"
    case middle = "Centered"
    case right = "Right hand"
}

struct SwipeControls: View {

    /*
     MARK: - Properties
     */

    @AppStorage("swipeUp") private var up = SwipeShortcut.favorite
    @AppStorage("swipeDown") private var down = SwipeShortcut.tomorrow
    @AppStorage("swipeReach") private var reach = SwipeReach.middle

    /*
     MARK: - Body
     */

    var body: some View {
        menu("Swipe up", symbol: "arrow.up", selection: $up, choices: SwipeShortcut.allCases)
        SettingsDivider()
        menu("Swipe down", symbol: "arrow.down", selection: $down, choices: SwipeShortcut.allCases)
        SettingsDivider()
        menu("Controls", symbol: "hand.tap.fill", selection: $reach, choices: SwipeReach.allCases)
    }

    @ViewBuilder
    private func menu<Value: Hashable & RawRepresentable>(
        _ title: LocalizedStringKey, symbol: String, selection: Binding<Value>, choices: [Value]
    ) -> some View where Value.RawValue == String {
        Menu {
            Picker(title, selection: selection) {
                ForEach(choices, id: \.self) { choice in
                    Text(LocalizedStringKey(choice.rawValue)).tag(choice)
                }
            }
        } label: {
            SettingsRow(symbol: symbol, color: .purple, title: title,
                        value: String(localized: String.LocalizationValue(selection.wrappedValue.rawValue)),
                        accessory: "chevron.up.chevron.down")
        }
    }
}
