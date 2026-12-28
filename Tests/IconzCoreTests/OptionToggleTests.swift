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
