<p align="center"><img src="docs/icon.png" width="128" alt="TimeWarp app icon"></p>

<h1 align="center">TimeWarp</h1>

<p align="center"><b>A menu-bar calendar and world clock for macOS, with a neon streak.</b></p>

> ### 🚫 No ads. No bloatware. Just your time.
>
> - **No ads**, pop-ups or upsells.
> - **No bloatware:** about 1.4 MB, built only on Apple's own frameworks, with nothing extra bundled.
> - **No tracking and no account:** the app contains no networking code, so your data stays on your Mac.

<p align="center"><img src="docs/screenshot.png" width="760" alt="The TimeWarp popup in dark and light mode, showing the calendar with week numbers, the live clock and three time zones"></p>

Browse the month, add the countries you care about, and type a time in any of
them to see what it is everywhere else. TimeWarp lives in your menu bar and stays
out of the Dock.

## ✨ Highlights

### 🌈 A menu-bar icon that tells the time

Today's date sits inside a ring of 24 ticks, one for each hour. The ring lights up
as the day passes, and the white tick marks the current hour.

<p align="center"><img src="docs/living-ring.png" width="600" alt="The menu-bar icon at midnight, 8 AM, 3 PM and 11 PM, with more of the ring lit each time"></p>

### 🎨 Seconds in full colour

The clock's seconds roll like an odometer and shift from cyan to pink over each
minute, while a neon line fills up underneath. Your time zone sits just above it.

### 🌗 Day or night at a glance

A sun, sunrise, sunset or moon marks every time zone, with a warm tint by day and
indigo at night, so you know when it's a bad moment to call.

### ⌨️ Type a time, see it everywhere

Click a time and type `3:30 pm`, `15:30`, `9a` or `noon`. Every other time zone
updates to match.

### 📅 A calendar with week numbers

ISO 8601 week numbers, a soft highlight on the current week, and scrolling to move
between months.

### 🌓 Made for dark and light mode

Colours are tuned separately for each, so everything stays easy to read.

**Also included**

- Search by country or city, with up to 10 time zones.
- Drag to reorder your time zones.
- Choose the first day of the week.
- Export and import your settings.
- Optionally open at login.

## Download

Grab the latest `TimeWarp.dmg` from the
[Releases](https://github.com/harishkr-git/timewarp/releases) page, open it, and
drag **TimeWarp** into Applications.

> The app is ad-hoc signed (not notarized), so macOS blocks it on first launch.
> Try to open it once, then go to **System Settings → Privacy & Security** and
> click **Open Anyway**. On macOS 14 or earlier you can instead right-click the
> app and choose **Open**.

## Requirements

- macOS 13.0 or later (Apple Silicon — built for `arm64`).
- Xcode command-line tools (`swiftc`, `iconutil`, `codesign`).

## Build

```sh
./build.sh            # run unit tests, then build build/TimeWarp.app
./build.sh --install  # also copy to /Applications (or ~/Applications) and launch
```

The build script compiles the sources, runs the unit tests, bundles the IANA
`zone.tab` country → time-zone table, renders the app icon, and ad-hoc signs the
result.

## Project layout

| Path | Purpose |
| --- | --- |
| `Sources/main.swift` | App delegate, status item, lifecycle. |
| `Sources/PanelController.swift` | The pop-up panel and its controller. |
| `Sources/Views.swift` | Calendar grid, time zone rows and country picker. |
| `Sources/WorldData.swift` | Country / zone model loaded from `zone.tab`. |
| `Sources/TimeLogic.swift` | Time parsing and conversion math. |
| `Sources/DockIcon.swift` | Icon rendering. |
| `Resources/Info.plist` | Bundle metadata. |
| `Tests/main.swift` | Unit tests for the time and world-data logic. |

## License

No license is specified yet; all rights reserved by the author unless stated otherwise.
