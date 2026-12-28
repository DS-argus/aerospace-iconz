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
    private var settle: Task<Void, Never>?
    private var initial = true
    private var toggle = OptionToggle()
    private var modifier: NSEvent.ModifierFlags = .option
    private var visibilityDeadline = 0.0
    private var timer: Timer?

    override init() {
        super.init()
        fullscreenDisplays = FullScreenProbe.displays()
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screenChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    func apply(_ prefs: Preferences) {
        let reset = initial || prefs.enabled != preferences.enabled || prefs.toggleKey != preferences.toggleKey ||
            prefs.doubleTapMS != preferences.doubleTapMS
        preferences = prefs
        if reset {
            modifier = Self.modifier(for: prefs.toggleKey)
            toggle = OptionToggle(doubleTapMS: prefs.doubleTapMS, startupHidden: initial && prefs.startupHidden)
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
        updateVisibility()
    }

    @objc private func screenChanged() {
        onHide?()
        fullscreenDisplays = FullScreenProbe.displays()
        reposition()
        // Space changes can precede the video window reaching its final bounds.
        settle?.cancel()
        settle = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
            self?.fullscreenDisplays = FullScreenProbe.displays()
            self?.reposition()
        }
    }

    private func reposition() {
        let screens = NSScreen.screens
        let ids = screens.map(\.iconzDisplayID)
        let selected = MenuStrip.displayIndices(for: preferences.display, in: ids)
        // A display without a menu bar may have a regular app window at its top edge.
        let targets = selected.map { screens[$0] }.filter { screen in
            preferences.enabled && screen.frame.maxY > screen.visibleFrame.maxY
        }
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
        for (screen, panel) in zip(targets, panels) {
            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            let full = id.map(fullscreenDisplays.contains) ?? false
            panel.place(on: screen, preferences: preferences, fullScreen: full)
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
        if prior != toggle.showWorkspaces || now >= visibilityDeadline {
            visibilityDeadline = now + 0.25
            updateVisibility()
        }
    }

    private func updateVisibility() {
        let show = preferences.enabled && toggle.showWorkspaces &&
            (image?.size.width ?? 0) > 1 && NSMenu.menuBarVisible()
        for panel in panels {
            let visible = show && !(preferences.hideInFullScreen && panel.fullScreen)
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

    func place(on screen: NSScreen, preferences: Preferences, fullScreen: Bool) {
        if self.fullScreen != fullScreen {
            self.fullScreen = fullScreen
            surface.isHidden = fullScreen
            backgroundColor = fullScreen ? .black : .clear
            appearance = fullScreen ? NSAppearance(named: .darkAqua) : nil
        }
        let height = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness,
                         screen.frame.maxY - screen.visibleFrame.maxY)
        stripView.availableWidth = screen.auxiliaryTopLeftArea?.width ?? (screen.frame.width / 2)
        stripView.offset = CGFloat(preferences.offset)
        let strip = stripView.strip
        setFrame(NSRect(x: screen.frame.minX + strip.origin, y: screen.frame.maxY - height,
                        width: strip.width, height: height), display: true)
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
