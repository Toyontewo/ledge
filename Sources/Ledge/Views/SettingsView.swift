import LedgeCore
import SwiftUI

struct SettingsView: View {
    let onHotKeyChange: () -> Void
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
                PomodoroLengthControls(settings: $settings.pomodoro)
                    .controlSize(.regular)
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
