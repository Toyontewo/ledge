import AppKit
import SwiftUI

/// A plain AppKit window for Settings (the app has no SwiftUI scenes).
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        window.appearance = model.settings.appearance.nsAppearance
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let root = SettingsView(
            onHotKeyChange: { [weak model] in model?.applyHotKey() },
            onAppearanceChange: { [weak model] in model?.panel.showPreview() }
        )
        .environment(model.store)
        .environment(model.settings)
        .modifier(ThemeFromSettings(settings: model.settings))

        let controller = NSHostingController(rootView: root)
        controller.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: controller)
        window.title = "Ledge Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("LedgeSettings")
        return window
    }

    func windowWillClose(_ notification: Notification) {
        model.panel.endPreview()
    }
}
