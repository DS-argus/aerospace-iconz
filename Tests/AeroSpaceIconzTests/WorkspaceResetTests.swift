import IconzCore
import Testing
@testable import AeroSpaceIconz

@Suite struct WorkspaceResetTests {
    @Test func resetOneOverrideAndThenOneWorkspace() {
        var prefs = Preferences()
        prefs.order = ["B", "1"]
        prefs.labels = ["1": "Dev", "B": "Web"]
        prefs.accents = ["1": "#D8DEE9", "B": "#00AABB"]
        prefs.iconLimits = ["1": 2, "B": 3]
        prefs.noIcons = ["1", "B"]
        prefs.hidden = ["B", "1"]
        prefs.excludedApps = ["Finder"]

        #expect(WorkspaceReset.allCases.allSatisfy { $0.isModified("1", in: prefs) })
        WorkspaceReset.label.apply("1", to: &prefs)
        #expect(prefs.labels == ["B": "Web"])
        #expect(!WorkspaceReset.label.isModified("1", in: prefs))
        #expect(prefs.iconLimits["1"] == 2)
        #expect(prefs.hidden.contains("1"))

        WorkspaceReset.all.apply("1", to: &prefs)
        #expect(!WorkspaceReset.all.isModified("1", in: prefs))
        #expect(prefs.labels == ["B": "Web"])
        #expect(prefs.accents == ["B": "#00AABB"])
        #expect(prefs.iconLimits == ["B": 3])
        #expect(prefs.noIcons == ["B"])
        #expect(prefs.hidden == ["B"])
        #expect(prefs.order == ["B", "1"])
        #expect(prefs.excludedApps == ["Finder"])
    }
}
