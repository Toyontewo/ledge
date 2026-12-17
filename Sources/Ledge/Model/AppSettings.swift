import AppKit
import Carbon.HIToolbox
import Foundation
import SwiftUI
import LedgeCore

enum MenuBarStyle: String, CaseIterable, Identifiable, Codable {
    case count, nextTask, iconOnly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .count: "Icon and tasks that are due"
        case .nextTask: "Icon and next task"
        case .iconOnly: "Icon only"
        }
    }
}

/// What sits behind the panel's content.
enum PanelStyle: String, CaseIterable, Identifiable, Codable {
    case liquidGlass, clearGlass, frosted, solid
    var id: String { rawValue }
    var label: String {
        switch self {
        case .liquidGlass: "Liquid Glass"
        case .clearGlass: "Clear Glass"
        case .frosted: "Frosted"
        case .solid: "Solid"
        }
    }
    /// Glass styles need macOS 26; older systems fall back to Frosted.
    static var available: [PanelStyle] {
        if #available(macOS 26, *) { return allCases }
        return [.frosted, .solid]
    }
    static var recommended: PanelStyle {
        if #available(macOS 26, *) { return .liquidGlass }
        return .frosted
    }
}

enum AccentChoice: String, CaseIterable, Identifiable, Codable {
    case blue, indigo, purple, pink, red, orange, yellow, green, teal, graphite
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .blue: Color(red: 0.18, green: 0.48, blue: 0.92)
        case .indigo: Color(red: 0.36, green: 0.36, blue: 0.86)
        case .purple: Color(red: 0.60, green: 0.33, blue: 0.86)
        case .pink: Color(red: 0.86, green: 0.27, blue: 0.62)
        case .red: Color(red: 0.90, green: 0.27, blue: 0.27)
        case .orange: Color(red: 0.95, green: 0.52, blue: 0.16)
        case .yellow: Color(red: 0.88, green: 0.70, blue: 0.10)
        case .green: Color(red: 0.20, green: 0.66, blue: 0.38)
        case .teal: Color(red: 0.12, green: 0.62, blue: 0.68)
        case .graphite: Color(red: 0.45, green: 0.47, blue: 0.50)
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable, Codable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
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
    var pomodoro: PomodoroSettings { didSet { save(pomodoro, "pomodoro"); onTimingChange() } }
    var focusAlerts: FocusAlertSettings { didSet { save(focusAlerts, "focusAlerts"); onTimingChange() } }
    /// Extra Reminders alarm this many minutes before a timed task is due. 0 = only at the due time.
    var dueLeadMinutes: Int { didSet { defaults.set(dueLeadMinutes, forKey: "dueLeadMinutes") } }
    /// Lets the timer re-plan its notifications when lengths or alert settings change.
    @ObservationIgnored var onTimingChange: () -> Void = {}
    var playSounds: Bool { didSet { defaults.set(playSounds, forKey: "playSounds") } }
    var soundVolume: Double { didSet { defaults.set(soundVolume, forKey: "soundVolume") } }
    /// Sound name per event; "None" for silence.
    var sounds: [String: String] { didSet { defaults.set(sounds, forKey: "sounds") } }

    func sound(for event: SoundEvent) -> String { sounds[event.rawValue] ?? event.defaultSound }
    func setSound(_ name: String, for event: SoundEvent) { sounds[event.rawValue] = name }
    var nowTaskID: String? { didSet { defaults.set(nowTaskID, forKey: "nowTaskID") } }
    var showAnytime: Bool { didSet { defaults.set(showAnytime, forKey: "showAnytime") } }
    /// The Anytime section on Today starts closed so undated tasks stay out of the way.
    var anytimeExpanded: Bool { didSet { defaults.set(anytimeExpanded, forKey: "anytimeExpanded") } }
    /// Languages typed dates are read in. English is always included.
    var dateLanguages: [DateLanguage] {
        didSet {
            if !dateLanguages.contains(.english) { dateLanguages.insert(.english, at: 0) }
            defaults.set(dateLanguages.map(\.rawValue), forKey: "dateLanguages")
            parser = TaskParser(languages: dateLanguages)
        }
    }
    /// Built once per language change; reading a line runs on every keystroke.
    @ObservationIgnored private(set) var parser = TaskParser()

    // Appearance
    var panelStyle: PanelStyle { didSet { defaults.set(panelStyle.rawValue, forKey: "panelStyle") } }
    /// 0 = fully see-through glass, 1 = solid. Applied as a tint over the material.
    var panelOpacity: Double { didSet { defaults.set(panelOpacity, forKey: "panelOpacity") } }
    var glassControls: Bool { didSet { defaults.set(glassControls, forKey: "glassControls") } }
    var accent: AccentChoice { didSet { defaults.set(accent.rawValue, forKey: "accent") } }
    var appearance: AppearanceMode { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }

    nonisolated static let defaultOpacity = 0.35

    func resetAppearance() {
        panelStyle = .recommended
        panelOpacity = Self.defaultOpacity
        glassControls = true
        accent = .blue
        appearance = .system
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuBarStyle = defaults.string(forKey: "menuBarStyle").flatMap(MenuBarStyle.init) ?? .count
        defaultListID = defaults.string(forKey: "defaultListID")
        hotKey = Self.load(HotKey.self, "hotKey", defaults) ?? .default
        pomodoro = Self.load(PomodoroSettings.self, "pomodoro", defaults) ?? PomodoroSettings()
        focusAlerts = Self.load(FocusAlertSettings.self, "focusAlerts", defaults) ?? FocusAlertSettings()
        dueLeadMinutes = defaults.object(forKey: "dueLeadMinutes") as? Int ?? 10
        playSounds = defaults.object(forKey: "playSounds") as? Bool ?? true
        soundVolume = defaults.object(forKey: "soundVolume") as? Double ?? 0.8
        sounds = defaults.dictionary(forKey: "sounds") as? [String: String] ?? [:]
        nowTaskID = defaults.string(forKey: "nowTaskID")
        showAnytime = defaults.object(forKey: "showAnytime") as? Bool ?? true
        anytimeExpanded = defaults.object(forKey: "anytimeExpanded") as? Bool ?? false
        let storedLanguages = (defaults.stringArray(forKey: "dateLanguages") ?? []).compactMap(DateLanguage.init)
        let languages = storedLanguages.isEmpty ? DateLanguage.fromSystem() : storedLanguages
        dateLanguages = languages
        parser = TaskParser(languages: languages)
        let storedStyle = defaults.string(forKey: "panelStyle").flatMap(PanelStyle.init)
        panelStyle = storedStyle.flatMap { PanelStyle.available.contains($0) ? $0 : nil } ?? .recommended
        panelOpacity = defaults.object(forKey: "panelOpacity") as? Double ?? Self.defaultOpacity
        glassControls = defaults.object(forKey: "glassControls") as? Bool ?? true
        accent = defaults.string(forKey: "accent").flatMap(AccentChoice.init) ?? .blue
        appearance = defaults.string(forKey: "appearance").flatMap(AppearanceMode.init) ?? .system
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
