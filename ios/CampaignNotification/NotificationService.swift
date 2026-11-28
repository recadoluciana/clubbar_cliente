import Foundation
import UserNotifications

final class NotificationService: UNNotificationServiceExtension {
    private var completion: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?
    private let lock = NSLock()

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        guard let mutable = request.content.mutableCopy() as? UNMutableNotificationContent else {
            contentHandler(request.content)
            return
        }
        completion = contentHandler
        content = mutable
        guard let value = request.content.userInfo["url_banner"] as? String,
              let url = URL(string: value), url.scheme == "https",
              ["jpg", "jpeg", "png"].contains(url.pathExtension.lowercased()) else {
            finish()
            return
        }
        URLSession.shared.downloadTask(with: url) { [weak self] temporary, response, _ in
            guard let self = self else { return }
            defer { self.finish() }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let temporary = temporary,
                  let attributes = try? FileManager.default.attributesOfItem(atPath: temporary.path),
                  let size = attributes[.size] as? NSNumber, size.intValue <= 1_048_576 else { return }
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + url.pathExtension)
            do {
                try FileManager.default.moveItem(at: temporary, to: destination)
                let attachment = try UNNotificationAttachment(identifier: "banner", url: destination)
                self.lock.lock()
                self.content?.attachments = [attachment]
                self.lock.unlock()
            } catch { }
        }.resume()
    }

    override func serviceExtensionTimeWillExpire() { finish() }

    private func finish() {
        lock.lock()
        let handler = completion
        completion = nil
        let message = content
        lock.unlock()
        if let handler = handler, let message = message { handler(message) }
    }
}
