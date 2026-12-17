import AppKit
import UserNotifications

/// Buttons on Ledge's notifications.
enum AlertAction: String {
    case keepGoing, startBreak, startFocus, resume, extend, markDone, snooze, stop
    /// Clicking the banner itself.
    case open

    var title: String {
        switch self {
        case .keepGoing: "Keep going"
        case .startBreak: "Start break"
        case .startFocus: "Start focus"
        case .resume: "Resume"
        case .extend: "5 more minutes"
        case .markDone: "Mark task done"
        case .snooze: "Remind me in 5 min"
        case .stop: "Stop for now"
        case .open: "Open Ledge"
        }
    }
}

/// Wraps UNUserNotificationCenter: permission, action categories, scheduling, and
/// routing button presses back to the app. Shows banners even while Ledge is frontmost.
@MainActor
@Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    enum Permission { case unknown, notAsked, allowed, denied }

    private(set) var permission: Permission = .unknown
    private(set) var lastError: String?
    @ObservationIgnored var onAction: (AlertAction, [AnyHashable: Any]) -> Void = { _, _ in }

    private var center: UNUserNotificationCenter { .current() }
    /// UNUserNotificationCenter traps outside an app bundle (preview rendering, `swift run`).
    private let available = Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"

    func setUp() {
        guard available else { return }
        center.delegate = self
        center.setNotificationCategories(Self.categories)
        Task { await refreshPermission(askIfNeeded: true) }
    }

    func refreshPermission(askIfNeeded: Bool = false) async {
        guard available else { return }
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined && askIfNeeded {
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                lastError = nil
                permission = granted ? .allowed : .denied
            } catch {
                lastError = error.localizedDescription
                permission = .denied
            }
            return
        }
        permission = switch status {
        case .authorized, .provisional, .ephemeral: .allowed
        case .denied: .denied
        case .notDetermined: .notAsked
        @unknown default: .unknown
        }
    }

    func openSystemSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)")!
        NSWorkspace.shared.open(url)
    }

    /// Schedule (or replace) one notification. `at` in the past fires right away.
    func schedule(id: String, title: String, body: String, category: String?, at date: Date,
                  userInfo: [String: String] = [:]) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = userInfo
        if let category { content.categoryIdentifier = category }
        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { [weak self] error in
            guard let error else { return }
            let message = error.localizedDescription
            Task { @MainActor in self?.lastError = message }
        }
    }

    func cancel(_ ids: [String]) {
        guard available else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Remove banners that are no longer true (e.g. "break waiting" once the break started).
    func clearDelivered(_ ids: [String]) {
        guard available else { return }
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func debugStatus() async -> String {
        guard available else { return "not in an app bundle" }
        let s = await center.notificationSettings()
        var line = "auth raw: \(s.authorizationStatus.rawValue) alert: \(s.alertSetting.rawValue) style: \(s.alertStyle.rawValue)"
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            line += " request granted: \(granted)"
        } catch {
            line += " request error: \((error as NSError).domain) \((error as NSError).code) \(error.localizedDescription)"
        }
        return line
    }

    func pendingSummary() async -> String {
        guard available else { return "" }
        let delivered = await center.deliveredNotifications()
        let pending = await center.pendingNotificationRequests()
        return delivered.map { "delivered \($0.request.identifier) at \($0.date): \($0.request.content.title) / \($0.request.content.body) [\($0.request.content.categoryIdentifier)]" }
            .joined(separator: "\n") + "\n" + pending.map { req in
            let fire = (req.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
            return "\(req.identifier) @ \(fire.map { "\($0)" } ?? "?"): \(req.content.title)"
        }.joined(separator: "\n")
    }

    // MARK: - Categories

    static let categories: Set<UNNotificationCategory> = {
        func category(_ id: String, _ actions: [AlertAction]) -> UNNotificationCategory {
            UNNotificationCategory(
                identifier: id,
                actions: actions.map { UNNotificationAction(identifier: $0.rawValue, title: $0.title, options: []) },
                intentIdentifiers: [],
                options: []
            )
        }
        return [
            category("focusDone.breakStarted", [.keepGoing]),
            category("focusDone.breakStarted.task", [.keepGoing, .markDone]),
            category("focusDone.waiting", [.startBreak, .keepGoing]),
            category("focusDone.waiting.task", [.startBreak, .keepGoing, .markDone]),
            category("breakDone.focusStarted", [.stop]),
            category("breakDone.waiting", [.startFocus, .snooze, .stop]),
            category("idle.break", [.startBreak, .keepGoing, .stop]),
            category("idle.focus", [.startFocus, .snooze, .stop]),
            category("paused", [.resume, .stop]),
            category("headsUp", [.extend]),
        ]
    }()

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // Ledge is an accessory app that's often "active"; without this, banners are silently dropped.
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let actionID = response.actionIdentifier
        let info = response.notification.request.content.userInfo
        let strings = info.reduce(into: [String: String]()) { out, pair in
            if let k = pair.key as? String, let v = pair.value as? String { out[k] = v }
        }
        await MainActor.run {
            let action = AlertAction(rawValue: actionID) ?? .open
            self.onAction(action, strings)
        }
    }
}
