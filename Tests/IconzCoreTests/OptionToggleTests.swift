import Testing
import IconzCore

@Suite struct OptionToggleTests {
    @Test func toggleOnlyOnSecondReleaseAndStayUntilNextPair() {
        var toggle = OptionToggle()
        for start in [0.0, 10.0] {
            let initial = toggle.showWorkspaces
            toggle.sample(option: true, at: start)
            toggle.sample(option: false, at: start + 0.08)
            toggle.sample(option: true, at: start + 0.22)
            #expect(toggle.showWorkspaces == initial)
            toggle.sample(option: false, at: start + 0.3)
            #expect(toggle.showWorkspaces != initial)
            toggle.sample(option: false, at: start + 9)
            #expect(toggle.showWorkspaces != initial)
        }
    }

    @Test func rejectSlowDoublePressAndLongHold() {
        var toggle = OptionToggle()
        for t in [0.0, 1.0, 2.0] {
            toggle.sample(option: true, at: t)
            toggle.sample(option: false, at: t + 0.1)
        }
        toggle.sample(option: true, at: 2.2)
        toggle.sample(option: false, at: 3.0)
        #expect(toggle.showWorkspaces)
    }

    @Test func ignoreChordsAndInterveningInput() {
        for time in [0.04, 0.16, 0.24, 0.30] {
            var toggle = OptionToggle()
            for tick in [0.0, 0.04, 0.1, 0.16, 0.2, 0.24, 0.30] {
                toggle.sample(option: tick < 0.1 || (tick >= 0.2 && tick < 0.30),
                              interrupted: tick == time, at: tick)
            }
            #expect(toggle.showWorkspaces)
        }
    }
}

@Suite struct CustomDoubleTapTests {
    @Test func intervalIsMeasuredBetweenReleases() {
        for ms in [250, 450, 650] {
            var toggle = OptionToggle(doubleTapMS: ms)
            toggle.sample(option: true, at: 0)
            toggle.sample(option: false, at: 0.08)
            toggle.sample(option: true, at: 0.49)
            toggle.sample(option: false, at: 0.56)
            #expect(toggle.showWorkspaces == (ms < 480))
        }
    }
}

@Test func startupCanDefaultToNativeMenus() {
    var toggle = OptionToggle(startupHidden: true)
    #expect(!toggle.showWorkspaces)
    for (i, held) in [true, false, true, false].enumerated() {
        toggle.sample(option: held, at: Double(i) / 10)
    }
    #expect(toggle.showWorkspaces)
}

@Test func idleTicksSkipInputQueriesAndOnlyReleasesCheckInterruption() {
    var sampler = OptionToggle()
    var reads = 0
    for i in 0..<500 {
        sampler.tick(pressed: false, chord: false, at: Double(i) / 50) { reads += 1; return 100 }
    }
    #expect(reads == 0)
    for t in [10.0, 10.2] {
        sampler.tick(pressed: true, chord: false, at: t) { reads += 1; return 100 }
        sampler.tick(pressed: false, chord: false, at: t + 0.06) { reads += 1; return 100 }
    }
    #expect(reads == 2)
    #expect(!sampler.showWorkspaces)
}

@Test func interveningShortcutOrClickCancelsSampledPair() {
    for input in [1.03, 1.16, 1.22] {
        var sampler = OptionToggle()
        for time in [0.98, 1, 1.06, 1.2, 1.26] {
            sampler.tick(pressed: time == 1 || time == 1.2, chord: false, at: time) {
                time >= input ? time - input : 100
            }
        }
        #expect(sampler.showWorkspaces)
    }
}
