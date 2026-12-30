import Foundation
import UserNotifications

/// Standard macOS notifications with action buttons (spec 6.1). Only works inside an app bundle.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    enum Action: String {
        case extendBlock = "fb.extend15", doneBlock = "fb.done"
        case backToWork = "fb.back", snooze = "fb.snooze", openDashboard = "fb.open"
    }
    var onAction: ((Action, String) -> Void)?

    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    }

    func setUp() {
        guard let center else { return }
        center.delegate = self
        let blockEnd = UNNotificationCategory(identifier: "blockEnd", actions: [
            UNNotificationAction(identifier: Action.extendBlock.rawValue, title: "15 more"),
            UNNotificationAction(identifier: Action.doneBlock.rawValue, title: "Done")
        ], intentIdentifiers: [])
        let budget = UNNotificationCategory(identifier: "budget", actions: [
            UNNotificationAction(identifier: Action.backToWork.rawValue, title: "Back to work"),
            UNNotificationAction(identifier: Action.snooze.rawValue, title: "Snooze 10 min")
        ], intentIdentifiers: [])
        let plain = UNNotificationCategory(identifier: "plain", actions: [
            UNNotificationAction(identifier: Action.openDashboard.rawValue, title: "Open dashboard", options: [.foreground])
        ], intentIdentifiers: [])
        let open = UNNotificationCategory(identifier: "open", actions: [
            UNNotificationAction(identifier: Action.openDashboard.rawValue, title: "Open", options: [.foreground])
        ], intentIdentifiers: [])
        let ok = UNNotificationCategory(identifier: "ok", actions: [
            UNNotificationAction(identifier: Action.doneBlock.rawValue, title: "OK")
        ], intentIdentifiers: [])
        center.setNotificationCategories([blockEnd, budget, plain, open, ok])
    }

    func requestAuthorization() async -> Bool {
        guard let center else { return false }
        return await PermissionAsk.run { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
    }

    func status() async -> UNAuthorizationStatus {
        guard let center else { return .notDetermined }
        return await center.notificationSettings().authorizationStatus
    }

    func post(id: String = UUID().uuidString, title: String, body: String, category: String = "plain", silent: Bool = true) {
        guard let center else { return }
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.categoryIdentifier = category
        if !silent { c.sound = .default }
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let id = response.actionIdentifier
        let ref = response.notification.request.identifier
        await MainActor.run {
            if let a = Action(rawValue: id) { self.onAction?(a, ref) }
        }
    }
}
