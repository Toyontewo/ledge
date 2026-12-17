import AppKit
import SwiftUI

/// Toolbar-tabbed Settings window. Each pane is its own hosting controller and the
/// window resizes to the selected pane, so it never grows taller than the screen.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) {
        self.model = model
    }

    func show(pane: SettingsPane? = nil) {
        let window = window ?? makeWindow()
        self.window = window
        window.appearance = model.settings.appearance.nsAppearance
        if let pane, let tabs = window.contentViewController as? SettingsTabController,
           let index = SettingsPane.allCases.firstIndex(of: pane) {
            tabs.selectedTabViewItemIndex = index
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let tabs = SettingsTabController()
        tabs.tabStyle = .toolbar
        for pane in SettingsPane.allCases {
            let view = SettingsPaneView(
                pane: pane,
                onHotKeyChange: { [weak model] in model?.applyHotKey() },
                onAppearanceChange: { [weak model] in model?.panel.showPreview() }
            )
            .environment(model.store)
            .environment(model.settings)
            .environment(model.notifier)
            .modifier(ThemeFromSettings(settings: model.settings))
            let controller = NSHostingController(rootView: view)
            controller.sizingOptions = [.preferredContentSize]
            controller.title = pane.title
            let item = NSTabViewItem(viewController: controller)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
            tabs.addTabViewItem(item)
        }

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        tabs.fitWindow(animated: false)
        return window
    }

    func windowWillClose(_ notification: Notification) {
        model.panel.endPreview()
    }
}

final class SettingsTabController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        view.window?.title = tabViewItem?.label ?? "Settings"
        fitWindow(animated: true)
    }

    /// Resize to the selected pane, keeping the window's top edge where it is.
    func fitWindow(animated: Bool) {
        guard let window = view.window,
              let selected = tabViewItems[safe: selectedTabViewItemIndex]?.viewController else { return }
        let content = selected.view.fittingSize
        guard content.height > 0 else { return }
        let maxHeight = (window.screen?.visibleFrame.height ?? 900) - 80
        let size = NSSize(width: max(480, content.width), height: min(content.height, maxHeight))
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin.x = window.frame.minX
        frame.origin.y = window.frame.maxY - frame.height
        window.setFrame(frame, display: true, animate: animated)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
