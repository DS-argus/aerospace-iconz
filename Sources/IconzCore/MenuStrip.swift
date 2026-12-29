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

/// In a shared Space only the primary display has a native menu bar.
/// Distinguish that from a menu bar temporarily hidden by macOS.
public struct DisplayPlacement: Sendable {
    public static let standaloneHeight = 30.0

    public static func barHeight(_ primaryHeight: Double) -> Double {
        (20...50).contains(primaryHeight) ? primaryHeight.rounded(.up) : standaloneHeight
    }

    public static func reservation(display: String, enabled: Bool, separateSpaces: Bool,
                                   reserved: [Double]) -> Int {
        guard enabled, display == "all", !separateSpaces, reserved.count > 1,
              let primary = reserved.first, let secondary = reserved.dropFirst().min() else { return 0 }
        return max(0, Int((barHeight(primary) - secondary).rounded(.up)))
    }

    public let standalone: Bool
    public let height: Double
    public let offset: Double
    public let availableWidth: Double

    public init(primary: Bool, separateSpaces: Bool, reserved: Double, displayWidth: Double,
                notchLeftWidth: Double?, offset: Double, primaryHeight: Double = 30) {
        standalone = !primary && !separateSpaces
        height = standalone ? max(Self.barHeight(primaryHeight), reserved) : max(0, reserved)
        self.offset = standalone ? 0 : offset
        availableWidth = notchLeftWidth ?? (standalone ? displayWidth : displayWidth / 2)
    }

    public func canShow(menuVisible: Bool) -> Bool {
        standalone || (height > 0 && menuVisible)
    }
}
