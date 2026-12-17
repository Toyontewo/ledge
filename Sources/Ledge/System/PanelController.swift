import AppKit
import SwiftUI

/// Re-runs `apply` whenever any observable value it reads changes.
@MainActor
func observeContinuously(_ apply: @escaping @MainActor () -> Void) {
    withObservationTracking {
        apply()
    } onChange: {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { observeContinuously(apply) }
        }
    }
}

/// Hosting view that reports size changes and lets clicks fall through (used inside the status item).
final class SizingHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?
    var passesClicksThrough = false

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        DispatchQueue.main.async { [weak self] in self?.onSizeChange?() }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        passesClicksThrough ? nil : super.hitTest(point)
    }
}

final class LedgePanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

/// Background behind the panel content: Liquid Glass, clear glass, frosted or solid,
/// with a tint layer whose alpha is the user's opacity setting.
final class PanelBackgroundView: NSView {
    private var effectView: NSView?
    private let tintView = NSView()
    private let cornerRadius: CGFloat
    private var currentStyle: PanelStyle?
    private var lastOpacity = AppSettings.defaultOpacity
    let content: NSView

    init(content: NSView, cornerRadius: CGFloat = 18) {
        self.content = content
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        tintView.wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(style: PanelStyle, opacity: Double) {
        if style != currentStyle { rebuild(style) }
        let alpha = style == .solid ? 1 : opacity
        let base = NSColor.windowBackgroundColor
        if #available(macOS 26, *), let glass = effectView as? NSGlassEffectView {
            // A light tint keeps glass legible; the layer above does the heavy lifting.
            glass.tintColor = base.withAlphaComponent(min(0.25, alpha * 0.4))
        }
        // Resolve the dynamic color against this view's appearance before handing it to the layer.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            tintView.layer?.backgroundColor = base.withAlphaComponent(alpha).cgColor
        }
        lastOpacity = opacity
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if let style = currentStyle { apply(style: style, opacity: lastOpacity) }
    }

    private func rebuild(_ style: PanelStyle) {
        currentStyle = style
        subviews.forEach { $0.removeFromSuperview() }
        content.removeFromSuperview()
        effectView = nil

        var host: NSView = self
        if style == .liquidGlass || style == .clearGlass, #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.style = style == .clearGlass ? .clear : .regular
            glass.cornerRadius = cornerRadius
            let inner = NSView()
            glass.contentView = inner
            effectView = glass
            pin(glass, in: self)
            host = inner
        } else if style != .solid {
            let fx = NSVisualEffectView()
            fx.material = .popover
            fx.blendingMode = .behindWindow
            fx.state = .active
            effectView = fx
            pin(fx, in: self)
            host = fx
        }
        pin(tintView, in: host)
        pin(content, in: host)
    }

    private func pin(_ view: NSView, in parent: NSView) {
        view.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            view.topAnchor.constraint(equalTo: parent.topAnchor),
            view.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
        ])
    }
}

extension Notification.Name {
    static let ledgePanelShown = Notification.Name("ledge.panel.shown")
}

/// Owns the menu bar item and the dropdown panel.
@MainActor
final class PanelController: NSObject {
    private let model: AppModel
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: LedgePanel!
    private var background: PanelBackgroundView!
    private var hosting: SizingHostingView<AnyView>!
    private var labelHost: SizingHostingView<AnyView>!
    private var clickMonitor: Any?
    /// While Settings is adjusting appearance, keep the panel visible without focus.
    private(set) var isPreviewing = false

    init(model: AppModel) {
        self.model = model
        super.init()
        setUpStatusItem()
        setUpPanel()
        observeContinuously { [weak self] in self?.applyAppearance() }
    }

    var isShown: Bool { panel.isVisible }

    // MARK: Status item

