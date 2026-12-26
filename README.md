# Pomodoro

A small study timer that lives in the Mac menu bar. It shows `🍅 49:59` while you focus and `☕️` on breaks. Click it for three tabs: Timer, History, Settings.

Everything is editable in the app: templates, sounds, goal, shortcut, menu bar style, icons.

## Build and install

Needs macOS 14+ and the Xcode command line tools (no Xcode project).

```sh
./build.sh        # compile, bundle, sign ad-hoc, install to ~/Applications, relaunch
./build.sh test   # run the unit tests
```

## Layout

```
Sources/
  PomodoroApp.swift     menu bar entry point
  Model/                templates, settings, sessions, timer engine, stats, CSV
  Store/                JSON storage, app state, sound/notifications/hotkey/login item
  Views/                panel, timer, history, settings
Tests/main.swift        timer, stats and storage tests
Resources/Info.plist    LSUIElement app, no Dock icon
```

## Data

Stored as readable JSON in `~/Library/Application Support/Pomodoro/`:

- `templates.json`, `settings.json`, `history.json`

If a file can't be read, it is renamed to `*.corrupt-<date>.json` and the app starts with defaults, so nothing is lost. Imports and settings resets save a `*.backup-<date>.json` copy first. CSV and full-data exports go to `~/Downloads`.

The timer runs from an end time, so it stays right through sleep. When you wake the Mac it catches up on any phases that ended while it slept.

## Remove

```sh
pkill -x Pomodoro; rm -rf ~/Applications/Pomodoro.app          # the app
rm -rf ~/Library/Application\ Support/Pomodoro                 # its data
```
