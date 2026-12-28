import Testing
@testable import IconzCore

private func app(_ name: String) -> AppRef { AppRef(key: AppKey(bundleId: name, appName: name), bundleId: name, pid: 1) }

private func group(_ name: String, apps count: Int, focused: Bool = false) -> WorkspaceGroup {
    WorkspaceGroup(
        workspace: WorkspaceInfo(name: WorkspaceName(name), isFocused: focused, isVisible: focused),
        apps: (0..<count).map { app("\(name)-\($0)") }
    )
}

/// 10 pt per character keeps the arithmetic readable.
private let measure: @Sendable (String) -> Double = { Double($0.count) * 10 }

// padding 5, label "1" = 10, gap to icons 4, icons 16 with 2 between, spacing 6 between pills.
private let metrics = PillMetrics(
    iconSize: 16, iconGap: 2, labelIconGap: 4, horizontalPadding: 5,
    pillHeight: 20, cornerRadius: 5, pillSpacing: 6
)

private func config(maxIcons: Int = 4, maxWidth: Double = 1000) -> LayoutConfig {
    LayoutConfig(metrics: metrics, maxIconsPerPill: maxIcons, maxTotalWidth: maxWidth, placeholderLabel: "–",
                 hiddenModes: ["main"])
}

private func visibleGroup(_ name: String) -> WorkspaceGroup {
    WorkspaceGroup(workspace: WorkspaceInfo(name: WorkspaceName(name), isFocused: false, isVisible: true), apps: [])
}

@Suite struct PillLayoutTests {
    @Test func emptyPillIsJustTheLabel() {
        let layout = PillLayout(groups: [group("1", apps: 0, focused: true)], config: config(), measure: measure)
        #expect(layout.frames[0].width == 5 + 10 + 5)
    }

    @Test func pillWidthCountsLabelAndIcons() {
        let layout = PillLayout(groups: [group("1", apps: 2)], config: config(), measure: measure)
        let expected: Double = 5 + 10 + 4 + 16 + 2 + 16 + 5
        #expect(layout.frames[0].width == expected)
    }

    @Test func capsIconsAndCountsOverflow() {
        let layout = PillLayout(groups: [group("1", apps: 6)], config: config(), measure: measure)
        #expect(layout.pills[0].icons.count == 4)
        #expect(layout.pills[0].overflow == 2)
        // padding + label + gap + 4 icons with 3 gaps + icon gap + "+2" (20) + padding.
        let expected: Double = 5 + 10 + 4 + 70 + 2 + 20 + 5
        #expect(layout.frames[0].width == expected)
    }