    private func setUpStatusItem() {
        guard let button = statusItem.button else { return }
        let label = MenuBarLabel()
            .environment(model.store)
            .environment(model.settings)
            .environment(model.pomodoro)
            .fixedSize()
        labelHost = SizingHostingView(rootView: AnyView(label))
        labelHost.passesClicksThrough = true
        labelHost.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(labelHost)
        NSLayoutConstraint.activate([
            labelHost.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            labelHost.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 6),
            labelHost.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -6),
        ])
        labelHost.onSizeChange = { [weak self] in self?.resizeStatusItem() }
        resizeStatusItem()

        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.setAccessibilityLabel("Ledge")
    }

    private func resizeStatusItem() {
        statusItem.length = ceil(labelHost.fittingSize.width) + 12
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showQuickMenu()
        } else {
            toggle()
        }
    }

    /// Right-click: Stint-style quick actions without opening the panel.
    private func showQuickMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Quick add…  (\(model.settings.hotKey.display))", action: #selector(quickAdd), keyEquivalent: "")
        let p = model.pomodoro
        if p.state.isActive {
            menu.addItem(withTitle: p.state.isRunning ? "Pause timer (\(p.countdown))" : "Resume timer",
                         action: #selector(toggleTimer), keyEquivalent: "")
            menu.addItem(withTitle: "Stop timer", action: #selector(stopTimer), keyEquivalent: "")
        } else {
            menu.addItem(withTitle: "Start focus session", action: #selector(toggleTimer), keyEquivalent: "")
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Quit Ledge", action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        statusItem.menu = menu
        statusItem.button?.performClick(nil)   // shows the menu anchored to the item
        statusItem.menu = nil
    }

    @objc private func quickAdd() { model.quickEntry.show() }
    @objc private func toggleTimer() {
        let p = model.pomodoro
        p.state.isActive ? p.toggle() : p.start()
    }
    @objc private func stopTimer() { model.pomodoro.stop() }
    @objc private func openSettings() { model.showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Panel

    private func setUpPanel() {
        let root = PopoverView()
            .environment(model.store)
            .environment(model.settings)
            .environment(model.pomodoro)
            .environment(model.router)
            .modifier(ThemeFromSettings(settings: model.settings))
        hosting = SizingHostingView(rootView: AnyView(root))
        hosting.sizingOptions = [.intrinsicContentSize]
        hosting.onSizeChange = { [weak self] in self?.fitToContent() }

        background = PanelBackgroundView(content: hosting)

        panel = LedgePanel(contentRect: NSRect(x: 0, y: 0, width: Theme.popoverWidth, height: 300),
                           styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                           backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.animationBehavior = .utilityWindow
        panel.contentView = background
        panel.onEscape = { [weak self] in
            guard let self else { return }
            if self.model.router.editingTaskID != nil {
                self.model.router.editingTaskID = nil
            } else {
                self.close(reason: "escape")
            }
        }

        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPreviewing else { return }
                // A menu or popover opened from inside the panel takes key briefly; don't close for those.
                if let key = NSApp.keyWindow, key.parent == self.panel || key == self.panel { return }
                self.close(reason: "resignKey (key now: \(NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "none"))")
            }
        }
    }

    private func applyAppearance() {
        let s = model.settings
        let appearance = s.appearance.nsAppearance
        panel.appearance = appearance
        model.quickEntry.setAppearance(appearance)
        background.apply(style: s.panelStyle, opacity: s.panelOpacity)
        panel.hasShadow = true
        panel.invalidateShadow()
    }

    func toggle() {
        panel.isVisible && !isPreviewing ? close(reason: "toggle") : show()
    }

    func show() {
        isPreviewing = false
        fitToContent()
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        statusItem.button?.highlight(true)
        NotificationCenter.default.post(name: .ledgePanelShown, object: nil)
        model.store.refresh()
        startClickMonitor()
    }

    /// Drop down for a check-in without stealing keystrokes from whatever you're typing in.
    /// A click outside closes it as usual.
    func showWithoutFocus() {
        guard !panel.isVisible else { return }
        isPreviewing = false
        fitToContent()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 1
        }
        statusItem.button?.highlight(true)
        startClickMonitor()
    }

    /// Show without taking focus, so Settings stays usable while you tweak appearance.
    func showPreview() {
        if !panel.isVisible {
            fitToContent()
            panel.alphaValue = 1
            panel.orderFront(nil)
        }
        isPreviewing = true
    }

    func endPreview() {
        guard isPreviewing else { return }
        isPreviewing = false
        if !panel.isKeyWindow { close() }
    }

    private(set) var lastCloseReason = "never closed"

    func close(reason: String = "external") {
        lastCloseReason = reason
        isPreviewing = false
        stopClickMonitor()
        statusItem.button?.highlight(false)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.panel.alphaValue == 0 else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
                self.model.router.editingTaskID = nil
            }
        })
    }

    private func startClickMonitor() {
        stopClickMonitor()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPreviewing else { return }
                self.close(reason: "click outside")
            }
        }
    }

    private func stopClickMonitor() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    /// Debug: describe the live panel (`--show-panel --dump <file>`).
    /// Debug: open the panel, switch tabs, and sample the panel height every frame,
    /// to check resizes are animated rather than jumping.
    func traceTabSwitches(to path: String) {
        show()
        var log = "reminders: \(model.store.access)\n"
        let start = Date()
        let steps: [(Double, PopoverRouter.Tab?, String?)] = [
            (0.6, .upcoming, nil), (1.4, .focus, nil), (2.2, .today, nil),
            (3.0, nil, model.store.open.first?.id), (3.8, nil, nil),
        ]
        for (t, tab, edit) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [self] in
                if let tab { model.router.tab = tab; log += "--- \(tab)\n" }
                else { model.router.editingTaskID = edit; log += "--- editor \(edit ?? "closed")\n" }
            }
        }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let el = Date().timeIntervalSince(start)
                log += String(format: "%.3f h=%.1f\n", el, self.panel.frame.height)
                if el > 4.6 {
                    self.traceTimer?.invalidate()
                    try? log.write(toFile: path, atomically: true, encoding: .utf8)
                }
            }
        }
        traceTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    private var traceTimer: Timer?

    func debugDump() -> String {
        func tree(_ v: NSView, _ depth: Int) -> String {
            guard depth < 4 else { return "" }
            let line = String(repeating: "  ", count: depth) + "\(type(of: v)) \(v.frame.size)\n"
            return line + v.subviews.map { tree($0, depth + 1) }.joined()
        }
        let button = statusItem.button?.window?.frame ?? .zero
        let settingsWin = NSApp.windows.first { $0.contentViewController is SettingsTabController }
        let screenHeight = NSScreen.main?.visibleFrame.height ?? 0
        let paneSizes = (settingsWin?.contentViewController as? SettingsTabController)?.tabViewItems
            .map { "\($0.label): \($0.viewController?.view.fittingSize ?? .zero)" }
            .joined(separator: ", ") ?? ""
        return """
        statusItem window: \(button)  length: \(statusItem.length)
        panel visible: \(panel.isVisible) key: \(panel.isKeyWindow) frame: \(panel.frame) content fits: \(hosting.fittingSize) tab: \(model.router.tab) reminders: \(model.store.access)
        style: \(model.settings.panelStyle) opacity: \(model.settings.panelOpacity)
        last close: \(lastCloseReason)
        settings window: \(settingsWin.map { "\($0.frame) visible: \($0.isVisible) title: \($0.title)" } ?? "none")  screen visible height: \(screenHeight)
        panes: \(paneSizes)
        \(tree(background, 0))
        """
    }

    /// Size to the SwiftUI content and hang the panel under the menu bar item.
    private func fitToContent() {
        guard let panel else { return }
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return }
        var frame = NSRect(origin: .zero, size: NSSize(width: Theme.popoverWidth, height: ceil(size.height)))
        if let buttonWindow = statusItem.button?.window {
            let anchor = buttonWindow.frame
            let screen = buttonWindow.screen ?? NSScreen.main
            let visible = screen?.visibleFrame ?? anchor
            var x = anchor.midX - frame.width / 2
            x = min(max(x, visible.minX + 8), visible.maxX - frame.width - 8)
            frame.origin = NSPoint(x: x.rounded(), y: (anchor.minY - 6 - frame.height).rounded())
        }
        guard frame != panel.frame else { return }
        // Resize in step with the SwiftUI transition while open; jump when hidden.
        if panel.isVisible && panel.alphaValue > 0 && abs(frame.height - panel.frame.height) > 1 {
            let (a, b, c, d) = Motion.controlPoints
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Motion.pageDuration
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: a, b, c, d)
                ctx.allowsImplicitAnimation = true
                panel.animator().setFrame(frame, display: true)
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated { self?.panel.invalidateShadow() }
            }
        } else {
            panel.setFrame(frame, display: true, animate: false)
            panel.invalidateShadow()
        }
    }
}

/// Feeds the user's appearance preferences into the SwiftUI environment.
struct ThemeFromSettings: ViewModifier {
    let settings: AppSettings
    func body(content: Content) -> some View {
        content
            .environment(\.ledgeTheme, LedgeTheme(settings: settings))
            .tint(settings.accent.color)
    }
}
