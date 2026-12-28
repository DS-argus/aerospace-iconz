# AeroSpaceIconz · Left menu bar

A personal fork of [AeroSpaceIconz](https://github.com/ankondeadlarx/aerospace-iconz).
The workspace strip sits beside  on the primary display. It covers the active
app's menu titles and leaves the macOS status area on the right available.

**Tap Option (Alt) twice** to switch between workspaces and app menus.
Release the key twice within 450 ms. The selection stays until the next
double tap. Opening AeroSpaceIconz again restores the workspaces.
Clicking empty space has no effect.

The strip uses a nonactivating Nord panel and displays the icons of the apps
in each workspace. Keep the macOS menu bar visible for normal desktop use.

- **Updates instantly** when you switch workspaces, open or close apps, or move windows.
- **One pill per workspace with windows**, plus the one you're on even when it's empty. The
  focused workspace is filled; one visible on another monitor is outlined.
- **One icon per app**, in a stable order: up to 4 per pill, then `+N`. If the bar gets
  wider than 500 pt, other pills drop to fewer icons first.
- **Light when idle**: it listens to `aerospace subscribe` and polls only every 3 s as a
  safety net, and not at all while the screen is locked or asleep.
- **Stock AeroSpace, public APIs only**: it uses just the `aerospace` CLI, needs no changes
  to `aerospace.toml`, and works with SIP on.

## Requirements

- macOS 15 Sequoia or later
- [AeroSpace](https://github.com/nikitabobko/AeroSpace) installed with Homebrew
  (tested with 0.21.3-Beta)
- Xcode Command Line Tools with Swift 6 (`xcode-select --install`); Xcode itself isn't needed

## Install

```bash
git clone https://github.com/DS-argus/aerospace-iconz.git
cd aerospace-iconz
make install
```

This builds a release, assembles `AeroSpaceIconz.app`, signs it ad hoc, installs it to
`~/Applications` and launches it. Run `make install` again after pulling changes.

To start it when you log in, right-click the item and choose **Launch at Login**.

AeroSpace has its own menu bar icon. If you want only this one, hide AeroSpace's
(for example, in Ice's "Always Hidden" section).

## Use

- **Click** a pill to switch to that workspace, or an app's icon to focus its window there
  (click again to cycle through that app's windows).
- **Right-click** (or Ctrl-click) a pill for a menu of that workspace's windows; choose one
  to focus it. Clicking a pill's `+N` opens the same menu. Below the windows are **Refresh**,
  **Launch at Login** and **Quit**.
- While AeroSpace isn't running, the item shows a dimmed `–` and reconnects by itself
  once AeroSpace is back.

## Configure

Adjust pill metrics in [`Sources/IconzCore/Config.swift`](Sources/IconzCore/Config.swift):
sizes, icon cap, maximum width, timings and colors. See [MenuStrip.swift](Sources/IconzCore/MenuStrip.swift) for placement and [WorkspacePanel.swift](Sources/AeroSpaceIconz/WorkspacePanel.swift) for the panel and [OptionToggle.swift](Sources/IconzCore/OptionToggle.swift) for the gesture. Edit it, then run `make install`.

## Uninstall

```bash
make uninstall
```

If you turned on Launch at Login, turn it off from the menu first, or remove it from
System Settings › General › Login Items.

## Develop

```bash
make test
swift build && .build/debug/AeroSpaceIconz --render-png /tmp/iconz
```

`--render-png` draws the current bar in light and dark mode to PNGs, so you can check the
drawing without looking at the menu bar.

- [DESIGN.md](DESIGN.md) is the spec: what the app does, how, and why.
- [AGENTS.md](AGENTS.md) is the working guide (test-first loop, where code goes, traps).

All the logic lives in `IconzCore`, which has no AppKit dependency. It's tested with
Swift Testing against fakes of the AeroSpace CLI and the clock.

## License

[MIT](LICENSE)
