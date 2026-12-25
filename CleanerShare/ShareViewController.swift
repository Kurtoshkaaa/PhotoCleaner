import SwiftUI
import UIKit

// The iOS Share extension entry point owns the request. All presentation lives in SwiftUI.
final class ShareViewController: UIViewController {

    /*
     MARK: - Lifecycle
     */

    override func viewDidLoad() {
        super.viewDidLoad()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        let content = ShareCompressionView(provider: providers.count == 1 ? providers.first : nil) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
        let controller = UIHostingController(rootView: content)
        addChild(controller)
        controller.view.frame = view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
    }
}
