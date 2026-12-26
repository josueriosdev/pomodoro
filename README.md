# Pomodoro

Pomodoro is a focus and break timer for the Mac menu bar.

- Edit timer templates, choose which phases start automatically, and pick a countdown style and icons.
- Start or pause with a global shortcut (⌃⌥P by default). Choose a sound and enable notifications.
- Label sessions and track a daily goal, a seven-day chart, and a streak.
- Filter history by label, export CSV, or export and import all data as JSON.

## Install

Requires macOS 14 or later and the Xcode Command Line Tools. Install the tools with `xcode-select --install`.

```sh
git clone https://github.com/josueriosdev/pomodoro.git
cd pomodoro
./build.sh
```

The script builds for your Mac, signs the app locally, and launches it from `~/Applications/Pomodoro.app`. Look in the menu bar. Launch at login is off by default.

Run the tests with `./build.sh test`.

## Data

Settings, templates, and history live in `~/Library/Application Support/Pomodoro/` as JSON. Pomodoro moves corrupt files aside and loads defaults. It backs up your files before importing data or resetting settings. Exports go to `~/Downloads`.

The timer catches up after sleep. Focus sessions under a minute are omitted from history.

## Uninstall

Turn off launch at login in Settings, click Quit (or press ⌘Q) in the panel, and move `~/Applications/Pomodoro.app` to the Trash. To delete your data too, remove `~/Library/Application Support/Pomodoro/`.
