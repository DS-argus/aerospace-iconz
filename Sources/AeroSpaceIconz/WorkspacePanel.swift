import AppKit
import IconzCore

extension NSScreen {
    /// Unlike CGDirectDisplayID, the UUID can be saved across reconnects.
    var iconzDisplayID: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

/// All screens share the rendered image, input sampling and menu reveal state.
@MainActor
final class PanelManager: NSObject {
    var onHover: ((WorkspacePanel, Double?) -> Void)?
    var onHide: (() -> Void)?
    var onClick: ((WorkspacePanel, CGFloat, Bool) -> Void)?
    private var preferences = Preferences()
    private var panels: [WorkspacePanel] = []
    private var image: NSImage?
    private var fullscreenDisplays: Set<CGDirectDisplayID> = []
    private var transition = FullScreenTransition(presenting: false)
    private var presentationObservation: NSKeyValueObservation?
    private var settle: Task<Void, Never>?
    private var recheck = FullScreenRecheck()
    private var normalVisible = true
    private var fullScreenMenu = FullScreenMenu()
    private var initial = true
    private var toggle = OptionToggle()
    private var modifier: NSEvent.ModifierFlags = .option
    private var visibilityDeadline = 0.0
    private var timer: Timer?

    private let probe: @MainActor () -> Set<CGDirectDisplayID>

    init(probe: @escaping @MainActor () -> Set<CGDirectDisplayID> = FullScreenProbe.displays) {
        self.probe = probe
        super.init()
        fullscreenDisplays = resolveDisplays()
        presentationObservation = NSApp.observe(\.currentSystemPresentationOptions, options: [.old, .new]) { [weak self] _, change in
            guard change.oldValue?.contains(.fullScreen) != change.newValue?.contains(.fullScreen) else { return }
            Task { @MainActor [weak self] in self?.screenChanged() }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(screenChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didUnhideNotification, object: nil)
    }

    func apply(_ prefs: Preferences) {
        let reset = initial || prefs.enabled != preferences.enabled || prefs.toggleKey != preferences.toggleKey ||
            prefs.doubleTapMS != preferences.doubleTapMS
        if reset || prefs.hideInFullScreen != preferences.hideInFullScreen { fullScreenMenu.reset() }
        preferences = prefs
        if reset {
            modifier = Self.modifier(for: prefs.toggleKey)
            toggle = OptionToggle(doubleTapMS: prefs.doubleTapMS, startupHidden: initial && prefs.startupHidden)
            normalVisible = toggle.showWorkspaces
            initial = false
        }
        reposition()
    }

    static func modifier(for key: String) -> NSEvent.ModifierFlags {
        switch key {
        case "Control": .control
        case "Shift": .shift
        case "Command": .command
        default: .option
        }
    }

    func render(_ image: NSImage) {
        self.image = image
        for panel in panels { panel.stripView.image = image }
        updateVisibility()
    }

    func restoreWorkspaces() {
        toggle = OptionToggle(doubleTapMS: preferences.doubleTapMS)
        normalVisible = true
        fullScreenMenu.reset()
        screenChanged()
    }

    private func resolveDisplays() -> Set<CGDirectDisplayID> {
        let ids = NSScreen.screens.compactMap {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        }
        return transition.resolve(measured: probe(), screens: ids,
                                  presenting: NSApp.currentSystemPresentationOptions.contains(.fullScreen))
    }

    @objc private func screenChanged() {
        settle?.cancel()
        onHide?()
        let previous = fullscreenDisplays
        fullscreenDisplays = resolveDisplays()
        if previous != fullscreenDisplays { fullScreenMenu.reset() }
        reposition()
        let start = ContinuousClock.now
        settle = Task { [weak self] in
            var stable = 0
            // Absolute offsets, not accumulated sleeps. No idle window-list polling.
            for ms in [16, 40, 80, 140, 220, 340, 480, 650, 900] {
                do { try await Task.sleep(until: start + .milliseconds(ms), clock: .continuous) }
                catch { return }
                guard !Task.isCancelled, let self else { return }
                let detected = self.resolveDisplays()
                if detected != self.fullscreenDisplays {
                    self.fullscreenDisplays = detected
                    self.fullScreenMenu.reset()
                    self.reposition()
                    stable = 0
                } else {
                    stable += 1
                }
                if detected != previous && stable >= 2 && ms >= 140 { break }
            }
            self?.transition.finish()
            self?.reposition()
        }
    }

    var snapshots: [Int: PanelSnapshot] {
        let indices = MenuStrip.displayIndices(for: preferences.display, in: NSScreen.screens.map(\.iconzDisplayID))
        return Dictionary(uniqueKeysWithValues: zip(indices, panels.map(\.snapshot)))
    }

    private func reposition() {
        let screens = NSScreen.screens
        let ids = screens.map(\.iconzDisplayID)
        let selected = MenuStrip.displayIndices(for: preferences.display, in: ids)
        let targets = preferences.enabled ? selected : []
        while panels.count > targets.count { panels.removeLast().close() }
        while panels.count < targets.count {
            let panel = WorkspacePanel()
            panel.stripView.onClick = { [weak self, weak panel] x, secondary in
                guard let panel else { return }
                self?.onClick?(panel, x, secondary)
            }
            panel.stripView.onHover = { [weak self, weak panel] x in
                guard let panel else { return }
                self?.onHover?(panel, x)
            }
            panel.stripView.image = image
            panels.append(panel)
        }
        for (index, panel) in zip(targets, panels) {
            let screen = screens[index]
            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            let full = id.map(fullscreenDisplays.contains) ?? false
            panel.place(on: screen, preferences: preferences, fullScreen: full, primary: index == 0)
        }
        if panels.isEmpty {
            timer?.invalidate()
            timer = nil
        } else if timer == nil {
            startSampling()
        }
        updateVisibility()
    }

    // Sample only aggregate modifier state and input timing, never key codes or text.
    private func startSampling() {
        let poll = Timer(timeInterval: 0.02, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated { self.sampleModifiers() }
        }
        poll.tolerance = 0.004
        RunLoop.main.add(poll, forMode: .common)
        timer = poll
    }

    private func sampleModifiers() {
        let flags = NSEvent.modifierFlags
        let other: NSEvent.ModifierFlags = [.command, .shift, .control, .option, .function]
        let chord = !flags.intersection(other.subtracting(modifier)).isEmpty
        let now = ProcessInfo.processInfo.systemUptime
        let prior = toggle.showWorkspaces
        toggle.tick(pressed: flags.contains(modifier), chord: chord, at: now) {
            [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
                .reduce(Double.infinity) {
                    min($0, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $1))
                }
        }
        if prior != toggle.showWorkspaces {
            if panels.contains(where: \.fullScreen) { fullScreenMenu.toggle() }
            if panels.contains(where: { !$0.fullScreen }) { normalVisible.toggle() }
        }
        if prior != toggle.showWorkspaces || now >= visibilityDeadline {
            visibilityDeadline = now + 0.25
            recheckDisplays(at: now)
            updateVisibility()
        }
    }

    func recheckDisplays(at now: Double) {
        guard recheck.due(at: now, hasFullscreen: !fullscreenDisplays.isEmpty) else { return }
        let detected = resolveDisplays()
        guard detected != fullscreenDisplays else { return }
        fullscreenDisplays = detected
        fullScreenMenu.reset()
        reposition()
    }

    private func updateVisibility() {
        let show = preferences.enabled && (image?.size.width ?? 0) > 1
        let menuVisible = NSMenu.menuBarVisible()
        for panel in panels {
            let selected = panel.fullScreen
                ? fullScreenMenu.showsIconz(hideByDefault: preferences.hideInFullScreen) : normalVisible
            let visible = show && selected && panel.placement?.canShow(menuVisible: menuVisible) == true
            if visible { panel.restoreFrameIfNeeded() }
            guard panel.isVisible != visible else { continue }
            if visible { panel.orderFrontRegardless() } else { onHide?(); panel.orderOut(nil) }
        }
    }
}

@MainActor
final class WorkspacePanel: NSPanel {
    let stripView = StripView()
    private let surface = NSVisualEffectView()
    private(set) var fullScreen = false
    private(set) var placement: DisplayPlacement?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        hasShadow = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        let root = NSView()
        surface.material = .menu
        surface.blendingMode = .behindWindow
        surface.state = .active
        contentView = root
        surface.frame = root.bounds
        surface.autoresizingMask = [.width, .height]
        root.addSubview(surface)
        stripView.frame = root.bounds
        stripView.autoresizingMask = [.width, .height]
        root.addSubview(stripView)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    private var targetFrame: NSRect?

