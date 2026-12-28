import AppKit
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
}
