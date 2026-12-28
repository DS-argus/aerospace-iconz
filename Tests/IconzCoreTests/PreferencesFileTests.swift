import Testing
import IconzCore

@Suite struct PreferencesFileTests {
    @Test func generatedFileRoundTrips() throws {
        var p = Preferences()
        p.font = "Maple Mono NF"
        p.iconSize = 25
        p.enabled = false
        p.inactiveOpacity = 0.123
        p.showEmpty = true
        p.labels = ["1": "Dev #1", "B.2": "글자 / 기호 \"#\" \\", "x=y": "App"]
        p.accents = ["1": "#000000", "B": "#abcdef"]
        p.order = ["B", "1", "x=y"]
        p.excludedApps = ["com.app.with.dot", "Foo #42"]
        p.noIcons = ["x=y"]
        let text = try PreferencesFile.encode(p)
        #expect(try PreferencesFile.decode(text) == p)
        #expect(try PreferencesFile.encode(p, preserving: text) == text)
    }

    @Test func workspaceLimitsAndStartup() throws {
        let text = "startupHidden = true\n[iconLimits]\n1 = 16 # personal\n'B' = 1"
        var p = try PreferencesFile.decode(text)
        #expect(p.startupHidden)
        #expect(p.iconLimits == ["1": 16, "B": 1])
        p.iconLimits["1"] = 5
        p.iconLimits["B"] = nil
        p.startupHidden = false
        let result = try PreferencesFile.encode(p, preserving: text)
        #expect(result.contains("1 = 5 # personal"))
        #expect(try PreferencesFile.decode(result) == p)
        for invalid in ["0", "-1", "17", "3.5", "true", "'5'"] {
            #expect(throws: (any Error).self) { try PreferencesFile.decode("[iconLimits]\n1 = " + invalid) }
        }
        #expect(throws: (any Error).self) { try PreferencesFile.decode("startupHidden = 'off'") }
    }

    @Test func partialFileKeepsCommentsAndUnchangedFormatting() throws {
        let text = """
        # app settings
        iconGap  =  3   # spacing
        order = ['T', "2",] # order
        [labels]
        'T' = 'Terminal #1' # pinned
        "2" = "Web"  # remove this label
        [accents]
        T = "#88c0d0"
        """
        var p = try PreferencesFile.decode(text)
        #expect(p.fontSize == Preferences().fontSize)
        #expect(p.order == ["T", "2"])
        #expect(p.labels["T"] == "Terminal #1")
        p.labels["2"] = nil
        p.labels["T"] = "터미널 #1"
        p.labels["3"] = "Files"
        p.iconGap = 5
        p.hidden = ["9"]
        let updated = try PreferencesFile.encode(p, preserving: text)
        #expect(updated.contains("iconGap  =  5   # spacing"))
        #expect(updated.contains("order = ['T', \"2\",] # order"))
        #expect(updated.contains("# remove this label"))
        #expect(updated.contains("# pinned"))
        #expect(try PreferencesFile.decode(updated) == p)
        #expect(try PreferencesFile.encode(p, preserving: updated) == updated)
    }

    @Test func invalidTextIsRejectedOnReadAndWrite() {
        let cases = [
            "iconSize = 12\niconSize = 13", "iconSize = -1", "showEmpty = 1", "fontSize = 11.5",
            "font = true", "iconGap = 02", "inactiveOpacity = nan", "inactiveOpacity = 1.25",
            "order = [1]", "order = [\"A\", \"A\"]", "order = [\"A\"", "order = [\"A\" \"B\"]",
            "background = \"blue\"", "toggleKey = \"Fn\"", "display = \"5\"", "imaginary = true",
            "[labels]\n1 = \"x\"\n'1' = \"y\"", "[accents]\n1 = \"#xx0000\"", "[other]", "foo"
        ]
        for text in cases {
            #expect(throws: (any Error).self) { try PreferencesFile.decode(text) }
            #expect(throws: (any Error).self) { try PreferencesFile.encode(Preferences(), preserving: text) }
        }
        var invalid = Preferences()
        invalid.iconSize = 10000
        #expect(throws: (any Error).self) { try PreferencesFile.encode(invalid) }
    }
}

@Test func schemaVersionIsAddedOnlyOnSaveAndFutureVersionsAreRejected() throws {
    let legacy = "iconGap = 1 # my gap\n[labels]\nB = 'Web'\n"
    let preferences = try PreferencesFile.decode(legacy)
    let migrated = try PreferencesFile.encode(preferences, preserving: legacy)
    #expect(migrated.contains("schemaVersion = 1"))
    #expect(migrated.contains("iconGap = 1 # my gap"))
    #expect(try PreferencesFile.decode(migrated) == preferences)
    #expect(throws: (any Error).self) {
        try PreferencesFile.encode(preferences, preserving: "schemaVersion = 2")
    }
}
