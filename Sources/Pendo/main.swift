import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem!
    private var shortcut: HotKey?
    private var panel: EditorPanel!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let store = NoteStore(url: support.appendingPathComponent("Pendo/Note.md"))
        panel = EditorPanel(store: store)
        shortcut = HotKey { [weak self] in self?.panel.toggle() }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "Pendo")
        item.button?.toolTip = "Pendo  " + HotKey.label
        let menu = NSMenu()
        let title = shortcut == nil ? "Show Pendo" : "Show Pendo     " + HotKey.label
        menu.addItem(withTitle: title, action: #selector(showEditor), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Pendo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        panel.showEditor()
        if shortcut == nil {
            let alert = NSAlert()
            alert.messageText = "Couldn't register " + HotKey.label
            alert.informativeText = "Use the pencil in the menu bar to open Pendo. If another app uses this shortcut, free it and reopen Pendo."
            alert.beginSheetModal(for: panel)
        }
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
