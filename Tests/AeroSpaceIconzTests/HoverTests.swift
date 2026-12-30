import AppKit
import Testing
import IconzCore
@testable import AeroSpaceIconz

@MainActor @Suite struct HoverTests {
    @Test func leavingBeforeDwellAvoidsRead() async throws {
        let hover = HoverDelay()
        var reads = 0
        hover.schedule(delay: .milliseconds(15)) { reads += 1 }
        let scheduled = try #require(hover.task)
        hover.cancel()
        await scheduled.value
        #expect(reads == 0)
    }

    @Test func onlyLatestDwellRuns() async throws {
        let hover = HoverDelay()
        var calls: [Int] = []
        hover.schedule(delay: .milliseconds(15)) { calls.append(1) }
        let first = try #require(hover.task)
        hover.schedule(delay: .milliseconds(15)) { calls.append(2) }
        await first.value
        await hover.task?.value
        #expect(calls == [2])
    }

    @Test func pointerTransitionsAndDisplayEdges() {
        let screen = CGRect(x: -1000, y: 0, width: 1000, height: 500)
        let rect = HoverList.frame(x: -40, top: 470, rows: 30, screen: screen)
        #expect(screen.contains(rect))
        #expect(rect.maxY == 470)
        #expect(rect.height >= 200)
    }

    @Test func titlePrivacyAndTiming() throws {
        let prefs = try PreferencesFile.decode("hoverTitles = false\nhoverDelayMS = 320")
        #expect(!prefs.hoverTitles && prefs.hoverDelayMS == 320)
        #expect(throws: (any Error).self) { try PreferencesFile.decode("hoverDelayMS = 1") }
    }
}
