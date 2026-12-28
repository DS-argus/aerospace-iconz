import AppKit
import IconzCore
import Testing
@testable import AeroSpaceIconz

@Test func detectsMovieAndFullScreenBackingWindowsPerDisplay() {
    let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    #expect(FullScreenProbe.covers(display, window: display, layer: -1))
    #expect(FullScreenProbe.covers(display, window: display, layer: 0))
    #expect(!FullScreenProbe.covers(display, window: display.offsetBy(dx: 1728, dy: 0), layer: 0))
    #expect(!FullScreenProbe.covers(display, window: display, layer: 25))
    #expect(!FullScreenProbe.covers(display, window: CGRect(x: 0, y: 33, width: 1728, height: 1084), layer: 0))
}

@Test func displayStylePreferencesRoundTrip() throws {
    for style in Preferences.styles {
        var prefs = Preferences()
        prefs.style = style
        prefs.hideInFullScreen = true
        #expect(try PreferencesFile.decode(PreferencesFile.encode(prefs)) == prefs)
    }
    #expect(throws: (any Error).self) { try PreferencesFile.decode("style = \"invalid\"") }
}
