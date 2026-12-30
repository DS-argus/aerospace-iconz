# AeroSpaceIconz · Left menu bar

A personal fork of [AeroSpaceIconz](https://github.com/ankondeadlarx/aerospace-iconz).
The workspace strip sits beside  on the primary display. It covers the active
app's menu titles and leaves the macOS status area on the right available.

**Tap Option (Alt) twice** to switch between workspaces and app menus.
Release the key twice within 450 ms. The selection stays until the next
double tap. Reopening the app restores the strip if enabled and opens Settings.
Clicking empty space has no effect.

The strip uses the macOS menu material and follows the system appearance.
The active workspace uses Nord colors by default. Keep the macOS menu bar visible for normal desktop use.

- **Updates instantly** when you switch workspaces, open or close apps, or move windows.
- **One pill per workspace with windows**, plus the one you're on even when it's empty. The
  focused workspace is filled; one visible on another monitor is outlined.
- **One icon per app**, in a stable order: up to 4 per pill, then `+N`. If the bar gets
  wider than 600 pt, other pills drop to fewer icons first.
- **Light when idle**: it listens to `aerospace subscribe` and polls only every 3 s as a
  safety net, and not at all while the screen is locked or asleep.
- **Stock AeroSpace, public APIs only**: it uses the `aerospace` CLI and works with SIP on.
  Automatic spacing for standalone strips can adjust the AeroSpace top gap.

## Requirements

- macOS 15 Sequoia or later
- [AeroSpace](https://github.com/nikitabobko/AeroSpace) installed with Homebrew
  (tested with 0.23.0-Beta). Older CLIs rejecting `eval` with exit 2 use separate
  list commands. Missing focus information disables only the focus indicator.
- Xcode Command Line Tools with Swift 6.4 (`xcode-select --install`); Xcode itself isn't needed

## Install

```bash
git clone https://github.com/DS-argus/aerospace-iconz.git
cd aerospace-iconz
make install
```

This builds a release, assembles `AeroSpaceIconz.app`, signs it ad hoc, installs it to
`~/Applications` and launches it. Run `make install` again after pulling changes.

Updates save config.toml to a private timestamped folder in
`~/Library/Application Support/AeroSpaceIconz/Backups/` when it exists.
The installer waits for the old app to exit, checks the new process and
restores the previous bundle on launch failure. Run `make test` to exercise
that path with a temporary home directory and stub launch commands.
Unversioned settings remain readable. Saving adds `schemaVersion = 1`.
Newer schemas are rejected so an older app cannot silently overwrite them.

To start it when you log in, right-click the item and choose **Launch at Login**.

AeroSpace has its own menu bar icon. If you want only this one, hide AeroSpace's
(for example, in Ice's "Always Hidden" section).

## Use

- **Hover** over a workspace for 400 ms to see its app names, window titles
  and focused window. Click a row to focus it. In Shortcuts → Window Preview,
  change the delay or disable previews when sharing your screen.

- **Click** a pill to switch to that workspace, or an app's icon to focus its window there
  (click again to cycle through that app's windows).
- **Right-click** (or Ctrl-click) a pill for a menu of that workspace's windows; choose one
  to focus it. Clicking a pill's `+N` opens the same menu. Below the windows are **Settings…**, **Refresh**,
  **Launch at Login** and **Quit**.
- While AeroSpace isn't running, the item shows a dimmed `–` and reconnects by itself
  once AeroSpace is back.

## Settings

Right-click a workspace and choose **Settings…**, or reopen the app from
Applications. With Iconz active, use **⌘,** for Settings, **⌘F** for search,
and **⌘[** or **⌘]** to move through previously visited pages.

| Page | Controls |
| --- | --- |
| General | Login, initial visibility, bar visibility, mode badge and connection status |
| Appearance | Active app indicator, live preview, icon size, spacing, opacity, workspace shape and typography |
| Themes | Nord, System, Catppuccin, Tokyo Night, Monochrome and custom colors |
| Workspaces | Drag by the handle to reorder. Set a display name, accent, icon limit and visibility per workspace. Hide app icons by name or bundle identifier. |
| Shortcuts | Double-tap modifier, timing and icon click behavior |
| Displays | Primary, all or a specific screen, left offset and preferred content width |
| Advanced | Diagnostics, file location, import, export, reset, refresh interval and CLI timeout |

While Settings is open, use Command-Tab or the Dock to return to it. Closing it
returns Iconz to menu-bar-only mode. Reopening the app also resyncs the panels.

**Advanced → Diagnostics** shows the CLI and server versions, snapshot connection,
subscription, last successful snapshot time and latency, display top insets,
panel visibility, alignment and full-screen detection, and the
last automatic spacing result. Reopen Advanced to refresh versions. Copy Diagnostics
copies only this report, excluding window titles, names, paths and raw errors.

Except for automatic spacing, these settings only change Iconz. Workspace names and key bindings
remain intact. Login registration is managed by macOS.

### Secondary displays

Choose **Displays → Show workspace bar on → All displays**. With shared Spaces,
Iconz draws a separate strip on secondary screens. Its height follows the main
menu bar (30 pt fallback). Both screens share one AeroSpace subscription.

**Reserve space in AeroSpace** is enabled by default. On shared Spaces with
All displays selected, Iconz finds the active AeroSpace configuration and
adjusts a top-level numeric `gaps.outer.top` assignment. For example, with
5 pt padding and a 30 pt bar it produces the following rule.

```toml
gaps.outer.top = [{ monitor.main = 5 }, 35] # Iconz top-gap base=5 reserve=30
```

The marker lets Iconz restore the original value after switching back to
Primary, disabling the strip or automatic spacing, disconnecting secondary
screens, or quitting normally. With separate Spaces the system reserves
the menu area. Temporary menu toggles do not retile your windows.

The first backup is in
`~/Library/Application Support/AeroSpaceIconz/Backups/AeroSpace-before-gap.toml`.
Iconz checks the configuration before reloading it. The change is visible
in Git while active. A reload also applies any other pending AeroSpace edits.
Custom arrays, manually changed markers and unsupported TOML layouts are
left untouched. Check Displays for a warning if spacing cannot be applied.
Failed changes are retried on the next sync. Normal quit retries an unconfirmed restore.
Floating windows are outside AeroSpace's tiling gap rules.

### Layout and full screen

Select Pill, Underline, Minimal, Segmented, Icon Only or Compact in Appearance.
Adjust the active app marker independently. In **Displays → Full Screen Behavior**, choose one of two modes.

- **Show Iconz** (default) keeps workspaces visible when macOS shows the menu bar.
  Iconz keeps the system menu material in full screen instead of forcing black.
  This overlay approximates the native bar and does not
  read its pixels or change the Mac’s wallpaper or transparency preferences.
- **Show App Menu** leaves the native menu area clear. If macOS hides the menu
  bar in full screen, move the pointer to the top edge to reveal it.

Double-tap the configured modifier to switch temporarily. The normal desktop
choice is remembered independently on a single display. Existing TOML files
use the same `hideInFullScreen` key (`false` for Iconz, `true` for app menus).
Geometry detection can also match a borderless window covering a display.

### Restore an individual setting

Click the circular arrow next to a control to restore its factory value. It is
disabled at the default. The preset arrow restores the three Nord colors and
keeps your border width. In Workspaces, the arrow restores just that row.
Right-click a row to reset one override. Restore order is separate. The macOS
login item is independent of preference resets.

### Menu bar colors

The background uses AppKit menu material in a separate panel. macOS chooses
its appearance, so it can differ slightly from the adjacent native menu bar.
Use Themes to adjust the active fill, text and border. Set border width to 0
for no outline. Inactive labels use the system label color by default.
The legacy `background` setting is ignored and removed on the next save.

### Editing the file

Settings are saved automatically in `~/.config/aerospace-iconz/config.toml`
(or `$XDG_CONFIG_HOME/aerospace-iconz/config.toml`). For example, a partial file can look like this.

```toml
iconSize = 18
showEmpty = false
toggleKey = "Option"
doubleTapMS = 450
order = ["1", "2", "B"]
excludedApps = ["com.apple.finder"]

[labels]
"1" = "Dev"

[accents]
"1" = "#A3BE8C"

[iconLimits]
"1" = 6
```

Use one assignment per line, decimal numbers, booleans, quoted strings,
single-line arrays of strings and the three tables above. The supported
keys and ranges are in [PreferencesFile.swift](Sources/IconzCore/PreferencesFile.swift).
Colors use `#RRGGBB`. Choosing a preset writes the focused fill, label and border colors. When editing
by hand, change the color values themselves and set `theme = "Custom"`.

External saves reload automatically. An invalid file shows a warning in
Settings and the running app keeps its last valid values. Fix the file
and save again. A concurrent edit on disk takes priority over unsaved UI
changes. Use Advanced → Export to save a portable copy.

## Develop

Run `python3 scripts/bench-snapshot.py` with AeroSpace running to compare
20 alternating read-only samples of the old and new CLI snapshot paths.
This measures process and query time only, excluding UI rendering.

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