    var snapshot: PanelSnapshot {
        PanelSnapshot(visible: isVisible, fullScreen: fullScreen,
                      standalone: placement?.standalone == true, aligned: frame == targetFrame)
    }

    @discardableResult
    func restoreFrameIfNeeded() -> Bool {
        guard let targetFrame, frame != targetFrame else { return false }
        setFrame(targetFrame, display: true)
        return true
    }
    func place(on screen: NSScreen, preferences: Preferences, fullScreen: Bool, primary: Bool = true) {
        self.fullScreen = fullScreen
        let primaryHeight = NSScreen.screens.first.map { $0.frame.maxY - $0.visibleFrame.maxY } ?? 0
        let layout = DisplayPlacement(
            primary: primary, separateSpaces: NSScreen.screensHaveSeparateSpaces,
            reserved: screen.frame.maxY - screen.visibleFrame.maxY, displayWidth: screen.frame.width,
            notchLeftWidth: screen.auxiliaryTopLeftArea.map { Double($0.width) },
            offset: Double(preferences.offset), primaryHeight: primaryHeight
        )
        placement = layout
        let height = max(1, layout.height)
        stripView.availableWidth = layout.availableWidth
        stripView.offset = layout.offset
        let strip = stripView.strip
        targetFrame = NSRect(x: screen.frame.minX + strip.origin, y: screen.frame.maxY - height,
                             width: strip.width, height: height)
        restoreFrameIfNeeded()
        stripView.needsDisplay = true
    }
}

@MainActor
final class StripView: NSView {
    var image: NSImage? { didSet { needsDisplay = true } }
    var availableWidth: CGFloat = 0
    var offset: CGFloat = 49
    var onHover: ((Double?) -> Void)?
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited, .mouseMoved],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { onHover?(nil) }
    override func mouseMoved(with event: NSEvent) {
        onHover?(strip.hit(convert(event.locationInWindow, from: nil).x))
    }

    var onClick: ((CGFloat, Bool) -> Void)?
    var strip: MenuStrip {
        let size = image?.size ?? .zero
        return MenuStrip(availableWidth: availableWidth, imageWidth: size.width, offset: offset,
                         availableHeight: bounds.height, imageHeight: size.height)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image else { return }
        let scale = strip.scale
        let height = image.size.height * scale
        image.draw(in: NSRect(x: strip.panelX(0), y: (bounds.height - height) / 2,
                              width: image.size.width * scale, height: height))
    }

    override func mouseUp(with event: NSEvent) { handle(event) }
    override func rightMouseUp(with event: NSEvent) { handle(event) }

    private func handle(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point), let x = strip.hit(point.x) else { return }
        onClick?(x, event.type == .rightMouseUp || event.modifierFlags.contains(.control))
    }
}
