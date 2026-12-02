import LedgeCore
import SwiftUI

/// Settings is split into toolbar tabs (the standard macOS layout) so no pane outgrows the screen.
enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, focus, alerts, sounds, shortcut
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .focus: "Focus"
        case .alerts: "Alerts"
        case .sounds: "Sounds"
        case .shortcut: "Shortcut"
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintpalette"
        case .focus: "timer"
        case .alerts: "bell.badge"
        case .sounds: "speaker.wave.2"
        case .shortcut: "command"
        }
    }
}

struct SettingsPaneView: View {
    let pane: SettingsPane
    var onHotKeyChange: () -> Void = {}
    var onAppearanceChange: () -> Void = {}

    var body: some View {
        Group {
            switch pane {
            case .general: GeneralPane()
            case .appearance: Form { AppearanceSection(onChange: onAppearanceChange) }
            case .focus: FocusPane()
            case .alerts: AlertsPane()
            case .sounds: SoundsPane()
            case .shortcut: ShortcutPane(onHotKeyChange: onHotKeyChange)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// All panes stacked, used only for preview screenshots.
struct SettingsView: View {
    var onHotKeyChange: () -> Void = {}
    var onAppearanceChange: () -> Void = {}
    var body: some View {
        VStack(spacing: 0) {
            ForEach(SettingsPane.allCases) { SettingsPaneView(pane: $0) }
        }
    }
}

struct GeneralPane: View {
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var launchAtLogin = LoginItem.isEnabled
    @ViewState private var loginError: String?

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage ?? NSImage())
                        .resizable()
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ledge").font(.system(size: 15, weight: .semibold))
                        Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"). Tasks live in Apple Reminders.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Picker("Menu bar shows", selection: $settings.menuBarStyle) {
                    ForEach(MenuBarStyle.allCases) { Text($0.label).tag($0) }
                }
                Picker("New tasks go to", selection: $settings.defaultListID) {
                    Text("Reminders default").tag(String?.none)
                    ForEach(store.lists) { Text($0.title).tag(Optional($0.id)) }
                }
                Toggle("Show tasks without a date in Today", isOn: $settings.showAnytime)
                LabeledContent("Read dates in") {
                    Menu(settings.dateLanguages.map(\.name).joined(separator: ", ")) {
                        ForEach(DateLanguage.allCases) { lang in
                            Toggle(lang.name, isOn: Binding(
                                get: { settings.dateLanguages.contains(lang) },
                                set: { on in
                                    if on { settings.dateLanguages.append(lang) }
                                    else { settings.dateLanguages.removeAll { $0 == lang } }
                                }
                            ))
                            .disabled(lang == .english)
                        }
                    }
                    .fixedSize()
                }
                .help("Type dates like “\(settings.dateLanguages.last?.example ?? DateLanguage.english.example)”.")
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        loginError = LoginItem.set(on)
                        launchAtLogin = LoginItem.isEnabled
                    }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
            Section {
                Button("Open Reminders privacy settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                }
            }
        }
    }
}

struct FocusPane: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                Stepper(value: $settings.pomodoro.focusMinutes, in: 5...120, step: 5) {
                    LabeledContent("Focus", value: "\(settings.pomodoro.focusMinutes) min")
                }
                Stepper(value: $settings.pomodoro.shortBreakMinutes, in: 1...30) {
                    LabeledContent("Short break", value: "\(settings.pomodoro.shortBreakMinutes) min")
                }
                Stepper(value: $settings.pomodoro.longBreakMinutes, in: 5...60, step: 5) {
                    LabeledContent("Long break", value: "\(settings.pomodoro.longBreakMinutes) min")
                }
                Stepper(value: $settings.pomodoro.sessionsBeforeLongBreak, in: 2...8) {
                    LabeledContent("Long break every", value: "\(settings.pomodoro.sessionsBeforeLongBreak) sessions")
                }
            }
            Section {
                Toggle("Start breaks automatically", isOn: $settings.pomodoro.autoStartBreaks)
                Toggle("Start next focus automatically", isOn: $settings.pomodoro.autoStartFocus)
            }
        }
    }
}

