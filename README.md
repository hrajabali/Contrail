<p align="center">
  <img src="Assets/AppIcon.png" width="160" alt="Contrail app icon">
</p>

<h1 align="center">Contrail</h1>

<p align="center"><em>Leave a contrail wherever your cursor flies.</em></p>

<p align="center">
  A lightweight macOS menu-bar app that adds a lazy, Windows-style mouse trail:
  fading ghost cursors that follow the pointer and catch up when it stops.
</p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-blue">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5-orange">
  <img alt="MIT License" src="https://img.shields.io/badge/license-MIT-green">
</p>

---

## Why

Windows has had a "pointer trails" setting for decades. macOS never has. Contrail adds
one back: it makes the cursor easier to follow on large or multiple displays, during
presentations and screen recordings, or just for fun.

## Features

- **Lazy trail:** up to 50 ghost cursors that lag behind the pointer and fade out smoothly.
- **Menu-bar only:** no Dock icon and no windows. Everything is in one small menu.
- **Every display:** works on built-in, Thunderbolt/HDMI and **DisplayLink** monitors,
  across all Spaces and over full-screen apps.
- **Hot-plug aware:** handles monitors being connected or disconnected, sleep/wake and Space changes.
- **Launch at Login:** uses the system's built-in login-item support.
- **No permissions needed:** no Accessibility or Screen Recording access, and no network access.
- **Tiny and efficient:** a single Swift file, which redraws only the area around the cursor and
  does nothing while the mouse is still.

## Install

Contrail is built from source. You need macOS 13 Ventura or later and the Xcode Command Line
Tools (`xcode-select --install`). Full Xcode is not needed.

```sh
git clone https://github.com/<your-username>/contrail.git
cd contrail
./build.sh --install
```

`--install` copies `Contrail.app` to `/Applications` and launches it. Without the flag, the
app is built in `build/Contrail.app`.

> The build is ad-hoc signed for your own Mac. If you share a prebuilt copy, macOS
> Gatekeeper will warn the recipient unless it is signed with a Developer ID and notarized.

## Using Contrail

Click the cursor icon in the menu bar:

| Menu item | What it does |
|---|---|
| **Contrail: Cruising / Grounded** | Shows whether the trail is currently on |
| **Contrails On** | Turns the trail on or off |
| **Flight Length** | Short Haul (12) · Medium Haul (24) · Long Haul (36) · Ultra Long Haul (50) ghost cursors |
| **Vapor Density** | Light (65%) · Normal (85%) · Dense (100%) opacity of the newest ghost |
| **Launch at Login** | Starts Contrail when you log in (install to `/Applications` first) |
| **About Contrail** | Credits and license |
| **Quit Contrail** | Quits the app |

Settings are remembered between launches.

## How it works

Contrail places one transparent, click-through window on each display, just below the
system cursor layer. Sixty times a second it reads the pointer position, keeps the most
recent positions, and draws a copy of the arrow cursor at each one, fading from oldest
to newest. When the mouse stops, the newest positions all land under the real cursor,
so the trail "catches up" and disappears.

**DisplayLink notes:** DisplayLink monitors are virtual displays whose image is captured
by macOS and sent over USB. Contrail's windows explicitly allow capture, so the trail
reaches those screens too. DisplayLink screens often appear a moment after being connected
or after wake, so Contrail rebuilds its overlays again shortly after any display change.

## Known limitations

- The ghosts always use the standard arrow, even when the real cursor is an I-beam,
  a hand or a resize cursor.
- Apps that hide the system cursor (some games or video players) may still show the trail.

## Project layout

```
Sources/main.swift        The entire app: trail engine, overlays and menu
Info.plist                App bundle metadata (menu-bar-only via LSUIElement)
build.sh                  Compiles, generates the icon set, signs and optionally installs
scripts/make-icon.swift   Draws the app icon with Core Graphics
Assets/AppIcon.png        Rendered 1024×1024 master icon
```

To redesign the icon, edit `scripts/make-icon.swift`, then run:

```sh
swift scripts/make-icon.swift Assets/AppIcon.png && ./build.sh
```

The app icon is original artwork. The menu-bar icon uses Apple's SF Symbols
(`cursorarrow.motionlines`), which Apple permits in app interfaces but not in app icons or logos.

## License

Contrail is released under the [MIT License](LICENSE).

## Credits

Created by **Hussein Rajabali**.