    @Test func pillsAreLaidOutLeftToRightWithSpacing() {
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 0)], config: config(), measure: measure)
        #expect(layout.frames.map(\.x) == [0, 26])
        #expect(layout.totalWidth == 20 + 6 + 20)
    }

    @Test func shrinksUnfocusedPillsUntilItFits() {
        // Narrower text (6 pt/char) so "+1" is cheaper than the icon it replaces, as in real fonts.
        let narrow: @Sendable (String) -> Double = { Double($0.count) * 6 }
        let groups = [group("1", apps: 4, focused: true), group("2", apps: 4), group("3", apps: 4)]
        let full = PillLayout(groups: groups, config: config(), measure: narrow)
        let budget = full.totalWidth - 1
        let layout = PillLayout(groups: groups, config: config(maxWidth: budget), measure: narrow)
        #expect(layout.pills.map(\.icons.count) == [4, 3, 3])
        #expect(layout.pills.map(\.overflow) == [0, 1, 1])
        #expect(layout.totalWidth <= budget)
    }

    @Test func keepsShrinkingWhenOneStepIsNotEnough() {
        let groups = [group("1", apps: 4, focused: true), group("2", apps: 4), group("3", apps: 4)]
        let layout = PillLayout(groups: groups, config: config(maxWidth: 240), measure: measure)
        #expect(layout.pills.map(\.icons.count) == [4, 1, 1])
        #expect(layout.totalWidth <= 240)
    }

    @Test func neverShrinksBelowOneIcon() {
        let groups = [group("1", apps: 4, focused: true), group("2", apps: 4)]
        let layout = PillLayout(groups: groups, config: config(maxWidth: 10), measure: measure)
        #expect(layout.pills.map(\.icons.count) == [4, 1])
    }

    @Test func clickInsidePillHitsIt() {
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 0)], config: config(), measure: measure)
        #expect(layout.target(atX: 5) == .select(.workspace("1")))
        #expect(layout.target(atX: 30) == .select(.workspace("2")))
    }

    @Test func clickInGapGoesToNearestPill() {
        // Pill 1 spans 0–20, pill 2 spans 26–46; the gap splits at 23.
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 0)], config: config(), measure: measure)
        #expect(layout.target(atX: 22) == .select(.workspace("1")))
        #expect(layout.target(atX: 24) == .select(.workspace("2")))
    }

    @Test func clickInTheButtonAllowsForTheCenteredImage() {
        // Pills span 0–46, so centered in a 66 pt button they sit at 10–56 and the gap splits at 33.
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 0)], config: config(), measure: measure)
        #expect(layout.target(atButtonX: 32, buttonWidth: 66) == .select(.workspace("1")))
        #expect(layout.target(atButtonX: 34, buttonWidth: 66) == .select(.workspace("2")))
    }

    @Test func clickOutsideEverythingMapsToEdgePills() {
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 0)], config: config(), measure: measure)
        #expect(layout.target(atX: -3) == .select(.workspace("1")))
        #expect(layout.target(atX: 99) == .select(.workspace("2")))
        #expect(PillLayout(groups: [], config: config(), measure: measure).target(atX: 0) == nil)
    }

    @Test func partsAreLaidOutInsideThePill() {
        // Second pill, so positions are offset by the first pill (20 wide) + spacing 6.
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 3)], config: config(maxIcons: 2), measure: measure)
        let frame = layout.frames[1]
        #expect(frame.x == 26)
        #expect(frame.labelX == 26 + 5)
        // Label "2" is 10 wide, then the label-icon gap of 4; icons are 16 with 2 between.
        #expect(frame.iconXs == [45, 63])
        // One icon gap after the last icon.
        let expectedOverflowX: Double = 63 + 16 + 2
        #expect(frame.overflowX == expectedOverflowX)
        // "+1" is 2 characters at 10 pt.
        let expectedOverflowWidth: Double = 20
        #expect(frame.overflowWidth == expectedOverflowWidth)
    }

    @Test func clickOnAnIconTargetsItsApp() {
        // Pill "2" at 26: icons at 45 and 63 (16 wide, 2 apart), "+1" at 81.
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 3)], config: config(maxIcons: 2), measure: measure)
        let first = ClickTarget.select(.app(app("2-0").key, on: "2"))
        let second = ClickTarget.select(.app(app("2-1").key, on: "2"))
        #expect(layout.target(atX: 50) == first)
        #expect(layout.target(atX: 64) == second)
        // Half the icon gap on each side belongs to the icon.
        #expect(layout.target(atX: 44.5) == first)
        #expect(layout.target(atX: 79.5) == second)
        // Label, the label–icon gap and padding switch workspace.
        #expect(layout.target(atX: 28) == .select(.workspace("2")))
        #expect(layout.target(atX: 33) == .select(.workspace("2")))
        #expect(layout.target(atX: 43) == .select(.workspace("2")))
        #expect(layout.target(atX: 104) == .select(.workspace("2")))
        // Between pills, as before.
        #expect(layout.target(atX: 22) == .select(.workspace("1")))
    }

    @Test func clickOnOverflowOpensTheWindowMenu() {
        // Pill "2" at 26: last icon ends at 79, "+1" spans 81–101, padding to 106.
        let layout = PillLayout(groups: [group("1", apps: 0), group("2", apps: 3)], config: config(maxIcons: 2), measure: measure)
        #expect(layout.target(atX: 85) == .windowMenu("2"))
        // Half the icon gap on each side belongs to `+N`, as for icons.
        #expect(layout.target(atX: 80.5) == .windowMenu("2"))
        #expect(layout.target(atX: 101.5) == .windowMenu("2"))
        #expect(layout.target(atX: 102.5) == .select(.workspace("2")))
    }

    @Test func overflowInTheButtonAllowsForTheCenteredImage() {
        // One pill: label 5–15, icons at 19 and 37, "+1" 55–75, width 80; centered in 100: +10.
        let layout = PillLayout(groups: [group("1", apps: 3)], config: config(maxIcons: 2), measure: measure)
        #expect(layout.target(atButtonX: 70, buttonWidth: 100) == .windowMenu("1"))
    }

    @Test func rightClickFindsThePillsWorkspaceLikeALeftClick() {
        // Badge 0–80, pill "1" 86–106 (no icons), pill "2" 112–132.
        let layout = PillLayout(state: .workspaces([group("1", apps: 0, focused: true), group("2", apps: 0)], mode: "service"),
                                config: config(), measure: measure)
        #expect(layout.workspace(atX: 40) == nil)
        #expect(layout.workspace(atX: 90) == "1")
        #expect(layout.workspace(atX: 108) == "1")
        #expect(layout.workspace(atX: 110) == "2")
        #expect(layout.workspace(atX: 500) == "2")
        #expect(layout.workspace(atButtonX: 100, buttonWidth: 152) == "1")
        #expect(PillLayout(state: .unavailable, config: config(), measure: measure).workspace(atX: 5) == nil)
    }

    @Test func menuStartsUnderThePillTheClickFinds() {
        // Badge 0–80, pill "1" 86–106, pill "2" 112–132, centered in a 152 pt button: +10.
        let layout = PillLayout(state: .workspaces([group("1", apps: 0, focused: true), group("2", apps: 0)], mode: "service"),
                                config: config(), measure: measure)
        #expect(layout.pillLeft(atButtonX: 50, buttonWidth: 152) == 10)
        #expect(layout.pillLeft(atButtonX: 100, buttonWidth: 152) == 96)
        #expect(layout.pillLeft(atButtonX: 118, buttonWidth: 152) == 96)
        #expect(layout.pillLeft(atButtonX: 120, buttonWidth: 152) == 122)
        #expect(layout.pillLeft(atButtonX: 151, buttonWidth: 152) == 122)
        #expect(layout.pillLeft(atButtonX: 0, buttonWidth: 152) == 10)
        #expect(PillLayout(state: .unavailable, config: config(), measure: measure)
            .pillLeft(atButtonX: 5, buttonWidth: 20) == 0)
    }

    @Test func windowMenuFindsItsWorkspacesPillWhenItOpens() {
        // Badge 0–80, pill "1" 86–106, pill "2" 112–132, centered in a 152 pt button: +10.
        let layout = PillLayout(state: .workspaces([group("1", apps: 0, focused: true), group("2", apps: 0)], mode: "service"),
                                config: config(), measure: measure)
        #expect(layout.pillLeft(of: "2", buttonWidth: 152) == 122)
        #expect(layout.pillLeft(of: "3", buttonWidth: 152) == nil)
    }

    @Test func clickOnTheBadgeOrPlaceholderHasNoTarget() {
        let badged = PillLayout(state: .workspaces([group("1", apps: 1, focused: true)], mode: "service"),
                                config: config(), measure: measure)
        #expect(badged.target(atX: 40) == nil)
        #expect(PillLayout(state: .unavailable, config: config(), measure: measure).target(atX: 5) == nil)
    }

    @Test func iconClickInTheButtonAllowsForTheCenteredImage() {
        // One pill 0–40 (icon at 19) centered in a 60 pt button: shifted right by 10.
        let layout = PillLayout(groups: [group("1", apps: 1)], config: config(), measure: measure)
        #expect(layout.target(atButtonX: 35, buttonWidth: 60) == .select(.app(app("1-0").key, on: "1")))
        #expect(layout.target(atButtonX: 20, buttonWidth: 60) == .select(.workspace("1")))
    }

    @Test func pillWithoutIconsHasNoIconOrOverflowPositions() {
        let layout = PillLayout(groups: [group("1", apps: 0, focused: true)], config: config(), measure: measure)
        #expect(layout.frames[0].iconXs.isEmpty)
        #expect(layout.frames[0].overflowX == nil)
    }

    @Test func emphasisFollowsFocusThenVisibility() {
        let layout = PillLayout(
            groups: [group("1", apps: 1, focused: true), visibleGroup("2"), group("3", apps: 1)],
            config: config(), measure: measure
        )
        #expect(layout.pills.map(\.emphasis) == [.fill, .outline, .none])
    }

    @Test func unavailableStateIsOneDimmedOutlinedPlaceholderPill() {
        let layout = PillLayout(state: .unavailable, config: config(), measure: measure)
        #expect(layout.pills.map(\.label) == ["–"])
        #expect(layout.pills.map(\.emphasis) == [.outline])
        #expect(layout.isDimmed)
    }

    @Test func placeholderPillIsNotAWorkspace() {
        let layout = PillLayout(state: .unavailable, config: config(), measure: measure)
        #expect(layout.pills[0].workspace == nil)
        #expect(layout.target(atX: 5) == nil)
    }

    @Test func shownModeIsABadgeBeforeTheFirstPill() {
        let layout = PillLayout(state: .workspaces([group("1", apps: 1, focused: true)], mode: "service"),
                                config: config(), measure: measure)
        #expect(layout.pills.map(\.label) == ["service", "1"])
        #expect(layout.pills.map(\.emphasis) == [.badge, .fill])
        // Badge: padding + "service" (70) + padding, then spacing 6 before pill "1".
        #expect(layout.frames.map(\.x) == [0, 86])
    }

    @Test func hiddenOrUnknownModeHasNoBadge() {
        for mode in ["main", nil] as [String?] {
            let layout = PillLayout(state: .workspaces([group("1", apps: 1, focused: true)], mode: mode),
                                    config: config(), measure: measure)
            #expect(layout.pills.map(\.label) == ["1"])
        }
    }

    @Test func badgeIsNotAWorkspace() {
        let layout = PillLayout(state: .workspaces([group("1", apps: 0, focused: true)], mode: "service"),
                                config: config(), measure: measure)
        #expect(layout.pills[0].workspace == nil)
        // Badge spans 0–80, pill "1" 86–106: the badge's side of the gap and past the left
        // end do nothing, the rest still switches.
        #expect(layout.target(atX: -5) == nil)
        #expect(layout.target(atX: 40) == nil)
        #expect(layout.target(atX: 82) == nil)
        #expect(layout.target(atX: 84) == .select(.workspace("1")))
        #expect(layout.target(atX: 90) == .select(.workspace("1")))
    }

    @Test func badgeCountsTowardTheWidthBudgetButOnlyUnfocusedPillsShrink() {
        // 6 pt/char: badge 52 + 6, focused pill 90 + 6; pill "2" is 68 at cap 2 (total 222)
        // and 50 at cap 1 (total 204), so a 210 budget needs cap 1.
        let narrow: @Sendable (String) -> Double = { Double($0.count) * 6 }
        let groups = [group("1", apps: 4, focused: true), group("2", apps: 4)]
        let layout = PillLayout(state: .workspaces(groups, mode: "service"),
                                config: config(maxWidth: 210), measure: narrow)
        #expect(layout.pills.map(\.label) == ["service", "1", "2"])
        #expect(layout.pills.map(\.icons.count) == [0, 4, 1])
        #expect(layout.totalWidth == 204)
    }

    @Test func workspacesStateIsNotDimmed() {
        let layout = PillLayout(state: .workspaces([group("1", apps: 1, focused: true)]), config: config(), measure: measure)
        #expect(layout.pills.map(\.label) == ["1"])
        #expect(layout.pills.map(\.workspace) == ["1"])
        #expect(!layout.isDimmed)
    }

    /// The status item button is 24 pt tall (measured live on a notched MacBook); a taller
    /// image gets squeezed.
    @Test func standardPillsFitTheStatusItem() {
        let metrics = Config.standard.layout.metrics
        #expect(metrics.pillHeight <= 24)
        #expect(metrics.iconSize <= metrics.pillHeight)
    }

    @Test func configUsesPreferencesForGeometryAndTiming() {
        var prefs = Preferences()
        prefs.pollSeconds = 7
        prefs.timeoutMS = 1550
        prefs.iconSize = 19
        prefs.iconGap = 4
        let config = prefs.config
        #expect(config.preferences == prefs)
        #expect(config.layout.metrics.iconSize == 19)
        #expect(config.layout.metrics.iconGap == 4)
        #expect(config.timing.pollInterval == .seconds(7))
        #expect(config.cliTimeout == .milliseconds(1550))
    }

    @Test func customLabelsAndHiddenIconsPreserveWorkspaceIdentity() {
        var prefs = Preferences()
        prefs.labels = ["B": "Web"]
        prefs.noIcons = ["B"]
        prefs.showMode = false
        let layout = PillLayout(groups: [group("B", apps: 4)], mode: "service",
                                config: prefs.config.layout, measure: measure)
        #expect(layout.pills.map(\.label) == ["Web"])
        #expect(layout.pills[0].icons.isEmpty)
        #expect(layout.pills[0].overflow == 0)
        #expect(layout.target(atX: 10) == .select(.workspace("B")))
    }

    @Test func hiddenLabelsRemoveGapButKeepEmptySpacesClickable() {
        var prefs = Preferences()
        prefs.showLabels = false
        prefs.noIcons = ["3"]
        prefs.clickIcons = false
        let layout = PillLayout(groups: [group("1", apps: 1), group("2", apps: 0), group("3", apps: 1)],
                                config: prefs.config.layout, measure: measure)
        #expect(layout.pills.map(\.label) == ["", "2", "3"])
        #expect(layout.frames[0].iconXs == [Double(prefs.padding)])
        #expect(layout.target(atX: 12) == .select(.workspace("1")))
    }

    @Test func individualWindowIconFocusesItsWindow() {
        var item = group("T", apps: 1)
        item.apps[0].windowId = 123
        let layout = PillLayout(groups: [item], config: config(), measure: measure)
        #expect(layout.target(atX: 20) == .select(.window(123, on: "T")))
    }

    @Test func allHiddenWorkspacesKeepMenuReachable() {
        let layout = PillLayout(groups: [], config: config(), measure: measure)
        #expect(layout.pills.map(\.label) == ["–"])
        #expect(layout.pills[0].workspace == nil)
        #expect(layout.totalWidth > 0)
    }

    @Test func perWorkspaceCapsCanRaiseOrLowerTheDefaultAndShrinkOffFocus() {
        var prefs = Preferences()
        prefs.maxIcons = 2
        prefs.iconLimits = ["1": 5, "2": 1, "3": 4]
        let groups = [group("1", apps: 7, focused: true), group("2", apps: 3),
                      group("3", apps: 6), group("4", apps: 4)]
        let wide = PillLayout(groups: groups, config: prefs.config.layout, measure: measure)
        #expect(wide.pills.map(\.icons.count) == [5, 1, 4, 2])
        #expect(wide.pills.map(\.overflow) == [2, 2, 2, 2])
        prefs.maxWidth = 120
        let narrow = PillLayout(groups: groups, config: prefs.config.layout, measure: measure)
        #expect(narrow.pills.map(\.icons.count) == [5, 1, 1, 1])
    }
}

