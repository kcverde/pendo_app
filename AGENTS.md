# Pendo for macOS

- Swift 6, AppKit and Swift Package Manager. The app targets macOS 13+. Keep the native panel usable without a Dock icon, Accessibility permission or a network connection.
- Keep shortcut registration in HotKey, UI and dismissal in EditorPanel, and UTF-8 file handling in NoteStore. Save pending edits before hiding or quitting. Never overwrite an unreadable note.
- Run `swift test` from the project root in a logged-in macOS session. Use temporary files and isolated preferences for tests. Never modify the user's real note for testing.
- Run `./Scripts/build.sh` for the locally signed app. Quit any earlier build before `open dist/Pendo.app` so the shortcut is free. Check focus, shortcut toggle, Esc, close and reopen after panel changes. See [README](README.md) for usage.
