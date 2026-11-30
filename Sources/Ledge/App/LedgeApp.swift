import AppKit
import SwiftUI

@main
enum Entry {
    static func main() {
        MainActor.assumeIsolated {
            if let i = CommandLine.arguments.firstIndex(of: "--render-previews") {
                let dir = CommandLine.arguments.indices.contains(i + 1) ? CommandLine.arguments[i + 1] : "previews"
                PreviewRenderer.run(outputDirectory: dir)
                return
            }
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            withExtendedLifetime(delegate) { app.run() }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel(settings: AppSettings(), store: ReminderStore())

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMainMenu(target: self)
        _ = model.panel   // creates the menu bar item
        model.applyHotKey()
        if let i = CommandLine.arguments.firstIndex(of: "--show-settings") {
            let pane = CommandLine.arguments.indices.contains(i + 1)
                ? SettingsPane(rawValue: CommandLine.arguments[i + 1]) : nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [model] in model.settingsWindow.show(pane: pane) }
        }
        if CommandLine.arguments.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [model] in model.panel.show() }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--dump"), CommandLine.arguments.indices.contains(i + 1) {
            let path = CommandLine.arguments[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [model] in
                try? model.panel.debugDump().write(toFile: path, atomically: true, encoding: .utf8)
            }
        }
    }

    @objc func showSettings(_ sender: Any?) { model.showSettings() }

    /// Accessory apps still need an Edit menu, or ⌘C / ⌘V / ⌘A don't work in text fields.
    private static func makeMainMenu(target: AppDelegate) -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Ledge")
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings(_:)), keyEquivalent: ",")
        settings.target = target
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Ledge", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = window
        main.addItem(windowItem)
        return main
    }
}
