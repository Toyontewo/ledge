import LedgeCore
import SwiftUI

struct SettingsView: View {
    let onHotKeyChange: () -> Void
    var onAppearanceChange: () -> Void = {}
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var launchAtLogin = LoginItem.isEnabled
    @ViewState private var loginError: String?

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("General") {
                Picker("Menu bar shows", selection: $settings.menuBarStyle) {
                    ForEach(MenuBarStyle.allCases) { Text($0.label).tag($0) }
                }
                Picker("New tasks go to", selection: $settings.defaultListID) {
                    Text("Reminders default").tag(String?.none)
                    ForEach(store.lists) { Text($0.title).tag(Optional($0.id)) }
                }
                Toggle("Show tasks without a date in Today", isOn: $settings.showAnytime)
                Toggle("Play sounds", isOn: $settings.playSounds)
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        loginError = LoginItem.set(on)
                        launchAtLogin = LoginItem.isEnabled
                    }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }

            AppearanceSection(onChange: onAppearanceChange)

            Section("Quick entry") {
                LabeledContent("Shortcut") {
                    HotKeyRecorder(hotKey: $settings.hotKey, onChange: onHotKeyChange)
                }
                if HotKeyCenter.shared.lastStatus != noErr {
                    Text("macOS refused this shortcut. Another app may already use it.")
                        .font(.caption).foregroundStyle(.red)
                }
                Text("Press the shortcut anywhere to add a task. Try “pay rent fri 9am”, “gym every mon”, “call mom tonight”, or add “!” for priority.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Focus timer") {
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
                Toggle("Start breaks automatically", isOn: $settings.pomodoro.autoStartBreaks)
                Toggle("Start next focus automatically", isOn: $settings.pomodoro.autoStartFocus)
            }

            Section {
                LabeledContent("Storage", value: "Apple Reminders")
                Button("Open Reminders privacy settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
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
        } header: {
            Text("Appearance")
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
