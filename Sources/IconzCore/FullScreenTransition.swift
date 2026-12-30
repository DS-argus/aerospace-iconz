/// System presentation is global. Only use it to identify a particular display
/// when there is exactly one. A browser backing window can outlive a native exit.
public struct FullScreenTransition: Sendable {
    private var presenting: Bool
    private var exiting: UInt32?

    public init(presenting: Bool) { self.presenting = presenting }

    public mutating func resolve(measured: Set<UInt32>, screens: [UInt32], presenting now: Bool) -> Set<UInt32> {
        defer { presenting = now }
        guard screens.count == 1, let screen = screens.first else {
            exiting = nil
            return measured
        }
        if now {
            exiting = nil
            return [screen]
        }
        if presenting { exiting = screen }
        if exiting != screen || !measured.contains(screen) { exiting = nil }
        return exiting == nil ? measured : []
    }

    /// A bounded burst catches non-native videos and the end of a Space animation.
    /// Don't latch a stale exit across future borderless videos.
    public mutating func finish() { exiting = nil }
}

public struct FullScreenMenu: Sendable {
    private var reversed = false

    public init() {}
    public mutating func reset() { reversed = false }
    public mutating func toggle() { reversed.toggle() }
    public func showsIconz(hideByDefault: Bool) -> Bool { reversed ? hideByDefault : !hideByDefault }
}

/// Revalidate a positive detection after a missed exit, never poll a normal desktop.
public struct FullScreenRecheck {
    private var deadline: Double?

    public init() {}

    public mutating func due(at now: Double, hasFullscreen: Bool) -> Bool {
        guard hasFullscreen else {
            deadline = nil
            return false
        }
        if let deadline, now < deadline { return false }
        let armed = deadline != nil
        deadline = now + Config.fullScreenRecheckSeconds
        return armed
    }
}
