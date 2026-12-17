import AppKit
import LedgeCore
import SwiftUI

/// `Ledge --render-previews <dir>` renders the popover with sample data to PNGs and exits.
/// Used to check layout without granting Reminders access or clicking the menu bar.
@MainActor
enum PreviewRenderer {
    static func run(outputDirectory: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let dir = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let store = sampleStore()
        let defaults = UserDefaults(suiteName: "ledge.preview.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults)
        settings.nowTaskID = "1"
        // Liquid Glass is drawn by the window server, so it can't appear in an offscreen snapshot.
        settings.glassControls = false
        let pomodoro = PomodoroController(settings: settings)
        let router = PopoverRouter()
        let notifier = Notifier()

        func popover() -> some View {
            PopoverView()
                .environment(store).environment(settings).environment(pomodoro).environment(router)
                .modifier(ThemeFromSettings(settings: settings))
        }

        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let suffix = appearance == .aqua ? "light" : "dark"
            router.editingTaskID = nil
            router.tab = .today
            settings.anytimeExpanded = false
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("today-\(suffix).png"))
            settings.anytimeExpanded = true
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("today-anytime-\(suffix).png"))
            settings.anytimeExpanded = false
            router.tab = .upcoming
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("upcoming-\(suffix).png"))
            router.tab = .focus
            pomodoro.simulateForPreview(taskID: "2", title: "Script: why we procrastinate", elapsed: 6 * 60 + 18, completed: 2)
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("focus-\(suffix).png"))
            router.tab = .today
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("today-focusing-\(suffix).png"))
            pomodoro.stop()
            router.tab = .focus
            pomodoro.simulateFinishedForPreview(taskID: "2", title: "Script: why we procrastinate")
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("focus-checkin-\(suffix).png"))
            pomodoro.stop()
            router.editingTaskID = "7"
            render(popover(), appearance: appearance, to: dir.appendingPathComponent("editor-\(suffix).png"))
            router.editingTaskID = nil
            for pane in SettingsPane.allCases {
                let prefs = SettingsPaneView(pane: pane).environment(store).environment(settings).environment(notifier)
                    .modifier(ThemeFromSettings(settings: settings))
                render(prefs, appearance: appearance, to: dir.appendingPathComponent("settings-\(pane.rawValue)-\(suffix).png"))
            }
            let quick = QuickEntryView(onDone: {}).environment(store).environment(settings)
                .modifier(ThemeFromSettings(settings: settings)).padding(30)
            render(quick, appearance: appearance, to: dir.appendingPathComponent("quick-entry-\(suffix).png"))
            let label = HStack(spacing: 18) {
                MenuBarLabel()
            }
            .environment(store).environment(settings).environment(pomodoro)
            .padding(.horizontal, 12).padding(.vertical, 4)
            render(label, appearance: appearance, to: dir.appendingPathComponent("menubar-\(suffix).png"))
        }
        print("Wrote previews to \(dir.path)")
    }

    /// Fake tasks, for previews and `--sample-data` runs of the real app.
    static func sampleStore() -> ReminderStore {
        let lists = [
            ListInfo(id: "p", title: "Personal", color: RGBA(r: 0.20, g: 0.52, b: 0.96)),
            ListInfo(id: "c", title: "Clarity Ideas", color: RGBA(r: 0.80, g: 0.30, b: 0.78)),
            ListInfo(id: "a", title: "Agency", color: RGBA(r: 0.22, g: 0.70, b: 0.42)),
        ]
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        func at(_ dayOffset: Int, _ hour: Int?, _ minute: Int = 0) -> Date {
            let d = cal.date(byAdding: .day, value: dayOffset, to: today)!
            guard let hour else { return d }
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: d)!
        }
        func item(_ id: String, _ title: String, _ list: Int, due: Date? = nil, time: Bool = false,
                  done: Bool = false, priority: Bool = false, rec: Recurrence? = nil, notes: String? = nil) -> TaskItem {
            TaskItem(id: id, title: title, notes: notes, due: due, hasTime: time, isCompleted: done,
                     completionDate: done ? now.addingTimeInterval(-3600) : nil, list: lists[list],
                     isHighPriority: priority, recurrence: rec, creationDate: now)
        }
        let open = [
            item("1", "Send proposal to first client", 2, due: at(0, 23, 30), time: true, priority: true),
            item("2", "Script: why we procrastinate", 1, due: at(0, nil), notes: "Hook ideas in Notes"),
            item("3", "Pay rent", 0, due: at(-1, nil)),
            item("4", "Gym", 0, due: at(0, 23, 45), time: true, rec: .weekly(weekday: 2)),
            item("5", "Reply to Upwork lead", 2),
            item("6", "Edit thumbnail for Friday upload", 1, due: at(1, 10), time: true),
            item("7", "Call mom", 0, due: at(1, 18), time: true),
            item("8", "Record voiceover", 1, due: at(3, nil)),
            item("9", "Invoice template", 2, due: at(5, 9), time: true),
        ]
        let done = [
            item("d1", "Morning walk", 0, due: at(0, 8), time: true, done: true),
            item("d2", "Outline next video", 1, due: at(0, nil), done: true),
        ]

        return ReminderStore(preview: open, done: done, lists: lists)
    }

    private static func render<V: View>(_ view: V, appearance: NSAppearance.Name, to url: URL) {
        let root = view.background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: root)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        // Let async layout (geometry callbacks, scroll sizing) settle, then size to fit.
        for _ in 0..<3 {
            let size = host.fittingSize
            window.setContentSize(size)
            host.frame = NSRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        }
        let scale: CGFloat = 2
        let bounds = host.bounds
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale),
                                         pixelsHigh: Int(bounds.height * scale), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = bounds.size
        host.cacheDisplay(in: bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
