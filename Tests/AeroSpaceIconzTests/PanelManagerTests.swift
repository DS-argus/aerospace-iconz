import AppKit
import IconzCore
import Testing
@testable import AeroSpaceIconz

@MainActor
@Suite struct PanelManagerTests {
    @Test func gestureUsesConfiguredModifier() {
        #expect(PanelManager.modifier(for: "Option") == .option)
        #expect(PanelManager.modifier(for: "Shift") == .shift)
        #expect(PanelManager.modifier(for: "Command") == .command)
        #expect(PanelManager.modifier(for: "Control") == .control)
    }

    @Test func stripViewFitsTallArtworkToShortMenuBar() {
        let view = StripView(frame: NSRect(x: 0, y: 0, width: 600, height: 20))
        view.availableWidth = 649
        view.image = NSImage(size: NSSize(width: 320, height: 40))
        #expect(view.strip.scale == 0.5)
        #expect(view.strip.hit(84) == 160)
        #expect(view.strip.hit(164) == nil)
    }

    @Test func panelUsesMenuMaterialAndRepairsUnexpectedMovement() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        let panel = WorkspacePanel()
        defer { panel.close() }
        panel.place(on: screen, preferences: Preferences(), fullScreen: true)
        #expect(panel.backgroundColor == .clear)
        let surface = try #require(panel.contentView?.subviews.first as? NSVisualEffectView)
        #expect(!surface.isHidden)
        #expect(surface.material == .menu)
        panel.place(on: screen, preferences: Preferences(), fullScreen: false)
        let expected = panel.frame
        panel.setFrameOrigin(NSPoint(x: expected.minX + 80, y: expected.minY - 64))
        #expect(panel.restoreFrameIfNeeded())
        #expect(panel.frame == expected)
        #expect(!panel.restoreFrameIfNeeded())
    }

    @Test func staleFullScreenRechecksOnlyWhileNeeded() {
        var check = FullScreenRecheck()
        let probes = [(0.0, false), (1, true), (5, true), (5.25, true), (12, false), (13, true)]
            .map { check.due(at: $0.0, hasFullscreen: $0.1) }
        #expect(probes == [false, false, true, false, false, false])
    }

    @Test func secondaryReturnsAfterMissedFullScreenExit() throws {
        _ = NSApplication.shared
        guard !NSScreen.screensHaveSeparateSpaces, NSScreen.screens.count > 1 else { return }
        let number = try #require(NSScreen.screens[1].deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
        @MainActor final class Probe { var measured: Set<CGDirectDisplayID> = [] }
        let probe = Probe()
        probe.measured = [number.uint32Value]
        let manager = PanelManager(probe: { probe.measured })
        var prefs = Preferences()
        prefs.display = "all"
        prefs.hideInFullScreen = true
        manager.apply(prefs)
        defer {
            prefs.enabled = false
            manager.apply(prefs)
        }
        manager.render(NSImage(size: NSSize(width: 40, height: 20)))
        #expect(manager.snapshots[1]?.visible == false)
        probe.measured = []
        manager.recheckDisplays(at: 0)
        manager.recheckDisplays(at: 4)
        #expect(manager.snapshots[1]?.visible == true)
        #expect(manager.snapshots[1]?.fullScreen == false)
    }
}
