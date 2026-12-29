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

@Suite struct DisplayStripTests {
    @Test func chosenDisplayAndReconnectFallback() {
        let screens = ["A", "B", "C"]
        #expect(MenuStrip.displayIndices(for: "primary", in: screens) == [0])
        #expect(MenuStrip.displayIndices(for: "all", in: screens) == [0, 1, 2])
        #expect(MenuStrip.displayIndices(for: "b", in: screens) == [1])
        #expect(MenuStrip.displayIndices(for: "B", in: ["A", nil]) == [0])
        #expect(MenuStrip.displayIndices(for: "all", in: []) == [])
    }

    @Test func customOffsetAndCompactHeightScaleClicksWithArtwork() {
        let strip = MenuStrip(availableWidth: 620, imageWidth: 360, offset: 60,
                              availableHeight: 24, imageHeight: 32)
        #expect(strip.origin == 60)
        #expect(strip.width == 560)
        #expect(strip.scale == 0.75)
        #expect(strip.hit(274) == nil)
        #expect(strip.hit(79) == 100)
        #expect(strip.panelX(100) == 79)
    }
}

@Suite struct DisplayPlacementTests {
    @Test func portraitDisplayWithNoMenuUsesTopOfItsOwnFrame() {
        let layout = DisplayPlacement(primary: false, separateSpaces: false, reserved: 0,
            displayWidth: 1080, notchLeftWidth: nil, offset: 39)
        #expect(layout.standalone)
        #expect(layout.height == 30)
        #expect(layout.offset == 0)
        #expect(layout.availableWidth == 1080)
        #expect(layout.canShow(menuVisible: false))
    }

    @Test func primaryOrSeparateDisplayKeepsNativeMenuSpace() {
        for primary in [true, false] {
            let layout = DisplayPlacement(primary: primary, separateSpaces: !primary, reserved: 30,
                displayWidth: 1080, notchLeftWidth: nil, offset: 39)
            #expect(!layout.standalone)
            #expect(layout.offset == 39)
            #expect(layout.availableWidth == 540)
            #expect(layout.canShow(menuVisible: true))
            #expect(!layout.canShow(menuVisible: false))
        }
    }

    @Test func hiddenNativeMenuDoesNotCreateAnOverlayOnTopOfWindows() {
        let layout = DisplayPlacement(primary: false, separateSpaces: true, reserved: 0,
            displayWidth: 1080, notchLeftWidth: nil, offset: 39)
        #expect(!layout.canShow(menuVisible: false))
        #expect(!layout.canShow(menuVisible: true))
    }

    @Test func standaloneStripDoesNotCrossCameraHousing() {
        let layout = DisplayPlacement(primary: false, separateSpaces: false, reserved: 32,
            displayWidth: 1728, notchLeftWidth: 771, offset: 39)
        #expect(layout.standalone)
        #expect(layout.availableWidth == 771)
        #expect(layout.height == 32)
    }
}
