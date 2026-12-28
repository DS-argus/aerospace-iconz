/// Coordinates in the left half of the primary display's menu bar.
public struct MenuStrip: Sendable {
    public let origin = 49.0
    public let width: Double
    public let scale: Double
    private let imageWidth: Double
    private let inset = 4.0

    public init(availableWidth: Double, imageWidth: Double) {
        self.imageWidth = imageWidth
        width = max(1, availableWidth - origin)
        scale = min(1, max(1, width - 2 * inset) / max(1, imageWidth))
    }

    public func imageX(_ x: Double) -> Double { (x - inset) / scale }
    public func panelX(_ x: Double) -> Double { inset + x * scale }

    public func hit(_ x: Double) -> Double? {
        let position = imageX(x)
        return (0..<imageWidth).contains(position) ? position : nil
    }
}
