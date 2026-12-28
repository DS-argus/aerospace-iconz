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

    @Test func blankSpaceIsInertForBothButtons() {
        let strip = MenuStrip(availableWidth: 600, imageWidth: 250)
        #expect(strip.hit(3) == nil)
        #expect(strip.hit(4) == 0)
        #expect(strip.hit(253) == 249)
        #expect(strip.hit(254) == nil)
        #expect(strip.hit(430) == nil)
    }
}
