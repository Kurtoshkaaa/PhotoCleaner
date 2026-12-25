import Foundation

@main
struct PhotoTopicsChecks {

    /*
     MARK: - Checks
     */

    static func main() {
        precondition(PhotoTopics.subjects(["dog", "horse", "car"]) == ["Animals", "Cars", "Dogs"])
        precondition(PhotoTopics.subjects(["mountain", "pizza"]) == ["Food", "Nature"])
        precondition(PhotoTopics.screens("telegram сообщение", isTicket: false).contains("Chats"))
        precondition(PhotoTopics.screens("transferencia banco", isTicket: false).contains("Banking"))
        precondition(PhotoTopics.screens("order cart", isTicket: false).contains("Shopping"))
        precondition(PhotoTopics.screens("адрес улица", isTicket: false).contains("Maps and addresses"))
        precondition(PhotoTopics.screens("instagram", isTicket: false).contains("Social media"))
        precondition(PhotoTopics.screens("boarding", isTicket: true).contains("Bookings"))
        precondition(PhotoTopics.screens("", isTicket: false) == ["Other screenshots"])
        let now = Date(timeIntervalSince1970: 1_850_000_000)
        precondition(PhotoTopics.screens("hotel June 1, 2021", isTicket: false, now: now).contains("Past dates"))
        precondition(!PhotoTopics.screens("hotel June 1, 2040", isTicket: false, now: now).contains("Past dates"))
        print("Photo content, screenshot topics and booking date checks passed")
    }
}