@Test func focusedOverflowIconKeepsItsOwnClickTarget() {
    var group = group("A", apps: 4, focused: true)
    group.apps[3].isFocused = true
    let layout = PillLayout(groups: [group], config: config(maxIcons: 2), measure: measure)
    #expect(layout.pills[0].overflow == 2)
    #expect(layout.target(atX: layout.frames[0].iconXs[1] + 3) == .select(.app(group.apps[3].key, on: "A")))
}

@Suite struct WorkspaceStyleTests {
    @Test func iconOnlyHidesLabelsExceptForEmptyOrLabelOnlySpaces() {
        var prefs = Preferences()
        prefs.style = "Icon Only"
        prefs.noIcons = ["B"]
        prefs.labels = ["B": "Web"]
        let groups = [group("T", apps: 2), group("B", apps: 1), group("9", apps: 0)]
        let layout = PillLayout(groups: groups, config: prefs.config.layout, measure: measure)
        #expect(layout.pills.map(\.label) == ["", "Web", "9"])
        #expect(layout.frames[0].iconXs.first == Double(prefs.padding))
    }

    @Test func segmentedPillsTouchAtTheWorkspaceBoundary() {
        var prefs = Preferences()
        prefs.style = "Segmented"
        let layout = PillLayout(groups: [group("1", apps: 1), group("2", apps: 1)],
                                config: prefs.config.layout, measure: measure)
        let boundary = layout.frames[0].width
        #expect(layout.frames[1].x == boundary)
        #expect(layout.target(atX: boundary - 0.1) == .select(.workspace("1")))
        #expect(layout.target(atX: boundary) == .select(.workspace("2")))
    }

