# TimeWarp

A lightweight macOS menu-bar world clock. Add the countries and cities you care
about, see their current times at a glance, and scrub a time slider to find the
overlap across zones — handy for scheduling across regions.

TimeWarp runs as a menu-bar accessory (`LSUIElement`), so it stays out of the
Dock and lives next to the clock in the status bar.

## Features

- Menu-bar panel listing your chosen places with live local times.
- Country/city search backed by the IANA time-zone database.
- Flexible time parsing — `15:30`, `3:30 pm`, `3pm`, `1530`, `noon`, `midnight`, and more.
- Automatically tracks day changes, system time-zone changes, and wake-from-sleep.

## Download

Grab the latest `TimeWarp.dmg` from the
[Releases](https://github.com/harishkr-git/timewarp/releases) page, open it, and
drag **TimeWarp** into Applications.

> The app is ad-hoc signed (not notarized), so on first launch Gatekeeper will
> warn you. Right-click the app → **Open**, then confirm.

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
| `Sources/Views.swift` | Panel UI and the time slider. |
| `Sources/WorldData.swift` | Country / zone model loaded from `zone.tab`. |
| `Sources/TimeLogic.swift` | Time parsing and conversion math. |
| `Sources/DockIcon.swift` | Icon rendering. |
| `Resources/Info.plist` | Bundle metadata. |
| `Tests/main.swift` | Unit tests for the time and world-data logic. |

## License

No license is specified yet; all rights reserved by the author unless stated otherwise.
