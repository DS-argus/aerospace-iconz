/// Runtime snapshot derived from user preferences and fixed operational defaults.
public struct Config: Sendable {
    public var preferences = Preferences()
    public var layout: LayoutConfig
    public var timing: Timing

    public var labelFontSize: Double
    /// `NSFont.Weight` raw value (0.23 = medium).
    public var labelFontWeight: Double
    /// Opacity of the `+N` overflow label, relative to the label color.
    public var overflowLabelAlpha: Double
    /// Outline of a pill visible on another monitor.
    public var visibleStrokeWidth: Double
    public var visibleStrokeAlpha: Double
    /// Opacity of the placeholder shown when AeroSpace can't be reached.
    public var unavailableAlpha: Double

    /// While an app's icon isn't available yet (it's still launching), redraw this often,
    /// up to `iconRetryLimit` times per state.
    public var iconRetryDelay: Duration
    public var iconRetryLimit: Int

    /// Window titles longer than this many characters are cut in the middle.
    public var windowMenuTitleLength: Int
    /// App icons in the window menu, in points (the standard menu image size).
    public var windowMenuIconSize: Double

    /// GUI apps don't inherit the shell PATH, so look in the usual Homebrew locations.
    public var aerospaceExecutableCandidates: [String]
    /// A CLI call taking longer is killed and counts as AeroSpace being unreachable.
    /// Normal calls take ~15 ms.
    public var cliTimeout: Duration

    public static let standard = Preferences().config
}

extension Preferences {
    public var config: Config {
        var layout = LayoutConfig(
            metrics: PillMetrics(
                iconSize: Double(min(iconSize, pillHeight)), iconGap: Double(iconGap),
                labelIconGap: Double(labelGap), horizontalPadding: Double(padding),
                pillHeight: Double(pillHeight), cornerRadius: Double(radius), pillSpacing: Double(spacing)
            ),
            maxIconsPerPill: max(1, maxIcons),
            maxTotalWidth: Double(maxWidth),
            placeholderLabel: "–",
            hiddenModes: ["main"]
        )
        layout.showMode = showMode
        layout.showLabels = showLabels
        layout.labels = labels
        layout.noIcons = Set(noIcons)
        layout.iconLimits = iconLimits
        layout.clickIcons = clickIcons
        return Config(
            preferences: self,
            layout: layout,
            timing: Timing(
                burstDelays: [.milliseconds(100), .milliseconds(500)],
                pollInterval: .seconds(pollSeconds),
                reconnectBackoff: [.seconds(1), .seconds(2), .seconds(5), .seconds(10)],
                windowMenuTimeout: .milliseconds(500)
            ),
            labelFontSize: Double(fontSize),
            labelFontWeight: bold ? 0.4 : 0.23,
            overflowLabelAlpha: 0.75,
            visibleStrokeWidth: Double(borderWidth),
            visibleStrokeAlpha: 0.8,
            unavailableAlpha: 0.4,
            iconRetryDelay: .seconds(1),
            iconRetryLimit: 5,
            windowMenuTitleLength: 60,
            windowMenuIconSize: 16,
            aerospaceExecutableCandidates: ["/opt/homebrew/bin/aerospace", "/usr/local/bin/aerospace"],
            cliTimeout: .milliseconds(timeoutMS)
        )
    }
}

public struct Timing: Sendable {
    /// Extra re-reads after each event, measured from the event. Covers events that fire
    /// before AeroSpace has finished applying the change.
    public var burstDelays: [Duration]
    /// Safety-net re-read for changes AeroSpace has no event for (window closed, moved by mouse).
    public var pollInterval: Duration
    /// Wait before restarting `aerospace subscribe`, by consecutive failed attempt.
    public var reconnectBackoff: [Duration]
    /// The window menu opens once its windows are read, or as unreadable after this long.
    /// Shorter than `cliTimeout`, so a stuck `aerospace` can't hold the menu back for long.
    public var windowMenuTimeout: Duration

    public func reconnectDelay(attempt: Int) -> Duration {
        reconnectBackoff[min(attempt, reconnectBackoff.count - 1)]
    }
}
