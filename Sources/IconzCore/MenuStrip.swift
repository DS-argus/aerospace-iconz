/// Coordinates in the left half of a display's menu bar.
public struct MenuStrip: Sendable {
    public let origin: Double
    public let width: Double
    public let scale: Double
    private let imageWidth: Double
    private let inset = 4.0

    public init(availableWidth: Double, imageWidth: Double, offset: Double = 49,
                availableHeight: Double = .infinity, imageHeight: Double = 1) {
        self.imageWidth = imageWidth
        origin = max(0, offset)
        width = max(1, availableWidth - origin)
        scale = min(1, max(1, width - 2 * inset) / max(1, imageWidth),
                    max(1, availableHeight) / max(1, imageHeight))
    }

    /// A disconnected preferred screen falls back to primary until it returns.
    public static func displayIndices(for selection: String, in ids: [String?]) -> [Int] {
        guard !ids.isEmpty else { return [] }
        switch selection {
        case "all": return Array(ids.indices)
        case "primary": return [0]
        default: return [ids.firstIndex { $0?.lowercased() == selection.lowercased() } ?? 0]
        }
    }

    public func imageX(_ x: Double) -> Double { (x - inset) / scale }
    public func panelX(_ x: Double) -> Double { inset + x * scale }

    public func hit(_ x: Double) -> Double? {
        let position = imageX(x)
        return (0..<imageWidth).contains(position) ? position : nil
    }
}
