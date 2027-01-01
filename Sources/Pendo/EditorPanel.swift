import AppKit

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

final class EditorPanel: NSPanel, NSTextViewDelegate, NSWindowDelegate {
    private let store: NoteStore
    private let defaults: UserDefaults
    private let editor = NoteTextView()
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
        title = "Pendo"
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
        restore()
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
        editor.font = .monospacedSystemFont(ofSize: 16, weight: .regular)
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
        for (image, label, action) in [
            ("circle.lefthalf.filled", "Toggle light and dark mode", #selector(toggleTheme)),
            ("doc.on.doc", "Copy entire note", #selector(copyNote)),
            ("square.and.arrow.down", "Export Markdown…", #selector(exportNote))
        ] {
            let button = NSButton(image: NSImage(systemSymbolName: image, accessibilityDescription: label)!,
                                  target: self, action: action)
            button.isBordered = false
            button.toolTip = label
            button.widthAnchor.constraint(equalToConstant: 26).isActive = true
            controls.addArrangedSubview(button)
        }
        controls.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 10)
        controls.frame.size = NSSize(width: 96, height: 28)
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .right
        accessory.view = controls
        addTitlebarAccessoryViewController(accessory)
    }

    private func restore() {
        do {
            editor.string = try store.load()
            let length = editor.string.utf16.count
            let offset = defaults.object(forKey: "caret") as? Int ?? length
            editor.setSelectedRange(NSRange(location: min(max(offset, 0), length), length: 0))
        } catch {
            editor.isEditable = false
            showError("Can't open the note. The file was left untouched. " + error.localizedDescription)
        }
    }

    func showEditor() {
        makeKeyAndOrderFront(nil)
        if attachedSheet == nil {
            makeFirstResponder(editor)
            editor.scrollRangeToVisible(editor.selectedRange())
        }
    }

    func toggle() {
        if isKeyWindow && isVisible {
            dismissEditor()
        } else {
            showEditor()
        }
    }

    private func dismissEditor() {
        guard attachedSheet == nil, savePendingChanges() else { return }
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
                (event.keyCode == HotKey.keyCode && modifiers == [.control, .option]) {
                if !event.isARepeat { dismissEditor() }
                return
            }
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock)
        if flags == .command, let key = event.charactersIgnoringModifiers?.lowercased() {
            switch key {
            case "w": dismissEditor()
            case "s": savePendingChanges()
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
        if flags == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "z" {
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
        if editor.isEditable { defaults.set(editor.selectedRange().location, forKey: "caret") }
        guard dirty else { return true }
        do {
            try store.save(editor.string)
            dirty = false
            warning.isHidden = true
            return true
        } catch {
            showError("Not saved. " + error.localizedDescription + " Retry with ⌘S or export a copy.")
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

    @objc private func copyNote() {
        guard !editor.string.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(editor.string, forType: .string)
    }

    @objc private func exportNote() {
        guard editor.isEditable else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Pendo.md"
        panel.beginSheetModal(for: self) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                if url.standardizedFileURL == self.store.url.standardizedFileURL {
                    self.savePendingChanges()
                } else {
                    try self.editor.string.write(to: url, atomically: true, encoding: .utf8)
                }
            } catch {
                NSAlert(error: error).beginSheetModal(for: self)
            }
        }
    }
}