struct AlertsPane: View {
    @Environment(AppSettings.self) private var settings
    @Environment(Notifier.self) private var notifier

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                LabeledContent("Notifications") {
                    HStack(spacing: 8) {
                        switch notifier.permission {
                        case .allowed:
                            Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        case .denied:
                            Label("Off", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Button("Turn on…") { notifier.openSystemSettings() }
                        case .notAsked, .unknown:
                            Button("Allow…") { Task { await notifier.refreshPermission(askIfNeeded: true) } }
                        }
                    }
                }
            } footer: {
                if notifier.permission == .denied {
                    Text("macOS is blocking Ledge's notifications. Turn on Allow notifications for Ledge in System Settings. Until then Ledge still plays a sound and drops its panel down when a session ends.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Section("Focus timer") {
                Picker("Heads-up before a session ends", selection: $settings.focusAlerts.headsUpMinutes) {
                    Text("Off").tag(0)
                    ForEach([1, 2, 5], id: \.self) { Text("\($0) min").tag($0) }
                }
                Picker("If the next session hasn't started", selection: $settings.focusAlerts.idleNudgeMinutes) {
                    Text("Don't nudge").tag(0)
                    ForEach([2, 5, 10, 15], id: \.self) { Text("Nudge every \($0) min").tag($0) }
                }
                Picker("If the timer is paused for", selection: $settings.focusAlerts.pausedNudgeMinutes) {
                    Text("Don't nudge").tag(0)
                    ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) min").tag($0) }
                }
                Toggle("Open Ledge when a session ends", isOn: $settings.focusAlerts.showPanelOnFinish)
            }
            Section {
                Picker("Heads-up before a task is due", selection: $settings.dueLeadMinutes) {
                    Text("Only at the due time").tag(0)
                    ForEach([5, 10, 15, 30, 60], id: \.self) { Text("\($0) min before").tag($0) }
                }
            } header: {
                Text("Tasks")
            } footer: {
                Text("Task alerts are Reminders alarms, so they also reach your iPhone and Watch. They come from the Reminders app: keep its notifications on. Applies to tasks you add or reschedule from now on.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task { await notifier.refreshPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await notifier.refreshPermission() }
        }
    }
}

struct SoundsPane: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                Toggle("Play sounds", isOn: $settings.playSounds)
                LabeledContent("Volume") {
                    Slider(value: $settings.soundVolume, in: 0...1) {
                        EmptyView()
                    } minimumValueLabel: {
                        Image(systemName: "speaker.fill")
                    } maximumValueLabel: {
                        Image(systemName: "speaker.wave.3.fill")
                    } onEditingChanged: { editing in
                        if !editing { SoundPlayer.play(settings.sound(for: .complete), volume: settings.soundVolume) }
                    }
                    .frame(width: 220)
                }
                .disabled(!settings.playSounds)
            }
            Section {
                ForEach(SoundEvent.allCases) { event in
                    SoundPickerRow(event: event)
                }
            } footer: {
                Text("Choosing a sound plays it. Sounds come from macOS; add your own to ~/Library/Sounds.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.playSounds)
        }
    }
}

struct SoundPickerRow: View {
    let event: SoundEvent
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let binding = Binding<String>(
            get: { settings.sound(for: event) },
            set: { name in
                settings.setSound(name, for: event)
                SoundPlayer.play(name, volume: settings.soundVolume)
            }
        )
        HStack {
            Picker(event.label, selection: binding) {
                Text("None").tag(SoundPlayer.none)
                Divider()
                ForEach(SoundPlayer.available, id: \.self) { Text($0).tag($0) }
            }
            Button {
                SoundPlayer.play(settings.sound(for: event), volume: settings.soundVolume)
            } label: {
                Image(systemName: "play.circle")
            }
            .buttonStyle(.borderless)
            .help("Preview")
            .disabled(settings.sound(for: event) == SoundPlayer.none)
        }
    }
}

