import AppKit
import SwiftUI

extension Notification.Name {
    static let ledgeQuickEntryShown = Notification.Name("ledge.quickEntry.shown")
}

/// Borderless panels refuse key status by default; this one needs typing.
final class QuickEntryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

/// The floating "add a task from anywhere" box opened by the global shortcut.
@MainActor
final class QuickEntryController {
    private let model: AppModel
    private var panel: QuickEntryPanel?
    private var resignObserver: NSObjectProtocol?
    private var appearanceOverride: NSAppearance?
    private var background: PanelBackgroundView?
    private var host: NSView?

    init(model: AppModel) {
        self.model = model
    }

    func toggle() {
        if panel?.isVisible == true { close() } else { show() }
    }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        if let size = host?.fittingSize, size.width > 0 { panel.setContentSize(size) }
        position(panel)
        panel.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: .ledgeQuickEntryShown, object: nil)
    }

    func close() {
        panel?.orderOut(nil)
    }

    func setAppearance(_ appearance: NSAppearance?) {
        appearanceOverride = appearance
        panel?.appearance = appearance
        background?.apply(style: model.settings.panelStyle, opacity: model.settings.panelOpacity)
    }

    private func makePanel() -> QuickEntryPanel {
        let panel = QuickEntryPanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 120),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.appearance = appearanceOverride

        let root = QuickEntryView(onDone: { [weak self] in self?.close() })
            .environment(model.store)
            .environment(model.settings)
            .modifier(ThemeFromSettings(settings: model.settings))
        let host = NSHostingView(rootView: root)
        let background = PanelBackgroundView(content: host, cornerRadius: 18)
        background.apply(style: model.settings.panelStyle, opacity: model.settings.panelOpacity)
        panel.contentView = background
        self.background = background
        self.host = host

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        return panel
    }

    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let size = panel.frame.size
        let x = frame.midX - size.width / 2
        let y = frame.minY + frame.height * 0.68
        panel.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
    }
}
