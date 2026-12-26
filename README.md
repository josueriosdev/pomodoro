<p align="center">
  <img src="assets/icon.png" width="128" alt="Pomodoro icon">
</p>

<h1 align="center">Pomodoro</h1>

<p align="center">A simple focus timer that lives in your Mac menu bar.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/SwiftUI-F05138?logo=swift&logoColor=white" alt="SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <img src="assets/timer.png" width="300" alt="Timer tab">
  &nbsp;&nbsp;
  <img src="assets/settings.png" width="300" alt="Settings tab">
</p>

## Features

- Countdown in the menu bar, with a progress ring and round counter in the panel
- Templates you can edit, such as 50/10, 25/5 or 90/20
- Optional labels for each session, like "Algorithms"
- Daily goal, 7-day chart and streak
- Sounds, notifications and a global start/pause shortcut (⌃⌥P)
- History export to CSV, plus full data export and import
- No accounts, no network, no tracking

## Install

You need macOS 14 or later and the Xcode Command Line Tools:

```sh
xcode-select --install
```

Then build and install:

```sh
git clone https://github.com/josueriosdev/pomodoro.git
cd pomodoro
./build.sh
```

This puts `Pomodoro.app` in `~/Applications` and starts it. Look for 🍅 in the menu bar.

## Use

- Click 🍅 to open the panel.
- Press ⌃⌥P anywhere to start or pause.
- Right-click 🍅, or press ⌘Q in the panel, to quit.

## Data

Your templates, settings and history are saved as JSON in `~/Library/Application Support/Pomodoro/`. If a file gets corrupted, the app sets it aside and starts with defaults. Exports go to `~/Downloads`.

## Tests

```sh
./build.sh test
```

## Uninstall

If you turned on Launch at login, turn it off in Settings. Then quit the app and run:

```sh
rm -rf ~/Applications/Pomodoro.app
rm -rf ~/Library/Application\ Support/Pomodoro   # optional: deletes your data
```

## License

[MIT](LICENSE)
