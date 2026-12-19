import Foundation
import OSLog

actor SwipeSessionStore {

    /*
     MARK: - Properties
     */

    private let logger = Logger(subsystem: "PhotoCleaner", category: "SwipeSession")
    private let file = URL.applicationSupportDirectory.appending(path: "SwipeSession.json")

    /*
     MARK: - Actions
     */

    func load() -> SwipeSession? {
        do {
            return try JSONDecoder().decode(SwipeSession.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            logger.error("Could not load swipe progress: \(error.localizedDescription)")
            return nil
        }
    }

    func save(_ session: SwipeSession) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(session)
            try data.write(to: file, options: .atomic)
        } catch {
            logger.error("Could not save swipe progress: \(error.localizedDescription)")
        }
    }
}