    @Test func compactUsesLessWidthWithoutChangingStoredSizes() {
        var prefs = Preferences()
        let items = [group("1", apps: 3), group("2", apps: 1)]
        let original = PillLayout(groups: items, config: prefs.config.layout, measure: measure)
        prefs.style = "Compact"
        let compact = PillLayout(groups: items, config: prefs.config.layout, measure: measure)
        #expect(compact.totalWidth < original.totalWidth)
        #expect(prefs.config.layout.metrics.iconSize < Double(prefs.iconSize))
        #expect(prefs.iconSize == 18)
    }

    @Test(arguments: ["Pill", "Underline", "Minimal", "Segmented", "Icon Only", "Compact"])
    func focusedAppAndOverflowStayClickable(style: String) throws {
        var prefs = Preferences()
        prefs.style = style
        prefs.maxIcons = 2
        var focused = group("T", apps: 5, focused: true)
        focused.apps[4].isFocused = true
        let layout = PillLayout(groups: [group("1", apps: 1), focused],
                                config: prefs.config.layout, measure: measure)
        let frame = layout.frames[1]
        let x = try #require(frame.iconXs.last)
        #expect(layout.target(atX: x + prefs.config.layout.metrics.iconSize / 2) ==
                .select(.app(focused.apps[4].key, on: "T")))
        let overflow = try #require(frame.overflowX)
        #expect(layout.target(atX: overflow + 1) == .windowMenu("T"))
    }
}
