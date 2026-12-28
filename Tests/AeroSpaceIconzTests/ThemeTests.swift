import AppKit
import Testing
import IconzCore
@testable import AeroSpaceIconz

@MainActor @Suite struct ThemeTests {
    @Test func presetsOnlyChangeFocusedColors() throws {
        var original = Preferences()
        original.iconGap = 1
        original.inactiveText = "#ABC123"
        original.accents["T"] = "#FF0000"
        original.activeBorderWidth = 3
        for palette in Palette.all {
            var restored = palette.applying(to: original)
            #expect(restored.activeBorder == palette.stroke)
            restored.theme = original.theme
            restored.activeBorder = original.activeBorder
            restored.activeText = original.activeText
            restored.activeBackground = original.activeBackground
            #expect(restored == original)
        }
    }

    @Test func migrateWithoutLosingPersonalSettings() throws {
        let text = """
        background = "#2E3440" # old panel
        inactiveText = "#D8DEE9"
        iconGap = 1
        offset = 39
        """
        var p = try PreferencesFile.decode(text)
        #expect(p.inactiveText == "auto")
        #expect(p.offset == 39)
        p.activeBorder = "#FC0505"
        p.activeBorderWidth = 3
        let updated = try PreferencesFile.encode(p, preserving: text)
        #expect(!updated.contains("background ="))
        #expect(updated.contains("# old panel"))
        #expect(try PreferencesFile.decode(updated) == p)
        #expect(p.iconGap == 1)
    }
}