struct ShortcutPane: View {
    let onHotKeyChange: () -> Void
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                LabeledContent("Quick add") {
                    HotKeyRecorder(hotKey: $settings.hotKey, onChange: onHotKeyChange)
                }
                if HotKeyCenter.shared.lastStatus != noErr {
                    Text("macOS refused this shortcut. Another app may already use it.")
                        .font(.caption).foregroundStyle(.red)
                }
            } footer: {
                Text("Press it in any app to add a task. Try “pay rent fri 9am”, “gym every mon”, “call mom tonight”, or add “!” for priority.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("In the panel") {
                LabeledContent("Today, Upcoming, Focus", value: "⌘1  ⌘2  ⌘3")
                LabeledContent("Start or pause timer (Focus tab)", value: "Space")
                LabeledContent("Back or close", value: "Esc")
                LabeledContent("Settings", value: "⌘,")
            }
        }
    }
}

/// Click, then press the new shortcut. Esc cancels.
struct HotKeyRecorder: View {
    @Binding var hotKey: HotKey
    let onChange: () -> Void
    @ViewState private var recording = false
    @ViewState private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? "Press keys…" : hotKey.display)
                    .font(.system(size: 12, weight: .medium).monospaced())
                    .frame(minWidth: 90)
            }
            if hotKey != .default {
                Button {
                    hotKey = .default
                    onChange()
                } label: { Image(systemName: "arrow.uturn.backward") }
                .buttonStyle(.borderless)
                .help("Reset to ⌥Space")
            }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        HotKeyCenter.shared.unregister()   // so the current shortcut can be pressed while recording
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {   // Esc
                stop()
                return nil
            }
            if let key = HotKey(event: event) {
                hotKey = key
                stop()
                return nil
            }
            NSSound.beep()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            onChange()
        }
    }
}

/// Panel background, opacity, glass controls, accent and light/dark.
struct AppearanceSection: View {
    let onChange: () -> Void
    @Environment(AppSettings.self) private var settings

    private var glassSupported: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    var body: some View {
        @Bindable var settings = settings
        Section {
            Picker("Background", selection: $settings.panelStyle) {
                ForEach(PanelStyle.available) { style in
                    Text(style == .recommended ? "\(style.label) (recommended)" : style.label).tag(style)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Background opacity")
                    Spacer()
                    Text("\(Int((settings.panelOpacity * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.panelOpacity, in: 0...1) {
                    EmptyView()
                } minimumValueLabel: {
                    Image(systemName: "circle.dotted").help("See-through")
                } maximumValueLabel: {
                    Image(systemName: "circle.fill").help("Solid")
                }
                .disabled(settings.panelStyle == .solid)
                Text(settings.panelStyle == .solid
                     ? "Solid ignores opacity."
                     : "Lower is more see-through. 25 to 40% keeps text readable over busy wallpapers.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle("Glass buttons and fields", isOn: $settings.glassControls)
                .disabled(!glassSupported)
                .help("Liquid Glass on controls only. Task rows stay plain so they're easy to read.")

            LabeledContent("Accent") {
                HStack(spacing: 7) {
                    ForEach(AccentChoice.allCases) { choice in
                        Button {
                            settings.accent = choice
                        } label: {
                            Circle()
                                .fill(choice.color)
                                .frame(width: 16, height: 16)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(settings.accent == choice ? 0.8 : 0), lineWidth: 2)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(choice.rawValue.capitalized)
                    }
                }
            }

            Picker("Theme", selection: $settings.appearance) {
                ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack {
                Spacer()
                Button("Reset to recommended") { settings.resetAppearance() }
            }
        } footer: {
            Text("The panel stays open beside this window while you adjust these.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onChange(of: settings.panelStyle) { onChange() }
        .onChange(of: settings.panelOpacity) { onChange() }
        .onChange(of: settings.glassControls) { onChange() }
        .onChange(of: settings.accent) { onChange() }
        .onChange(of: settings.appearance) { onChange() }
    }
}
