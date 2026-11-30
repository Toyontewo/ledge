import Carbon.HIToolbox
import Foundation
import LedgeCore

enum MenuBarStyle: String, CaseIterable, Identifiable, Codable {
    case count, nextTask, iconOnly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .count: "Icon and tasks left today"
        case .nextTask: "Icon and next task"
        case .iconOnly: "Icon only"
        }
    }
}

struct HotKey: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32   // Carbon modifier mask
    var display: String

    static let `default` = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), display: "⌥Space")
}

/// User preferences, persisted to UserDefaults on every change.
@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    var menuBarStyle: MenuBarStyle { didSet { defaults.set(menuBarStyle.rawValue, forKey: "menuBarStyle") } }
    var defaultListID: String? { didSet { defaults.set(defaultListID, forKey: "defaultListID") } }
    var hotKey: HotKey { didSet { save(hotKey, "hotKey") } }
    var pomodoro: PomodoroSettings { didSet { save(pomodoro, "pomodoro") } }
    var playSounds: Bool { didSet { defaults.set(playSounds, forKey: "playSounds") } }
    var nowTaskID: String? { didSet { defaults.set(nowTaskID, forKey: "nowTaskID") } }
    var showAnytime: Bool { didSet { defaults.set(showAnytime, forKey: "showAnytime") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuBarStyle = defaults.string(forKey: "menuBarStyle").flatMap(MenuBarStyle.init) ?? .count
        defaultListID = defaults.string(forKey: "defaultListID")
        hotKey = Self.load(HotKey.self, "hotKey", defaults) ?? .default
        pomodoro = Self.load(PomodoroSettings.self, "pomodoro", defaults) ?? PomodoroSettings()
        playSounds = defaults.object(forKey: "playSounds") as? Bool ?? true
        nowTaskID = defaults.string(forKey: "nowTaskID")
        showAnytime = defaults.object(forKey: "showAnytime") as? Bool ?? true
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
