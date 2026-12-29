# AeroSpaceIconz — spec & design

The source of truth for what the app does and why. Update it in the same change when a
decision changes.

A left-aligned menu bar overlay that shows, for each AeroSpace workspace, the
icons of the apps with windows on it. Click a workspace to switch to it.

Target: macOS 15 Sequoia, SIP on, no private APIs, stock AeroSpace (Homebrew,
verified against 0.23.0-Beta).

## Requirements

Hard requirements; everything below is how they're met.

1. Updates feel as instant as AeroSpace's own menu bar indicator when switching
   workspaces, opening/closing apps, or moving windows between workspaces.
2. Runs on macOS 15 Sequoia with SIP enabled. No private APIs, no SIP changes.
3. Works with stock AeroSpace (not a fork), installed via Homebrew.
4. Light on CPU and battery while idle.
5. Reserve the Apple menu and right-side status items. Double-tap Option
   to switch between the strip and the active app menus. Keep the panel out of the key window chain.
6. Each workspace is a pill holding the icons of the apps with windows on it; the
   focused workspace is highlighted; clicking a workspace switches to it.
7. The AeroSpace CLI sits behind one seam, so the workspace/app model and its logic
   are built test-first without AeroSpace running.

## Shape

- One nonactivating borderless panel per selected display. With shared Spaces,
  a secondary screen uses a standalone strip starting at the display
  origin, constrained by the camera housing if present. Native menu overlays
  still respect menu visibility. Recompute roles and frames on screen changes,
  using AppKit screen order for primary selection and global screen origins
  for placement. Panels share the image, subscription, and modifier sampler.
  The default is the primary display. Specific displays use UUIDs with a primary fallback.
  It covers the menu titles from x = 49 pt to the notch or center of the screen.
  A 4 pt inset and a shared scale keep drawing and hit testing aligned. The
  background uses an active NSVisualEffectView with menu material and behind-window
  blending. The overlay inherits system appearance independently of Settings.
  Show Iconz uses a black backing in full screen. Show App Menu yields the
  area to macOS. Double-tap can invert either choice until the transition ends.
  Watch currentSystemPresentationOptions for native full-screen changes. On
  a single display a native exit takes precedence over stale window geometry.
  Multiple displays and borderless video use per-display window bounds.
  Recheck on Space and display changes with a cancellable burst starting at
  16 ms, ending after a stable change or 900 ms. No idle window enumeration.
  Restore the menu material in the same redraw pass with animations disabled.
  The check uses on-screen bounds and layers 0 and -1, without capturing pixels.
- Sample modifier flags every 20 ms to catch short taps. Check aggregate input ages
  only on a candidate release. Check menu visibility immediately on a toggle,
  render or screen change, with a 250 ms fallback. Two standalone
  Option taps (each up to 300 ms, releases within 450 ms) toggle the panel.
  Other modifiers, key presses, clicks and scroll events cancel the sequence.
  No individual key codes or text are read. Reopening the app restores the strip.
- App: `AeroSpaceIconz.app`, bundle id `local.aerospace-iconz`, installed to `~/Applications`.
- App icon (seen in Launchpad, Finder, Spotlight, Login Items; never in the Dock): the
  focused pill "2" with three app tiles (orange, blue, purple), floating on a navy-to-plum
  gradient with a coral glow, no menu bar band. The pill uses v1's pill proportions
  (16 pt icons, 20 pt tall) at 9.5 px per pt on the 1024 grid, label at 1.45× v1's 11 pt;
  neighbouring pills would fall outside the squircle, so only the focused one shows. Chosen
  from a two-round prototype kept on branch `prototype/app-icon`.

## Data source & events

Everything goes through the public `aerospace` CLI.

- **Events:** one long-lived child process `aerospace subscribe --all` emitting JSON
  lines (`focus-changed`, `focused-workspace-changed`, `focused-monitor-changed`,
  `window-detected`, `binding-triggered`, `mode-changed`). Restarted if it exits, after
  1 / 2 / 5 / 10 s for consecutive failures; the first event after a restart resets the backoff.
