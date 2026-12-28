import AppKit
import IconzCore

/// A nonactivating overlay. The Apple menu and the system status items remain native.
@MainActor
final class WorkspacePanel: NSPanel {
    let stripView = StripView()
    private var toggle = OptionToggle()
    private var lastInput = inputCount()

    // Aggregate counts reject shortcuts and clicks without inspecting individual events.
    private static func inputCount() -> UInt32 {
        [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
            .reduce(0) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) }
    }
    private var timer: Timer?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        hasShadow = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        level = .statusBar
        backgroundColor = NSColor(srgbRed: 46/255, green: 52/255, blue: 64/255, alpha: 1)
        appearance = NSAppearance(named: .darkAqua)
        contentView = stripView
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        reposition()

        // Sample only aggregate modifier state. No key logger, event tap or Accessibility prompt.
        let poll = Timer(timeInterval: 0.02, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated { self.sampleModifiers() }
        }
        poll.tolerance = 0.004
        RunLoop.main.add(poll, forMode: .common)
        timer = poll
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    @objc func reposition() {
        guard let screen = NSScreen.screens.first else { return }
        let safe = screen.auxiliaryTopLeftArea
        let height = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness,
                         screen.frame.maxY - screen.visibleFrame.maxY)
        let width = safe?.width ?? (screen.frame.width / 2)
        stripView.availableWidth = width
        let strip = stripView.strip
        setFrame(NSRect(x: screen.frame.minX + strip.origin, y: screen.frame.maxY - height,
                        width: strip.width, height: height), display: true)
        updateVisibility()
    }

    func restoreWorkspaces() {
        toggle = OptionToggle()
        updateVisibility()
    }

    private func sampleModifiers() {
        let flags = NSEvent.modifierFlags
        let count = Self.inputCount()
        let chord = !flags.intersection([.command, .shift, .control, .function]).isEmpty
        toggle.sample(option: flags.contains(.option), interrupted: chord || count != lastInput,
                      at: ProcessInfo.processInfo.systemUptime)
        lastInput = count
        updateVisibility()
    }

    private func updateVisibility() {
        let show = toggle.showWorkspaces && NSMenu.menuBarVisible()
        guard show != isVisible else { return }
        if show { orderFrontRegardless() } else { orderOut(nil) }
    }
}

@MainActor
final class StripView: NSView {
    var image: NSImage? { didSet { needsDisplay = true } }
    var availableWidth: CGFloat = 0
    var onClick: ((CGFloat, Bool) -> Void)?
    var strip: MenuStrip { MenuStrip(availableWidth: availableWidth, imageWidth: Double(image?.size.width ?? 0)) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let image else { return }
        let scale = strip.scale
        let height = min(bounds.height, image.size.height * scale)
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
