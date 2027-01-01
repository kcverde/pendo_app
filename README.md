# Pendo for macOS

Pendo is a menu bar scratchpad for one local note. Press **Control–Option–P** from any app, type a thought, then press **Esc** to get back to work. Pendo saves automatically and remembers your cursor position.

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
| Quit while focused | **⌘Q** |

The title bar lets you switch between light and dark mode, copy the whole note, or export a Markdown file. The editor shows Markdown as plain text.

Closing the window leaves Pendo running. Use the pencil in the menu bar to reopen it or quit. If another app has claimed **⌃⌥P**, free the shortcut and relaunch Pendo.

## Where your note lives

Pendo saves a UTF-8 file at `~/Library/Application Support/Pendo/Note.md` after a 150 ms pause in typing and before hiding or quitting. There’s no automatic sync or version history.

Quit Pendo before editing the file elsewhere. If Pendo detects an external change, it keeps your draft open and leaves the file alone. Export your draft to a different file before quitting.

## Tests

Run `swift test` from the project directory in a logged-in macOS session. Quit Pendo first or the shortcut test may skip. The tests use temporary notes and isolated preferences.

## License

[MIT](LICENSE)
