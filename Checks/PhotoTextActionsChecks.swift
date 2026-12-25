import Foundation

@main
struct PhotoTextActionsChecks {

    /*
     MARK: - Actions
     */

    static func main() {
        let actions = PhotoTextActions("Order #AX-1234\nPedido número 332400\nЗаказ № 555-01", codes: [
            "https://example.com", "https://example.com", "WIFI:S:demo", "tel:+12025550123", "file:///tmp"
        ])
        precondition(actions.orders == ["AX-1234", "332400", "555-01"])
        precondition(actions.codes.count == 4)
        precondition(actions.links.map(\.absoluteString) == ["https://example.com"])
        precondition(PhotoTextActions.webLink("http://trusted.test@other.test") == nil)
        precondition(PhotoTextActions.webLink("app://example.com") == nil)
        precondition(PhotoTextActions.callLink("+1 (202) 555-0123")?.absoluteString == "tel:+12025550123")
        precondition(PhotoTextActions.callLink("123*456#789") == nil)
        print("Screenshot assistant checks passed")
    }
}
