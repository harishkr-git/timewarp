# TimeWarp

> ### 🚫 No ads. No bloatware. Just your time.
>
> - **No ads**, pop-ups or upsells.
> - **No bloatware:** about 1.4 MB, built only on Apple's own frameworks, with nothing extra bundled.
> - **No tracking and no account:** the app contains no networking code, so your data stays on your Mac.

A lightweight macOS menu-bar calendar and world clock. Browse the month, add the
countries you care about, and type a time in any of them to see what it is
everywhere else — handy for scheduling across regions.

TimeWarp runs as a menu-bar accessory (`LSUIElement`), so it stays out of the
Dock and lives next to the clock in the status bar.

## Features

- Month calendar with ISO 8601 week numbers.
- Day, evening and night cues for each time zone.
- Live clock with rolling, colour-shifting seconds.
- Menu-bar icon showing the date inside a 24-hour ring that lights up as the day passes.
- Menu-bar panel listing your chosen places with live local times.
- Country/city search backed by the IANA time-zone database.
- Flexible time parsing — `15:30`, `3:30 pm`, `3pm`, `1530`, `noon`, `midnight`, and more.
- Automatically tracks day changes, system time-zone changes, and wake-from-sleep.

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
