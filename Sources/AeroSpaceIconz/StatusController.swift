import AppKit
import IconzCore
import ServiceManagement

/// Owns the workspace panel: renders state, maps clicks to workspaces and app icons, shows the menu
/// (with the clicked pill's windows on top).
@MainActor
final class StatusController: NSObject {
    private var config: Config
    private let icons = IconCache()
    private var renderer: PillRenderer
    private let panels = PanelManager()
    var panelSnapshots: [Int: PanelSnapshot] { panels.snapshots }
    private weak var menuPanel: WorkspacePanel?
    var onSettings: (() -> Void)?
    var onPreview: ((NSImage, Bool) -> Void)?
    private var state: BarState = .unavailable
    /// What's currently drawn; used to map clicks to what they act on.
    private var layout: PillLayout
    private var iconRetry: Task<Void, Never>?
    private var iconRetriesLeft = 0
    private var menuGate = MenuGate()
    private let dwell = HoverDelay()
    private let departure = HoverDelay()
    private var hovered: WorkspaceName?
    private weak var hoverSource: WorkspacePanel?
    private var preview: HoverList?

    var onSelect: ((Selection) -> Void)?
    var onRefresh: (() -> Void)?
    var readWindowMenu: ((WorkspaceName) async -> WindowMenu)?
    /// A window menu row was chosen: focus that window, on that workspace.
    var onChooseWindow: ((WindowId, WorkspaceName) -> Void)?

    init(config: Config) {
        self.config = config
        renderer = PillRenderer(config: config, icons: icons)
        layout = renderer.layout(for: .unavailable)
        super.init()

        panels.apply(config.preferences)
        panels.onHide = { [weak self] in self?.dismissPreview() }
        panels.onHover = { [weak self] panel, x in self?.hover(panel, x: x) }
        panels.onClick = { [weak self] panel, x, secondary in
            self?.dismissPreview()
            self?.menuPanel = panel
            self?.clicked(x, secondary: secondary)
        }
        render(.unavailable)
    }

    func apply(_ prefs: Preferences) {
        dismissPreview()
        config = prefs.config
        renderer = PillRenderer(config: config, icons: icons)
        panels.apply(prefs)
        render(state)
    }

    func render(_ newState: BarState) {
        if state != newState { dismissPreview() }
        state = newState
        iconRetriesLeft = config.iconRetryLimit
        redraw()
    }

