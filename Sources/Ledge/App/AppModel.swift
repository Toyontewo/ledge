import AppKit
import LedgeCore
import SwiftUI

/// Owns the long-lived objects shared by the menu bar popover, quick entry and settings.
@MainActor
final class AppModel {
    let settings: AppSettings
    let store: ReminderStore
    let pomodoro: PomodoroController
    let router = PopoverRouter()
    let notifier = Notifier()
    private(set) lazy var quickEntry = QuickEntryController(model: self)
    private(set) lazy var panel = PanelController(model: self)
    private(set) lazy var settingsWindow = SettingsWindowController(model: self)

    init(settings: AppSettings, store: ReminderStore) {
        self.settings = settings
        self.store = store
        self.pomodoro = PomodoroController(settings: settings)
        router.openSettings = { [weak self] in self?.showSettings() }
        store.dueLeadMinutes = { [settings] in settings.dueLeadMinutes }
    }

    /// Notifications, check-ins and their buttons. Not called for preview rendering.
    func startAlerts() {
        pomodoro.notifier = notifier
        settings.onTimingChange = { [weak self] in self?.pomodoro.reschedule() }
        pomodoro.onSessionEnded = { [weak self] in
            guard let self else { return }
            self.router.tab = .focus
            self.panel.showWithoutFocus()
        }
        pomodoro.onCompleteTask = { [weak self] id in
            guard let self else { return }
            SoundPlayer.play(.complete, settings: self.settings)
            self.store.setCompleted(id, true)
        }
        notifier.onAction = { [weak self] action, _ in
            guard let self else { return }
            self.pomodoro.handle(action)
            if action == .open {
                self.router.tab = .focus
                self.panel.show()
            }
        }
        notifier.setUp()
        // The timer doesn't survive a relaunch, so drop anything a previous run left scheduled.
        pomodoro.reschedule()
        notifier.clearDelivered(PlannedAlert.allIDs)
    }

    func showSettings() {
        panel.close()
        settingsWindow.show()
    }

    func applyHotKey() {
        HotKeyCenter.shared.onPress = { [weak self] in self?.quickEntry.toggle() }
        HotKeyCenter.shared.register(settings.hotKey)
    }
}

/// Which page the popover shows.
@MainActor
@Observable
final class PopoverRouter {
    enum Tab: String, CaseIterable, Identifiable {
        case today = "Today", upcoming = "Upcoming", focus = "Focus"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .today: "sun.max"
            case .upcoming: "calendar"
            case .focus: "timer"
            }
        }
        var shortcut: KeyEquivalent {
            switch self {
            case .today: "1"
            case .upcoming: "2"
            case .focus: "3"
            }
        }
    }

    var tab: Tab = .today
    var editingTaskID: String?
    @ObservationIgnored var openSettings: () -> Void = {}
}
