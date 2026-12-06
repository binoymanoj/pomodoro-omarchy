# pomodoro-omarchy

Pomodoro timer plugin for the Omarchy shell (Quickshell/QML): a bar widget, popup panel, fullscreen screensaver, and a bash CLI. Plugin id: `pomodoro-omarchy`. No build step, no tests, no package manager.

## Layout
- `manifest.json` — plugin metadata, bar-widget settings schema and defaults. New settings go in both `defaults` and `schema`, and must be wired up in `BarWidget.qml` `applySettings()`.
- `BarWidget.qml` — main logic: timer state machine (start/pause/resume/skip/stop, phase transitions), bar UI, popup card, notifications, alert sound, state persistence, and both IPC handlers.
- `PomodoroFullscreen.qml` — fullscreen ambient countdown overlay (instantiated from `BarWidget.qml`).
- `PomodoroModel.js` — shared helpers: time formatting, preset templates, duration parsing. Its `defaultSettings()` lacks `fullscreenOnBreak`; keep it in sync with the manifest if it's used.
- `bin/omarchy-pomodoro` — bash CLI; forwards commands to the shell over IPC and reads state for `status`.
- `README.md` — user docs, including the Trigger-menu JSONC snippet and CLI reference. Update it when commands, hotkeys, or settings change.

## Architecture notes
- **IPC**: `BarWidget.qml` registers two `IpcHandler`s, `pomodoro-omarchy` (current) and `pomodoro` (legacy backward compat). Keep their method sets identical. The CLI's `send_ipc` calls `omarchy-shell pomodoro-omarchy <method>` and falls back to `pomodoro`.
- **Adding a CLI command**: add the `case` branch and `usage()` line in `bin/omarchy-pomodoro`, the `omarchy:args`/`examples` header comments, an IPC method in both handlers, and the README.
- **State**: `$XDG_RUNTIME_DIR/omarchy-pomodoro/state.json` (`phase`, `running`, `paused`, `targetEnd` in ms, `remainingSeconds`, `cycleCount`). Written by QML (`saveState`), read directly by the CLI `status`/`is-active`. Changing its schema affects both.
- Phases: `idle`, `work`, `break`. Durations are minutes in IPC args (passed as strings).

## Testing / running
There are no automated tests. Verify manually in a live Omarchy session:
```bash
ln -sfn "$PWD" ~/.config/omarchy/plugins/pomodoro-omarchy
ln -sf "$PWD/bin/omarchy-pomodoro" ~/.local/bin/omarchy-pomodoro
omarchy-shell shell rescanPlugins      # reload after QML edits
omarchy-pomodoro start 1 1 && omarchy-pomodoro status
bash -n bin/omarchy-pomodoro           # syntax check; shellcheck if available
```
The `omarchy-make-plugin` skill covers `omarchy agent look plugin` for visual checks.

## Conventions
- Bash: `set -euo pipefail`, 2-space indent. QML: 2-space indent, theme-aware colors (focus = theme accent, break = `#98c379`).
- Conventional Commits; commit only when asked.
- Don't commit `preview.png`/`screenshots/` changes unless intended (they are README assets).
