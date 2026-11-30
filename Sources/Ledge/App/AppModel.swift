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

    init(settings: AppSettings, store: ReminderStore) {
        self.settings = settings
        self.store = store
        self.pomodoro = PomodoroController(settings: settings)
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
    }

    var tab: Tab = .today
    var editingTaskID: String?
}
