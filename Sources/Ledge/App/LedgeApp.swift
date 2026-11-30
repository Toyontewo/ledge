import AppKit
import SwiftUI

@main
enum Entry {
    static func main() {
        if let i = CommandLine.arguments.firstIndex(of: "--render-previews") {
            let dir = CommandLine.arguments.indices.contains(i + 1) ? CommandLine.arguments[i + 1] : "previews"
            MainActor.assumeIsolated { PreviewRenderer.run(outputDirectory: dir) }
            return
        }
        LedgeApp.main()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(settings: AppSettings(), store: ReminderStore())

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.applyHotKey()
    }
}

struct LedgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(delegate.model.store)
                .environment(delegate.model.settings)
                .environment(delegate.model.pomodoro)
                .environment(delegate.model.router)
        } label: {
            MenuBarLabel()
                .environment(delegate.model.store)
                .environment(delegate.model.settings)
                .environment(delegate.model.pomodoro)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(onHotKeyChange: { delegate.model.applyHotKey() })
                .environment(delegate.model.store)
                .environment(delegate.model.settings)
        }
    }
}
