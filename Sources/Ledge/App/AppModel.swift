import AppKit
import SwiftUI

/// Owns the long-lived objects shared by the menu bar popover, quick entry and settings.
@MainActor
final class AppModel {
    let settings: AppSettings
    let store: ReminderStore
    let pomodoro: PomodoroController
    let router = PopoverRouter()
    private(set) lazy var quickEntry = QuickEntryController(model: self)
    private(set) lazy var panel = PanelController(model: self)
    private(set) lazy var settingsWindow = SettingsWindowController(model: self)

    init(settings: AppSettings, store: ReminderStore) {
        self.settings = settings
        self.store = store
        self.pomodoro = PomodoroController(settings: settings)
        router.openSettings = { [weak self] in self?.showSettings() }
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
