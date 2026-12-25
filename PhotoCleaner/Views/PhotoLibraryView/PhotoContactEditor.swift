import Contacts
import ContactsUI
import SwiftUI

struct PhotoContactEditor: UIViewControllerRepresentable {

    /*
     MARK: - Properties
     */

    let phone: String
    let closeAction: () -> Void

    /*
     MARK: - Body
     */

    func makeUIViewController(context: Context) -> UINavigationController {
        let contact = CNMutableContact()
        contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMain, value: CNPhoneNumber(stringValue: phone))]
        let editor = CNContactViewController(forNewContact: contact)
        editor.contactStore = CNContactStore()
        editor.delegate = context.coordinator
        return UINavigationController(rootViewController: editor)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(closeAction: closeAction)
    }

    final class Coordinator: NSObject, CNContactViewControllerDelegate {
        let closeAction: () -> Void

        init(closeAction: @escaping () -> Void) {
            self.closeAction = closeAction
        }

        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            closeAction()
        }
    }
}
