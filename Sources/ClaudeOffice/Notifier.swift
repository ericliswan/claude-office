import AppKit
import UserNotifications

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: ((Int32) -> Void)?

    // asking for the notification centre crashes outside a real .app, like in tests
    private let center = Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app")
        ? UNUserNotificationCenter.current() : nil

    func start() {
        center?.delegate = self
        Task { _ = try? await center?.requestAuthorization(options: [.alert, .sound]) }
    }

    func isOff() async -> Bool {
        await center?.notificationSettings().authorizationStatus == .denied
    }

    static func openSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    func send(title: String, body: String, for session: LiveSession) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["pid": Int(session.pid)]
        // same id per session, so a new one replaces the old one
        center?.add(UNNotificationRequest(identifier: "session-\(session.pid)", content: content, trigger: nil))
    }

    func clear(_ pid: Int32) {
        center?.removeDeliveredNotifications(withIdentifiers: ["session-\(pid)"])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let pid = response.notification.request.content.userInfo["pid"] as? Int else { return }
        await MainActor.run { onOpen?(Int32(pid)) }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
