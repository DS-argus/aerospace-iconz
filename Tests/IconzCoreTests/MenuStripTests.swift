import Testing
import IconzCore

@Suite struct MenuStripTests {
    @Test func appleMenuAndNotchAreReserved() {
        let strip = MenuStrip(availableWidth: 620, imageWidth: 360)
        #expect(strip.origin == 49)
        #expect(strip.width == 571)
        #expect(strip.scale == 1)
        #expect(strip.imageX(109) == 105)
    }

    @Test func narrowDisplayKeepsClickTargetsAligned() {
        let strip = MenuStrip(availableWidth: 257, imageWidth: 400)
        #expect(strip.scale == 0.5)
        #expect(strip.imageX(104) == 200)
        #expect(strip.panelX(200) == 104)
    }

    @Test func releasingKeyRestoresStrip() {
        #expect(MenuStrip.shouldShow(fn: false, alternate: false, paused: false))
        #expect(!MenuStrip.shouldShow(fn: true, alternate: false, paused: false))
        #expect(!MenuStrip.shouldShow(fn: false, alternate: true, paused: false))
        #expect(!MenuStrip.shouldShow(fn: false, alternate: false, paused: true))
    }
}
