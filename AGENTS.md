# Repository Guidelines

## Project structure

This repository configures Quickshell for the Niri compositor. Start with `shell.qml` to see which surfaces appear on each monitor and which IPC calls control them.

- `bar/Bar.qml` assembles the status bar. Place widgets in `bar/modules/` and shared state or system integrations in `bar/services/`.
- `launcher/` contains the launcher UI and search logic. Fuzzy matching lives in `Fuzzy.js` and expression evaluation in `Math.js`.
- `notifications/` contains toast and notification-center components. `wallpaper/` holds the picker, and `osd/` displays volume and brightness changes.
- `assets/` holds SVG icons. See `README.md` for the tray icon converter setup.

## Local development

Run these commands from the repository root in a Niri session. Quickshell loads the QML directly.

- `qs -p .` launches this checkout.
- `qs ipc -p . show` lists the running shell’s IPC targets and functions.
- `qs ipc -p . call launcher toggle` opens or closes the launcher on the focused output.
- `qs log -p . -f` follows runtime logs while you exercise a change.

## Coding style and module registration

Use four-space indentation. Name QML components in PascalCase and IDs, properties, and functions in lowerCamelCase. Register exported types in the owning module’s `qmldir`. For example, `bar/qmldir` exports `services/Niri.qml` as a singleton. Reuse colors, spacing, and animation durations from `bar/Theme.qml`. Follow the surrounding formatting conventions.

## Testing

Validate changes interactively. The repository has no automated test suite or coverage threshold. For launcher changes, try an app search and a math expression. For blurred popups, reopen the panel and change its content height. Check that the blur still reaches every edge. [Popup blur implementation notes](docs/popup-blur.md)

## Commits and pull requests

Use a short imperative subject that names the affected feature, as in “Pause toast auto-hide while the notification is hovered.” In a pull request, describe the behavior change and how you tested it. Link a related issue when available and include a screenshot or recording for visible changes.