- **State:** batch the two reads below into one fixed `aerospace eval` expression.
  Separate the JSON arrays with a standalone sentinel line. If window ID
  interpolation fails on an empty workspace, emit the bare sentinel in the
  same eval call. Keep every occupied workspace and show the focused empty
  workspace with its label and no app indicator. A CLI reporting
  unsupported syntax (exit 2) falls back to separate reads. A timeout never
  launches a second attempt.
  - `list-workspaces --all --json` reports names, focus and visibility.
  - `list-windows --all --json` requests explicit window IDs, bundle IDs, app
    names, process IDs and workspace names. No window titles are needed here.
  - Use mode event payloads and cache the result between mode changes. Read
    the current mode on startup and resynchronization, not on every follow-up.
  - A short focus-only burst needs one delayed snapshot. Workspace changes
    refresh immediately, even when accompanied by a focus event.
  - Redraw only when the derived model differs.
  - Re-reads never overlap: one requested while another is in flight runs once, afterwards.
  - Every CLI call is killed after 2 s (`cliTimeout`), so a stuck `aerospace` can't stall
    the bar; the killed call counts as a failed read.
- **Gap coverage** (AeroSpace has no window-closed / window-moved events):
  - NSWorkspace `didTerminateApplication`.
  - Burst re-check at +100 ms and +500 ms after topology changes, timed from the event itself
    (covers windows that are still listed when their event fires). A newer event restarts the burst.
  - Idle poll every 3 s. Stopped (no timer at all) while the displays sleep or the screen is
    locked (`com.apple.screenIsLocked` / `screenIsUnlocked` distributed notifications), and
    until both clear; resuming re-reads at once. Events still re-read while paused.
- **AeroSpace not running:** a single dimmed, outlined placeholder pill (`–`); keep retrying.
  `subscribe` sends the current state on connect, so a reconnect refreshes immediately.
  Any failed read (CLI missing, non-zero exit, timeout, unparseable output) shows the
  placeholder; the next good read clears it. A read cancelled mid-burst changes nothing.
