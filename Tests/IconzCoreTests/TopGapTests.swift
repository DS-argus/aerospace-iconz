import Foundation
import Testing
import IconzCore

@Suite struct TopGapTests {
    @Test func preservesBytesAndUpdatesFromBase() throws {
        for separator in ["\n", "\r\n"] {
            for suffix in ["", "\t ", "# mine", "   # 상단 간격 #2"] {
                let line = "\t gaps . outer.top  =\t5" + suffix
                let original = ["# gaps.outer.top = 19", line, "[mode.main.binding]", "alt-h = 'focus left'"]
                    .joined(separator: separator)
                let adjusted = try TopGap.adjusted(original, reserve: 30)
                #expect(adjusted.contains("\t gaps . outer.top  =\t[{ monitor.main = 5 }, 35] # Iconz"))
                #expect(adjusted.contains(suffix + separator + "[mode.main.binding]"))
                #expect(try TopGap.adjusted(adjusted, reserve: 30) == adjusted)
                let resized = try TopGap.adjusted(adjusted, reserve: 41)
                #expect(resized.contains("[{ monitor.main = 5 }, 46] # Iconz"))
                let restored = try TopGap.adjusted(resized, reserve: 0)
                #expect(restored.utf8.elementsEqual(original.utf8))
            }
        }
    }

    @Test func ordinaryCommentsAndMultilineArraysStayIntact() throws {
        let original = """
        # Iconz top-gap example
        # gaps.outer.top = [{ monitor.main = 5 }, 35] # Iconz top-gap base=5 reserve=30
        on-window-detected = [
          {
            if = "test hello = hello",
            run = ["exec-and-forget echo '# Iconz top-gap'"]
          }
        ]
        gaps.outer.top = 7
        """
        #expect(try TopGap.adjusted(original, reserve: 0) == original)
        let adjusted = try TopGap.adjusted(original, reserve: 30)
        #expect(adjusted.contains("gaps.outer.top = [{ monitor.main = 7 }, 37] # Iconz"))
        #expect(try TopGap.adjusted(adjusted, reserve: 0) == original)
    }

    @Test func restoresZeroAndMissingFinalNewline() throws {
        let original = "gaps.outer.top=0"
        let adjusted = try TopGap.adjusted(original, reserve: 30)
        #expect(adjusted.hasPrefix("gaps.outer.top=[{ monitor.main = 0 }, 30] # Iconz"))
        #expect(!adjusted.hasSuffix("\n"))
        #expect(try TopGap.adjusted(adjusted, reserve: 0) == original)
    }

    @Test func ignoresStringsCommentsAndNestedTables() throws {
        let fake = "gaps.outer.top = 99"
        let prefix = [
            "# '''", "script = '''", fake, "'''", "words = \"\"\"",
            "escaped \\\"\"\" # still in string", fake, "\"\"\"",
            "commands = [", "  'echo \"\"\"', # '''", "]", "a = '# no comment'"
        ].joined(separator: "\n")
        let suffix = "\n[mode.main.binding]\n" + fake + "\n"
        let original = prefix + "\ngaps.outer.top=4" + suffix
        let adjusted = try TopGap.adjusted(original, reserve: 30)
        #expect(adjusted.hasPrefix(prefix + "\ngaps.outer.top=[{ monitor.main = 4 }, 34]"))
        #expect(adjusted.hasSuffix(suffix))
        #expect(try TopGap.adjusted(adjusted, reserve: 0) == original)
        #expect(throws: (any Error).self) { try TopGap.adjusted(prefix + suffix, reserve: 30) }
    }

    @Test func unsupportedUnmanagedRulesAreNeverClaimed() throws {
        for text in [
            "", "# gaps.outer.top = 4", "gaps.outer.top = [{ monitor.main = 5 }, 35]",
            "gaps.outer.top = [\n1,\n2\n]", "gaps.outer.top = 'auto'", "gaps.outer.top = -5",
            "gaps.outer.top = 5.0", "gaps.outer.top = 5\ngaps.outer.top=6",
            "gaps.outer.top = 5\n'gaps'.outer.top = 6", "[gaps.outer]\ntop = 5",
            "gaps.outer.top = 5\n[gaps.outer]\ntop = 6", "gaps.outer.top = \(Int.max)"
        ] {
            #expect(try TopGap.adjusted(text, reserve: 0) == text)
            #expect(throws: (any Error).self) { try TopGap.adjusted(text, reserve: 30) }
        }
        #expect(throws: (any Error).self) { try TopGap.adjusted("gaps.outer.top = 5", reserve: -1) }
    }

    @Test func refusesManualEditsToManagedValuesOrMarker() throws {
        let original = "gaps.outer.top = 5 # mine\n"
        let adjusted = try TopGap.adjusted(original, reserve: 30)
        for (before, after) in [
            ("35]", "40]"), ("main = 5", "main = 6"), ("reserve=30", "reserve=12"),
            ("monitor.main", "monitor.secondary"), ("[{ monitor.main = 5 }, 35]", "4"),
            ("gaps.outer.top", "gaps.outer.left")
        ] {
            let edited = adjusted.replacingOccurrences(of: before, with: after)
            for reserve in [0, 30] {
                #expect(throws: (any Error).self) { try TopGap.adjusted(edited, reserve: reserve) }
            }
        }
    }
}
