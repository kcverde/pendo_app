import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem!
    private var shortcut: HotKeyController!
    private let showItem = NSMenuItem()
    private var panel: EditorPanel!

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = EditorPanel(store: .selected(in: .standard))
        shortcut = HotKeyController { [weak self] in self?.panel.toggle() }
        panel.shortcut = shortcut
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "Pendo")
        let menu = NSMenu()
        showItem.target = self
        showItem.action = #selector(showEditor)
        updateShortcutLabel()
        menu.addItem(showItem)
        menu.addItem(withTitle: "Change Shortcut…", action: #selector(changeShortcut), keyEquivalent: "").target = self
        menu.addItem(.separator())
        for (title, action) in [
            ("Open Note…", #selector(EditorPanel.openNote)),
            ("Save Note As…", #selector(EditorPanel.saveNoteAs)),
            ("Use Default Note", #selector(EditorPanel.useDefaultNote)),
            ("Show in Finder", #selector(EditorPanel.showInFinder))
        ] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = panel
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Pendo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        panel.showEditor()
        if !shortcut.isRegistered {
            let alert = NSAlert()
            alert.messageText = "Couldn't register " + shortcut.label
            alert.informativeText = "Choose Change Shortcut… from the pencil menu to set another shortcut."
            alert.beginSheetModal(for: panel)
        }
    }

    private func updateShortcutLabel() {
        let suffix = shortcut.isRegistered ? "     " + shortcut.label : ""
        showItem.title = "Show Pendo" + suffix
        item.button?.toolTip = "Pendo" + suffix
    }

    @objc private func changeShortcut() {
        guard panel.attachedSheet == nil else { return }
        panel.showEditor()
        shortcut.configure(on: panel) { [weak self] in self?.updateShortcutLabel() }
    }

    @objc private func showEditor() {
        panel.showEditor()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.showEditor()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let panel, !panel.savePendingChanges() else { return .terminateNow }
        panel.showEditor()
        let alert = NSAlert()
        alert.messageText = "Pendo couldn't save your note."
        alert.informativeText = "Keep editing to retry or export a copy. Quitting now discards unsaved changes."
        alert.addButton(withTitle: "Keep Editing")
        alert.addButton(withTitle: "Quit Anyway").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