- **Switching:** `aerospace workspace <name>`.
- **Focusing a window:** `aerospace focus --window-id <id>`. Which windows an app has on a
  workspace comes from the last good re-read, kept by the coordinator but not part of the
  drawn model (so windows coming and going don't redraw). The focused window is read only at
  click time: `aerospace list-windows --focused --json --format '%{window-id}'`.
- **Window menu:** read when it's asked for, never stored, two calls in parallel:
  `aerospace list-windows --workspace <name> --json --format '%{window-id} %{app-bundle-id} %{app-name} %{app-pid} %{workspace} %{window-title}'`
  (~25 ms; there is no `%{window-is-focused}`) and the focused-window read above. The menu
  opens once both are in, or after `windowMenuTimeout` (0.5 s, shorter than `cliTimeout` so
  a stuck `aerospace` can't hold it back long): windows not read by then make it unreadable;
  a focus not read by then, or failed, only leaves nothing checked. A late call keeps running
  until `cliTimeout` kills it, and its answer is dropped. From the click that asks for a menu
  until it closes, further menu clicks are ignored (`MenuGate`, held by the status item, since
  the menu pops up a run loop pass after the read), so repeated clicks open one menu. Costs
  nothing while idle.

## Settings and display

A SwiftUI settings view lives in a lazy AppKit panel, released on close.
Reopening Iconz or choosing Settings from the workspace menu opens it.
The sidebar filters by category and keywords. Preview uses the actual bar image.
SettingsStore holds one Preferences value. UI writes are coalesced for 220 ms.
A directory watcher reloads external saves, including atomic replacements.
Invalid TOML leaves the active settings intact. The schema accepts single-line
values and three keyed tables. See README for syntax and examples.

The coordinator caches its last snapshot and reduces it again for changes to
workspace visibility, app exclusions, ordering or deduplication. Timing and timeout
changes restart the subscription after a short delay. One modifier sampler drives
all attached panels. Login registration remains outside the TOML file.

By default show occupied workspaces and the focused workspace, one icon per app,
in stable arrival order. With deduplication off, icons select individual windows.
Labels and accents only affect rendering. Real IDs drive workspace and window actions.
The focused pill keeps its icon limit while other pills shrink towards one icon
when over the width budget. The panel scales the image and hit coordinates together.
Empty pills retain their label. A mode badge and overflow menus remain available.

Controls reset individually from Preferences(). Workspace overrides reset per
field or per row, independently of order. The selected preset changes the
focused fill, label and stroke. Nord defaults to #88C0D0, #2E3440 and #8FBCBB
with a 1 pt border. Inactive labels default to the system label color. The
other-display outline keeps its own width. Legacy saved strip colors are
removed on the next write and old default inactive labels become automatic.
Geometry and typography
defaults are in Preferences.swift and operational defaults in Config.swift.
Primary display, 49 pt offset, 600 pt content budget, 18 pt icons and 24 pt
pills are the initial values. Use the Appearance and Themes pages to change them.

## Workspace styles

Pill preserves the existing geometry. Underline and Minimal mark focus with
an accent line. Segmented joins neighboring slots. Compact reduces metrics
without overwriting preferences. Icon Only retains labels for empty spaces.
The rendered frames still define the click targets.

## Focus indicator

The batch separator carries the focused window ID from AeroSpace. No extra process
is needed. Mark one icon in the focused workspace, respecting deduplication. If it
would be in overflow, replace the last visible icon so the target stays clickable.
Omit the indicator when focus is unknown. The default is a short underline.

## Hover previews

An active tracking area schedules a single read after a 400 ms dwell, configurable
from 150 to 1500 ms. Moving within the same workspace keeps the deadline. Changing
targets cancels pending work. A 180 ms grace period bridges the strip and a
nonactivating list. Titles are held only while presenting the preview or menu.
Screen changes, panel dismissal, clicks and state changes clear the preview.
No screen capture, global pointer monitor or continuous title queries are used.

## Interaction

- Left-click pill → switch workspace. A click in the gap between pills goes to the nearer
  one; empty space outside the image ignores clicks. The mode badge and the placeholder do nothing.
- Left-click an icon (the icon plus half the icon gap on each side) → focus that app's
  oldest window (lowest id) on that workspace. If one of that app's windows there is
  already focused, focus its next one instead, wrapping around. If the focused window can't
  be read, it counts as not focused. If the app has no window there any more, or the focus
  fails, switch to the workspace instead. Label, padding and gaps still switch.
  Each click reads focus on its own, so a fast double-click advances one window, not two.
- Left-click `+N` (with half the icon gap on each side, like an icon) → that pill's window
  menu.
- Right-click or Ctrl-click → menu. On a pill (found the way a left-click finds it: gaps to
  the nearer pill, past either end to the end pill) the menu starts with that workspace's
  windows; on the mode badge or the placeholder it has only the global items:
  - A "Workspace <name>" section header, then one row per window on that workspace: the app
    icon (16 pt) and the window title, or the app name when the title is empty. Titles over
    60 characters are cut in the middle with "…"; duplicate titles stay as they are. Rows go
    in the pill's icon order, then window id; apps not on the pill yet (new since its last
    read) come after, by oldest window, where the pill would add them. The focused window is
    checked. Choosing a row focuses that window (`focus --window-id`); if it's gone or the
    focus fails, it switches to the workspace instead, as an icon click does.
  - No windows (only the focused workspace can be empty): a disabled "No windows" row.
    Windows not read: a disabled "Couldn't read windows" row.
  - Then a separator and the global items: Settings, Refresh, Launch at Login (`SMAppService.mainApp`),
    a separator, Quit.
  - Launch at Login is checked when enabled. When macOS needs the user to allow it, it shows
    mixed with "(Allow in System Settings…)" and opens Login Items. A failed toggle shows an alert.
  - Placement (`MenuOrigin`): the menu's top edge is flush with the bottom of the menu bar on
    the button's screen, taken from the screen (the lower of the status item window's bottom
    and the visible frame's top), never from the button: on notched Macs the 22 pt button
    sits centered in a 37 pt bar, and a menu reaching into the bar opens scrolled behind a
    scroll arrow, then jumps down on hover. Its left edge is the left edge of the pill the
    click found (badge and placeholder included); a window menu looks its workspace's pill up
    again when it opens, falling back to where the clicked pill was. Near the screen's right
    edge AppKit shifts it left to fit.

## Installation and compatibility

Version 1 settings accept unversioned files. Write schemaVersion on save and
reject unsupported versions before touching disk. The installer verifies the
staged signature, waits for the installed executable to exit, snapshots the
settings and keeps the old bundle on the same volume for rollback. Only
the installed path is eligible for termination. Retry transient launch failures.

## Engineering

- Swift package (Command Line Tools only, no Xcode) + `Makefile` that builds release,
  assembles the `.app` with `Info.plist` (`LSUIElement`) and `AppIcon.icns`, ad-hoc
  codesigns, and installs. `scripts/make-app-icon.swift` draws the icon with CoreGraphics at
  every iconset size; `make icon` regenerates the committed `Resources/AppIcon.icns`.
- Tests: Swift Testing (`import Testing`); XCTest isn't available with CLT.
  `IconzCoreTests` covers the core; `AeroSpaceIconzTests` covers app-target glue
  (e.g. subscription process tracking).
- Modules:
  - `IconzCore` (pure, no AppKit), built test-first:
    - `Snapshot`: what AeroSpace reports (`WorkspaceInfo`, `WindowInfo`, and `TitledWindow`
      for the window menu), plus the `WorkspaceName`, `WindowId` and `AppKey` (bundle id,
      else app name) types. The binding mode is read separately and travels in `BarState`.
    - `CLIParsing`: CLI arguments and JSON decoding; `LineSplitter` for the `subscribe` stream.
    - `WorkspaceReducer`: snapshot → workspace groups (filtering, dedupe, stable icon order).
    - `PillLayout`: groups or unavailable state → pills with every position (mode badge, `+N`,
      width-fit, hit-testing: a `Selection` (workspace or app icon) or `+N`'s window menu; and
      the workspace a right-click lands on, and its pill's left edge for the menu). The
      placeholder and the badge have no workspace: a left-click on them does nothing, a
      right-click opens only the global items.
    - `WindowMenu`: a workspace's titled windows → header, rows (order, label, truncation,
      focus) and the notice shown when there are none.
    - `RefreshCoordinator`: when to re-read (events, bursts, poll, pause reasons, reconnect
      backoff); publishes `BarState` on change; carries out selections (`select`: which
      window to focus, or which workspace); reads window menus (`windowMenu(for:)`) within
      `windowMenuTimeout`.
    - `MenuGate`: one status item menu at a time, from the click until it closes.
    - `MenuOrigin`: where the menu opens on screen, flush under the menu bar.
    - `AeroSpaceClient` and `MonotonicClock` seams, `Config`.
  - `AeroSpaceIconz` (executable, AppKit, thin glue): `CLIClient` (runs the CLI with a
    timeout), `Subscriptions` (live `subscribe` children), `IconCache`, `PillRenderer`,
    `StatusController` (status item, clicks, menu), `LaunchAtLogin` (menu item per
    `SMAppService` status), `AppDelegate` (wiring, sleep/lock/app-quit notifications,
    SIGTERM), `DebugRender`.
- Seam: `AeroSpaceClient` (`snapshot()`, `mode()`, `events()`, `focus(workspace:)`,
  `focusedWindowId()`, `focus(windowId:)`, `windows(on:)`). The real implementation runs the
  CLI; tests use a fake. Time goes through `MonotonicClock` (`SystemClock` in the app, a
  manually advanced fake in tests).
- Debug: `AeroSpaceIconz --render-png <dir> [--mode <name>]` reads the live AeroSpace, renders
  the current state in light and dark appearance to PNGs in `<dir>` (created if needed),
  prints their paths and exits; it says so when AeroSpace wasn't reachable. `--mode`
  overrides the binding mode, to see the badge without entering that mode. For checking
  the drawing without the menu bar. `AeroSpaceIconz --print-window-menu <workspace>` prints
  that workspace's window menu rows (checkmark, window id, label as shown) from the live
  AeroSpace and exits.
- Preferences produces a runtime Config snapshot. MenuStrip maps panel coordinates.

## AeroSpace integration

All displays with shared Spaces reserves the difference between the main
menu height (30 pt fallback) and the least top inset on a secondary screen.
The rule targets the main display by role rather than by physical position.
With separate Spaces, a single display, another target or a disabled bar,
restore the base gap. Do the same before normal termination. Avoid reloads
on transient presentation changes, focus events and repeated requests.

GapReservation serializes writes to the active user configuration. The marker
allows TopGap to reverse its own edit exactly after a restart. Refuse custom
rules, validate using reload-config --dry-run and roll back failed changes
unless another writer has intervened. The following observations are from upstream.

## Verified during the build (AeroSpace 0.21.3-Beta)

- Closing a window fires `focus-changed`, but the closed window is still listed at +0 ms
  and gone by +100 ms. The +100 ms burst re-check is what makes closes feel instant.
- `binding-triggered` for `move-node-to-workspace` fires after the move is applied.
  For `workspace N` it fires before `focus-changed` / `focused-workspace-changed`.
- `Process.waitUntilExit()` adds ~60 ms per CLI call (polls the run loop); the client
  waits on `terminationHandler` instead (~18 ms per call).
- `aerospace subscribe` children outlive a killed app until their next write, so the app
  terminates them explicitly on Quit and SIGTERM.
- A subscription's pipe EOF and its process exit arrive in either order. Ending the
  stream on whichever came first dropped trailing events and left the process tracked
  (17/20 test runs failed); the stream now ends only after both.

- `focus --window-id` on a window in another workspace switches to that workspace and
  focuses the window (exit 0). An id that no longer exists exits 2 and changes nothing.
- `list-windows --focused --json --format '%{window-id}'` → `[{"window-id": …}]`.
- Idle CPU over 5 minutes (CPU-time delta from `ps`, at the 3 s poll): v1 app 0.143 %;
  with `list-modes` on every poll 0.213 %, plus each `aerospace` child costs ~8 ms CPU
  (≈ 0.27 % at one per poll), which the app's own figure doesn't include; with the poll
  skipping it 0.150 %. AeroSpace's own CPU moved 2.4–3.1 % with user activity in every run,
  so it can't separate the builds.
- The status item button is 24 pt tall on a notched MacBook (window 37 pt, logged from the
  running app); an image taller than that is squeezed, so pills top out at 24 pt.

## Decided against

- Normalizing app icons to one visual size. Some icons fill more of their box than
  others (Obsidian is edge to edge; VS Code, Raycast, Ice are slightly small); the user
  chose to keep icons exactly as macOS provides them.

## Roadmap

Personal tool first: nothing that blocks a public release later, but no TOML config,
notarization or Homebrew cask until someone asks. The hard requirements stay hard; a
feature that breaks one is cut or redesigned.

Each feature: spec change here → test-first in `IconzCore` → `make test` → `--render-png`
→ `make install` and live with it for a day. On a short-lived branch, `/code-review`,
merged locally, then tagged.

1. **v1.1 Mode badge** (above). Rule: idle CPU over 5 minutes may not rise above v1 by
   more than ≈0.1 % average. Reading the mode on every poll broke it, so the poll skips it.
2. **v1.2 Click an icon to focus.** `focus --window-id` on that app's oldest window on
   that workspace; if that app is already focused there, cycle to its next window. The
   focused window is read at click time (`list-windows --focused`), not kept in the model.
   Label, padding and gaps still switch workspace. `+N` switches too until v1.3, where it
   opens the window menu.
3. **v1.3 Per-pill window menu** (above). Right-click a pill, or click its `+N`, for that
   workspace's windows; choose one to focus it. Titles and focus are read when the menu
   opens, never stored in the model, so idle CPU is unchanged.
4. **Deferred:** pinned/always-shown workspaces (if wanted); per-monitor grouping (when
   docking makes it hurt); hover tooltips; TOML config. Drag an icon onto a pill: probably never.