    private func redraw() {
        layout = renderer.layout(for: state)
        let rendered = renderer.image(for: layout)
        panels.render(rendered.image)
        onPreview?(rendered.image, state != .unavailable)

        // A launching app can have a window before its icon; draw again once it may have one.
        iconRetry?.cancel()
        guard rendered.isMissingIcons, iconRetriesLeft > 0 else { return }
        iconRetriesLeft -= 1
        iconRetry = Task { [weak self, delay = config.iconRetryDelay] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.redraw() }
        }
    }

    private func dismissPreview() {
        hovered = nil
        hoverSource = nil
        dwell.cancel()
        departure.cancel()
        preview?.dismiss()
        preview = nil
    }

    private func leavePreview() {
        // Allow crossing from the strip to its list without losing the click target.
        departure.schedule(delay: .milliseconds(180)) { [weak self] in
            self?.dismissPreview()
        }
    }

    private func hover(_ panel: WorkspacePanel, x: Double?) {
        guard config.preferences.hoverTitles, !menuGate.isMenuUp, let readWindowMenu else { return }
        guard let x, let workspace = layout.workspace(atX: x) else {
            guard hoverSource === panel else { return }
            if preview == nil { dismissPreview() } else { leavePreview() }
            return
        }
        departure.cancel()
        if hovered == workspace && panel === hoverSource { return }
        dismissPreview()
        hovered = workspace
        hoverSource = panel
        dwell.schedule(delay: .milliseconds(config.preferences.hoverDelayMS)) { [weak self, weak panel] in
            let menu = await readWindowMenu(workspace)
            guard !Task.isCancelled, let self, let panel, panel.isVisible, let screen = panel.screen,
                  self.hovered == workspace, !self.menuGate.isMenuUp,
                  let left = self.layout.pillLeft(of: workspace, buttonWidth: self.layout.totalWidth) else { return }
            let frame = HoverList.frame(x: panel.frame.minX + panel.stripView.strip.panelX(left),
                                        top: min(screen.visibleFrame.maxY, panel.frame.minY),
                                        rows: menu.rows.count, screen: screen.frame)
            let list = HoverList()
            self.preview = list
            list.present(menu, icons: self.icons, frame: frame) { [weak self] id in
                self?.dismissPreview()
                self?.onChooseWindow?(id, workspace)
            } inside: { [weak self, weak list] inside in
                guard let self, self.preview === list, list != nil else { return }
                if inside { self.departure.cancel() } else { self.leavePreview() }
            }
        }
    }

    private func clicked(_ x: CGFloat, secondary: Bool) {
        let width = layout.totalWidth
        let pillLeft = layout.pillLeft(atButtonX: x, buttonWidth: width) ?? 0
        if secondary {
            openMenu(for: layout.workspace(atButtonX: x, buttonWidth: width), pillLeft: pillLeft)
            return
        }
        switch layout.target(atButtonX: x, buttonWidth: width) {
        case .windowMenu(let workspace)?: openMenu(for: workspace, pillLeft: pillLeft)
        case .select(let selection)?: onSelect?(selection)
        case nil: break
        }
    }

    /// Shows the menu, with `workspace`'s windows on top (read first) when there is one, under
    /// the clicked pill (`pillLeft`, in button points). Ignored while another menu is opening or open.
    private func openMenu(for workspace: WorkspaceName?, pillLeft: Double) {
        guard menuGate.requestMenu() else { return }
        guard let workspace, let readWindowMenu else {
            showMenu(windows: nil, pillLeft: pillLeft)
            menuGate.menuClosed()
            return
        }
        Task { [weak self] in
            let windows = await readWindowMenu(workspace)
            // Opened from the run loop rather than inside this task: the menu's tracking loop
            // runs until it closes, and refreshes on the main actor must keep running meanwhile.
            RunLoop.main.perform(inModes: [.default]) {
                MainActor.assumeIsolated {
                    self?.showMenu(windows: windows, pillLeft: pillLeft)
                    self?.menuGate.menuClosed()
                }
            }
        }
    }

    /// Returns once the menu has closed. A window menu opens under its workspace's pill as
    /// drawn now (the read may have taken a refresh), else under the pill that was clicked.
    private func showMenu(windows: WindowMenu?, pillLeft clickedPillLeft: Double) {
        guard let panel = menuPanel, let screen = panel.screen else { return }
        let menu = NSMenu()
        if let windows {
            addItems(for: windows, to: menu)
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Refresh", action: #selector(refresh), keyEquivalent: "").target = self
        let launchAtLogin = LaunchAtLoginItem(status: SMAppService.mainApp.status)
        let login = menu.addItem(withTitle: launchAtLogin.title, action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = launchAtLogin.state
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit AeroSpaceIconz", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let pillLeft = windows.flatMap { layout.pillLeft(of: $0.workspace, buttonWidth: layout.totalWidth) }
            ?? clickedPillLeft
        let origin = MenuOrigin(buttonMinX: panel.frame.minX, pillLeft: panel.stripView.strip.panelX(pillLeft),
                                barBottom: panel.frame.minY, visibleTop: screen.visibleFrame.maxY)
        menu.popUp(positioning: nil, at: NSPoint(x: origin.x, y: origin.y), in: nil)
    }

    /// The workspace header, then one row per window (or a disabled row saying why there are none).
    private func addItems(for windows: WindowMenu, to menu: NSMenu) {
        menu.addItem(.sectionHeader(title: windows.title))
        if let notice = windows.notice { menu.addItem(withTitle: notice, action: nil, keyEquivalent: "") }
        for row in windows.rows {
            let item = menu.addItem(withTitle: row.label, action: #selector(chooseWindow(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ChosenWindow(id: row.windowId, workspace: windows.workspace)
            item.image = menuIcon(for: row.app)
            item.state = row.isFocused ? .on : .off
        }
    }

    private struct ChosenWindow {
        var id: WindowId
        var workspace: WorkspaceName
    }

    private func menuIcon(for app: AppRef) -> NSImage {
        let icon = (icons.icon(for: app) ?? icons.fallback).copy() as! NSImage
        icon.size = NSSize(width: config.windowMenuIconSize, height: config.windowMenuIconSize)
        return icon
    }

    @objc private func chooseWindow(_ item: NSMenuItem) {
        guard let window = item.representedObject as? ChosenWindow else { return }
        onChooseWindow?(window.id, window.workspace)
    }

    func restoreWorkspaces() { panels.restoreWorkspaces() }
    @objc private func settings() { onSettings?() }
    @objc private func refresh() { onRefresh?() }

    @objc private func toggleLaunchAtLogin() {
        do {
            switch LaunchAtLoginItem(status: SMAppService.mainApp.status).action {
            case .register: try SMAppService.mainApp.register()
            case .unregister: try SMAppService.mainApp.unregister()
            case .openSystemSettings: SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            // An accessory app isn't active, so the alert would open behind other windows.
            NSApp.activate()
            let alert = NSAlert(error: error)
            alert.messageText = "Couldn't change Launch at Login"
            alert.runModal()
        }
    }
}
