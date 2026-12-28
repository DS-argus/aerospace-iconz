/// Coordinates in the left half of the primary display's menu bar.
public struct MenuStrip: Sendable {
    public let origin = 49.0
    public let width: Double
    public let scale: Double
    private let inset = 4.0

    public init(availableWidth: Double, imageWidth: Double) {
        width = max(1, availableWidth - origin)
        scale = min(1, max(1, width - 2 * inset) / max(1, imageWidth))
    }

    public func imageX(_ x: Double) -> Double { (x - inset) / scale }
    public func panelX(_ x: Double) -> Double { inset + x * scale }

    public static func shouldShow(fn: Bool, alternate: Bool, paused: Bool) -> Bool {
        !fn && !alternate && !paused
    }
}
