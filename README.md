# Pendo for macOS

Pendo is a menu bar scratchpad for one local note. Press **Control–Option–P** (the default shortcut) from any app, type a thought, then press **Esc** to get back to work. Pendo saves automatically and remembers your cursor position.

The app runs offline, stays out of the Dock, and requires no Accessibility permission.

## Build and run

You'll need macOS 13 or later and Xcode with Swift 6. Quit any running copy of Pendo first so the new build can register the shortcut.

```sh
git clone https://github.com/kcverde/pendo_app.git
cd pendo_app
./Scripts/build.sh
open dist/Pendo.app
```

The script builds and signs the app locally. To keep it, quit Pendo and drag `dist/Pendo.app` into Applications.

## Using Pendo

| Action | Shortcut |
| --- | --- |
| Show or focus the note | **⌃⌥P** |
| Hide the focused note | **Esc**, **⌘W**, or **⌃⌥P** |
| Save immediately | **⌘S** |
| Increase or decrease the font size | **⌘+** or **⌘−** |
| Reset the font to 16 pt | **⌘0** |
| Quit while focused | **⌘Q** |

The panel starts pinned. Click the **pin** to hide it automatically when you switch away. Hiding clears the selection and leaves the cursor at its end, so typing when you return won’t replace selected text.

The title bar also lets you switch appearance, copy the whole note (a checkmark confirms the copy), or export Markdown without changing where you edit. The editor shows Markdown as plain text.

Closing the window leaves Pendo running. Use the menu bar pencil to reopen it, quit, or choose **Change Shortcut…**. Press a letter or number with at least two of Control, Option and Command. Shift is optional. Pendo remembers your shortcut, pin and font size.

## Where your note lives

Pendo starts with `~/Library/Application Support/Pendo/Note.md`. It saves after a 150 ms pause in typing and before hiding or quitting.

Use the pencil menu to change files. Pendo remembers the active file between launches.

- **Open Note…** edits an existing UTF-8 text or Markdown file in place.
- **Save Note As…** creates a new copy and switches to it. Choose a folder and an unused filename. Pendo adds `.md` if you leave off the extension.
- **Use Default Note** returns to the original scratchpad.
- **Show in Finder** reveals the active file after its first save.

Pendo reloads external edits when the panel regains focus and there’s no unsaved draft. If the original moves or becomes unreadable, **Save Note As…** can rescue the text still on screen. Saving through a symbolic link updates the target and preserves the link.

Pendo checks for changes before saving and coordinates writes with other apps that use macOS file coordination. Avoid editing the same file simultaneously in other apps. If Pendo reports a conflict, use **Save Note As…** to keep both versions. Pendo has no built-in sync or version history.

## Tests

Run `swift test` from the project directory in a logged-in macOS session. Quit Pendo first or the shortcut test may skip. The tests use temporary notes and isolated preferences.

## License

[MIT](LICENSE)
