import LocalAuthentication
import SwiftUI

@MainActor
@Observable
final class ProtectedMediaAccess {

    /*
     MARK: - Properties
     */

    static let shared = ProtectedMediaAccess()
    private var context: LAContext?
    private(set) var isUnlocked = false
    private(set) var hasFailed = false

    /*
     MARK: - Actions
     */

    func unlock() {
        guard
            context == nil,
            !isUnlocked
        else { return }

        let attempt = LAContext()
        context = attempt
        hasFailed = false
        Task {
            let isVerified = await AppPrivacy.authenticate(attempt)
            guard
                context === attempt
            else { return }

            context = nil
            isUnlocked = isVerified
            hasFailed = !isVerified
        }
    }

    func lock() {
        context?.invalidate()
        context = nil
        isUnlocked = false
        hasFailed = false
    }
}

struct ProtectedMediaGate: View {

    /*
     MARK: - Properties
     */

    private let access = ProtectedMediaAccess.shared

    /*
     MARK: - Body
     */

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.rectangle.stack.fill")
                .font(.largeTitle)
                .accessibilityHidden(true)
            Text("Protected")
                .font(.headline)
            if access.hasFailed {
                Text("Unable to verify identity")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            Button("Unlock", systemImage: "lock.open.fill", action: access.unlock)
                .photoControlStyle()
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
