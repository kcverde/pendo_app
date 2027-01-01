import AppKit
import UniformTypeIdentifiers

private final class NoteTextView: NSTextView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isEditable, string.isEmpty, let font else { return }
        var origin = textContainerOrigin
        origin.x += textContainer?.lineFragmentPadding ?? 0
        ("Start writing…" as NSString).draw(at: origin, withAttributes: [
            .font: font, .foregroundColor: NSColor.placeholderTextColor
        ])
    }
}

final class EditorPanel: NSPanel, NSTextViewDelegate, NSWindowDelegate, NSOpenSavePanelDelegate {
    private var store: NoteStore
    weak var shortcut: HotKeyController?
    private let noteTitle = NSTextField(labelWithString: "")
    private let heading = NSTitlebarAccessoryViewController()
    private let pinButton = NSButton()
    private let copyButton = NSButton()
    private var isPinned: Bool { defaults.object(forKey: "pinned") as? Bool ?? true }
    private static let defaultSize = 16
    private let defaults: UserDefaults
    private let editor = NoteTextView()
    private let copyName = NSTextField()
    private let warning = NSTextField(wrappingLabelWithString: "")
    private var pendingSave: Timer?
    private var dirty = false

    override var canBecomeKey: Bool { true }

    init(store: NoteStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        super.init(contentRect: NSRect(x: 0, y: 0, width: 620, height: 410),
                   styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = NSSize(width: 350, height: 200)
        delegate = self
        center()
        setFrameAutosaveName("PendoEditor")
        configureEditor()
        configureControls()
        updateTitle()
        refreshNote()
    }

    private func configureEditor() {
        backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(srgbRed: 0.125, green: 0.13, blue: 0.125, alpha: 1)
                : NSColor(srgbRed: 0.98, green: 0.976, blue: 0.965, alpha: 1)
        }
        if let theme = defaults.string(forKey: "theme") {
            appearance = NSAppearance(named: NSAppearance.Name(theme))
        }
        editor.isRichText = false
        editor.importsGraphics = false
        editor.allowsUndo = true
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticLinkDetectionEnabled = false
        setFontSize(defaults.object(forKey: "fontSize") as? Int ?? Self.defaultSize)
        editor.textColor = .labelColor
        editor.drawsBackground = false
        editor.textContainerInset = NSSize(width: 20, height: 14)
        editor.setAccessibilityLabel("Note")
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        editor.defaultParagraphStyle = style
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = editor

        warning.textColor = .systemRed
        warning.font = .systemFont(ofSize: 12)
        warning.isHidden = true
        let stack = NSStackView(views: [scroll, warning])
        stack.orientation = .vertical
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 12, right: 0)
        contentView = stack
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            warning.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -48),
        ])
        editor.delegate = self
        initialFirstResponder = editor
    }

    private func configureControls() {
        let controls = NSStackView()
        controls.spacing = 4
        for (button, image, label, action) in [
            (pinButton, "pin", "Keep visible when switching apps", #selector(togglePin)),
            (NSButton(), "circle.lefthalf.filled", "Toggle light and dark mode", #selector(toggleTheme)),
            (copyButton, "doc.on.doc", "Copy entire note", #selector(copyEntireNote)),
            (NSButton(), "square.and.arrow.down", "Export Markdown…", #selector(exportNote))
        ] {
            button.image = NSImage(systemSymbolName: image, accessibilityDescription: label)
            button.imagePosition = .imageOnly
            button.target = self
            button.action = action
            button.isBordered = false
            button.toolTip = label
            button.widthAnchor.constraint(equalToConstant: 26).isActive = true
            controls.addArrangedSubview(button)
        }
        updatePin()
        controls.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 10)
        controls.frame.size = NSSize(width: 126, height: 28)
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .right
        accessory.view = controls
        addTitlebarAccessoryViewController(accessory)

        // A long filename in the system title can overlap the accessory buttons.
        titleVisibility = .hidden
        noteTitle.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        noteTitle.lineBreakMode = .byTruncatingMiddle
        noteTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        heading.layoutAttribute = .left
        let headingStack = NSStackView(views: [noteTitle])
        headingStack.edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 4, right: 0)
        heading.view = headingStack
        addTitlebarAccessoryViewController(heading)
    }

    private func changeFontSize(by step: Int) {
        guard let font = editor.font else { return }
        setFontSize(Int(font.pointSize) + step)
        editor.scrollRangeToVisible(editor.selectedRange())
    }

    private func setFontSize(_ size: Int) {
        let size = min(max(size, 10), 40)
        editor.font = .monospacedSystemFont(ofSize: CGFloat(size), weight: .regular)
        defaults.set(size, forKey: "fontSize")
        editor.needsDisplay = true
    }

    @objc private func togglePin() {
        defaults.set(!isPinned, forKey: "pinned")
        updatePin()
    }

    private func updatePin() {
        let label = isPinned ? "Unpin to hide when focus changes" : "Pin to keep visible"
        pinButton.image = NSImage(systemSymbolName: isPinned ? "pin.fill" : "pin", accessibilityDescription: label)
        pinButton.toolTip = label
        pinButton.setAccessibilityLabel(label)
    }

    func windowDidResignKey(_ notification: Notification) {
        // Retire a failed switch message when leaving the current, healthy note.
        if !dirty && editor.isEditable { warning.isHidden = true }
        guard !isPinned, attachedSheet == nil else { return }
        // Let AppKit finish switching windows or presenting a sheet before ordering out.
        Task { @MainActor [weak self] in
            guard let self, isVisible, !isKeyWindow, !isPinned else { return }
            dismissEditor()
        }
    }

    func windowDidEndSheet(_ notification: Notification) {
        // A nonactivating panel needs focus back after the sheet detaches.
        Task { @MainActor [weak self] in
            guard let self, isVisible, attachedSheet == nil else { return }
            showEditor()
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        refreshNote()
    }

    private func refreshNote() {
        guard !dirty else { return }
        do {
            let text = try store.load()
            if !editor.isEditable || !editor.string.utf8.elementsEqual(text.utf8) {
                display(text, caret: defaults.object(forKey: "caret") as? Int)
            }
        } catch {
            editor.isEditable = false
            let recovery = store.hasReadableCopy ? " Use Save Note As… to keep the displayed text." : ""
            showError("Can't open the note. " + error.localizedDescription + recovery)
        }
    }

    private func display(_ text: String, caret: Int? = nil) {
        editor.undoManager?.removeAllActions()
        editor.isEditable = true
        editor.string = text
        let length = text.utf16.count
        editor.setSelectedRange(NSRange(location: min(max(caret ?? length, 0), length), length: 0))
        warning.isHidden = true
        resetCopy()
    }

    func showEditor() {
        makeKeyAndOrderFront(nil)
        if attachedSheet == nil {
            makeFirstResponder(editor)
            editor.scrollRangeToVisible(editor.selectedRange())
        }
    }

    func toggle() {
        guard attachedSheet == nil else { return }
        if isKeyWindow && isVisible {
            dismissEditor()
        } else {
            showEditor()
        }
    }

    private func dismissEditor() {
        guard attachedSheet == nil, savePendingChanges() else { return }
        let selection = editor.selectedRange()
        if selection.length > 0 {
            editor.setSelectedRange(NSRange(location: NSMaxRange(selection), length: 0))
        }
        orderOut(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        dismissEditor()
        return false
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, attachedSheet == nil, !editor.hasMarkedText() {
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            // Some input tools deliver the key directly instead of through Carbon.
            if (event.keyCode == 53 && modifiers.isEmpty) ||
                shortcut?.matches(event) == true {
                if !event.isARepeat { dismissEditor() }
                return
            }
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers?.lowercased()
        if (flags == .command || flags == [.command, .shift]), key == "+" || key == "=" {
            changeFontSize(by: 1)
            return true
        }
        if flags == .command {
            switch key {
            case "-": changeFontSize(by: -1)
            case "0": setFontSize(Self.defaultSize)
            case "w": dismissEditor()
            case "s":
                if savePendingChanges(), editor.isEditable { warning.isHidden = true }
            case "q": NSApp.terminate(nil)
            case "a": editor.selectAll(nil)
            case "x": editor.cut(nil)
            case "c": editor.copy(nil)
            case "v": editor.paste(nil)
            case "z": editor.undoManager?.undo()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        if flags == [.command, .shift], key == "z" {
            editor.undoManager?.redo()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    func textDidChange(_ notification: Notification) {
        editor.needsDisplay = true
        dirty = true
        pendingSave?.invalidate()
        pendingSave = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.savePendingChanges() }
        }
    }

    @discardableResult
    func savePendingChanges() -> Bool {
        pendingSave?.invalidate()
        pendingSave = nil
        if editor.isEditable { defaults.set(NSMaxRange(editor.selectedRange()), forKey: "caret") }
        guard dirty else { return true }
        do {
            try store.save(editor.string)
            dirty = false
            warning.isHidden = true
            return true
        } catch {
            showError("Not saved. " + error.localizedDescription + " Retry with ⌘S or choose Save Note As…")
            return false
        }
    }

    private func showError(_ message: String) {
        warning.stringValue = message
        warning.isHidden = false
    }

    @objc private func toggleTheme() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let name: NSAppearance.Name = dark ? .aqua : .darkAqua
        appearance = NSAppearance(named: name)
        defaults.set(name.rawValue, forKey: "theme")
    }

    @objc private func copyEntireNote() {
        copyNote(to: .general)
    }

    func copyNote(to pasteboard: NSPasteboard) {
        guard !editor.string.isEmpty else { return }
        pasteboard.clearContents()
        if pasteboard.setString(editor.string, forType: .string) {
            copyButton.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Copied")
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(resetCopy), object: nil)
            perform(#selector(resetCopy), with: nil, afterDelay: 1.2)
        }
    }

    @objc private func resetCopy() {
        copyButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: "Copy entire note")
    }

    func windowDidResize(_ notification: Notification) {
        sizeTitle()
    }

    private func sizeTitle() {
        // Leave space for the traffic lights and the right-hand controls.
        heading.view.frame.size = NSSize(width: max(48, frame.width - 242), height: 28)
    }

    private func updateTitle() {
        title = store.url == NoteStore.defaultURL ? "Pendo" : store.url.lastPathComponent
        noteTitle.stringValue = title
        noteTitle.toolTip = store.url.path
        sizeTitle()
    }

    @objc func showInFinder() {
        guard attachedSheet == nil else { return }
        savePendingChanges()
        if FileManager.default.fileExists(atPath: store.url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([store.url])
        } else {
            showEditor()
            let alert = NSAlert()
            alert.messageText = "No note file at this location"
            alert.informativeText = "Your first edit creates the default note. For a moved file, choose Open Note… from the pencil menu."
            alert.beginSheetModal(for: self)
        }
    }

    @objc func openNote() {
        guard attachedSheet == nil else { return }
        showEditor()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, UTType(filenameExtension: "md") ?? .text]
        panel.message = "Choose a UTF-8 text or Markdown file. Pendo will save edits directly to it."
        panel.beginSheetModal(for: self) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.switchNote(to: url)
        }
    }

    @objc func saveNoteAs() {
        guard attachedSheet == nil else { return }
        showEditor()
        guard store.hasReadableCopy else {
            showError("Pendo couldn't read the original file. Open a readable note before saving a copy.")
            return
        }

        // A directory picker avoids offering Replace for a new-file-only operation.
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Save"
        panel.message = "Choose a folder for the new copy. Pendo will edit the copy and keep the original."
        copyName.stringValue = store.url.lastPathComponent
        copyName.setAccessibilityLabel("Filename")
        let fields = NSStackView(views: [NSTextField(labelWithString: "Save As:"), copyName])
        fields.frame.size = NSSize(width: 380, height: 32)
        panel.accessoryView = fields
        panel.isAccessoryViewDisclosed = true
        panel.delegate = self
        panel.beginSheetModal(for: self) { [weak self] response in
            guard let self, response == .OK, let folder = panel.url else { return }
            do {
                let destination = try NoteStore.copyDestination(in: folder, named: self.copyName.stringValue)
                self.switchNote(to: destination, copy: true)
            } catch {
                self.showError(error.localizedDescription)
            }
        }
    }

    func panel(_ sender: Any, validate url: URL) throws {
        _ = try NoteStore.copyDestination(in: url, named: copyName.stringValue)
    }

    @objc func useDefaultNote() {
        guard attachedSheet == nil else { return }
        showEditor()
        switchNote(to: NoteStore.defaultURL)
    }

    func switchNote(to url: URL, copy: Bool = false) {
        // Save As can rescue a draft even if the original is no longer writable.
        let savedOriginal = savePendingChanges()
        guard copy ? store.hasReadableCopy : savedOriginal else { return }
        let isDefault = url == NoteStore.defaultURL
        do {
            let next: NoteStore
            let text: String
            if copy {
                text = editor.string
                next = try NoteStore.createCopy(at: url, text: text)
                dirty = false
            } else {
                next = NoteStore(url: url, requiresFile: !isDefault)
                text = try next.load()
            }
            store = next
            defaults.set(isDefault ? nil : url.path, forKey: "notePath")
            defaults.removeObject(forKey: "caret")
            updateTitle()
            display(text)
            showEditor()
        } catch {
            showError("Couldn't switch notes. " + error.localizedDescription)
        }
    }

    @objc private func exportNote() {
        guard attachedSheet == nil, store.hasReadableCopy else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Pendo.md"
        panel.beginSheetModal(for: self) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                if url.resolvingSymlinksInPath() == self.store.url.resolvingSymlinksInPath() {
                    guard self.editor.isEditable else { throw NoteStore.Failure.unreadable }
                    self.savePendingChanges()
                } else {
                    let export = NoteStore(url: url)
                    _ = try export.load()
                    try export.save(self.editor.string)
                }
            } catch {
                NSAlert(error: error).beginSheetModal(for: self)
            }
        }
    }
}
